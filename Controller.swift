import SwiftUI
import AppKit

let inputNames = ["HDMI 1", "HDMI 2", "DisplayPort", "USB-C"]
let manual =
    "https://download.gigabyte.com/FileList/Manual/GIGABYTE_MO32U24_MO32U2_MO27Q3_UM_SC_20251216.pdf?v=3ea4dab4e0786ccfce30c3671e1102ee"

enum Page: Int, CaseIterable, Identifiable {
    case quick, remote, image, input, dual, game, desktop, system, more, profiles
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .quick: return L("主面板", "Home")
        case .remote: return L("按键遥控", "Remote")
        case .image: return L("图像与色彩", "Picture")
        case .input: return L("输入与 KVM", "Inputs & KVM")
        case .dual: return L("双画面", "PIP & PBP")
        case .game: return L("游戏辅助", "Gaming")
        case .desktop: return L("桌面显示", "Display Settings")
        case .system: return L("显示器菜单", "OSD Settings")
        case .more: return L("更多设置", "More Settings")
        case .profiles: return L("我的方案", "Profiles")
        }
    }
    var symbol: String {
        [
            "slider.horizontal.3", "dpad", "paintpalette", "cable.connector", "rectangle.split.2x1",
            "gamecontroller", "display", "list.bullet.rectangle", "gearshape", "rectangle.stack",
        ][rawValue]
    }
    var codes: [Int] {
        switch self {
        case .quick: return [0x10, 0x62, 0x8d, 0xe02d]
        case .more: return [0xe02d, 0x10, 0x62, 0xe02c, 0xe069]
        case .profiles: return Profile.items.map { $0.0 }
        case .remote: return [0xe032, 0xe033, 0xe034, 0xe035, 0xe069, 0xe06a, 0xe06b, 0xe06c, 0xe030]
        case .image:
            return [0xe02c, 0xe053, 0x10, 0x12, 0x87, 0xe008, 0xe007, 0x14, 0xe00b, 0xe004, 0xe005, 0xe006]
                + Array(0xe073...0xe07e)
        case .input: return [0xe02d, 0xe069, 0xe06a, 0xe06b, 0xe06c, 0xe02e]
        case .dual: return [0xe02d, 0xe00e, 0xe00f, 0xe014, 0xe015, 0xe02e, 0xe00c, 0xe053]
        case .game: return [0xe002, 0xe00d, 0xe00c, 0xe00a, 0xe037, 0xe022, 0xe023, 0xe028]
        case .desktop: return []
        case .system: return [0xe02f, 0xe030, 0xe031, 0xe032, 0xe033, 0xe034, 0xe035, 0xdf, 0xe038]
        }
    }
}
struct Reading: Equatable {
    var value: Int
    var maximum: Int
}
struct Request: Identifiable {
    let id = UUID()
    let title: String
    let note: String
    let action: String
    let perform: () -> Void
}
struct Profile: Identifiable, Codable {
    var id = UUID()
    var name: String
    var fields: [Int: Int]
    static var items: [(Int, String)] {
        [
            (0x10, L("亮度", "Brightness")), (0x12, L("对比度", "Contrast")),
            (0x87, L("锐度", "Sharpness")), (0x62, L("音量", "Volume")),
        ]
    }
    var summary: String {
        Self.items.compactMap { (k, label) in fields[k].map { "\(label) \($0)" } }.joined(separator: "    ")
    }
}

extension DesktopMode {
    var rateText: String {
        guard hz > 0 else { return L("自动刷新", "Automatic") }
        return (abs(hz - hz.rounded()) < 0.01 ? String(Int(hz.rounded())) : String(format: "%.2f", hz)) + " Hz"
    }
}

@MainActor
final class Panel: ObservableObject {
    var quickCodes: [Int] {
        if extended { return [0x10, 0x62, 0x8d, 0xe02d] }
        return [0x10, 0x12, 0x87, 0x62, 0x8d, 0x60].filter { data[$0] != nil }
    }

    var denseControls: Bool { quickCodes.count > 4 }

    @Published var page = Page.quick
    @Published var data = [Int: Reading]()
    @Published var online = false
    @Published var reading = false
    @Published var busy = false
    @Published var warning = false
    @Published var transient: Bool = false
    @Published var message = L("正在连接显示器…", "Connecting to the display…")
    @Published var confirm: Request?
    @Published var current: DesktopMode?
    @Published private(set) var monitors: [Monitor] = []
    @Published private(set) var selected: Monitor?
    private var preferred: Monitor?
    var extended: Bool { selected?.extended == true }
    var profileItems: [(Int, String)] {
        Profile.items.filter { key, _ in
            guard let r = data[key] else { return false }
            return (1...100).contains(r.maximum) && (0...r.maximum).contains(r.value)
        }
    }
    @Published var pinned = false
    @Published var profiles: [Profile] = []
    @Published var modeNames = [String: String]()
    @Published var lastKey: Int?
    private var lastPhysicalCheck = Date.distantPast
    private var refreshTask: Task<Void, Never>?
    private var keyReset: Task<Void, Never>?
    private var pendingRefresh = false
    private let wire = Wire()
    private let prefs: UserDefaults
    private var lastSync = Date.distantPast
    private var session = UUID()
    private var retryFeatures = Set<Int>()

    init(prefs: UserDefaults = .standard) {
        self.prefs = prefs
        modeNames = prefs.dictionary(forKey: "modeNames") as? [String: String] ?? [:]
    }

    func displayName(_ monitor: Monitor) -> String {
        let same = monitors.filter { $0.name == monitor.name }
        guard same.count > 1, let index = same.firstIndex(of: monitor) else { return monitor.name }
        return "\(monitor.name) · \(index + 1)"
    }

    func select(_ monitor: Monitor) {
        guard !busy, !reading, confirm == nil, monitors.contains(monitor), selected != monitor else { return }
        preferred = monitor
        setTarget(nil)
        refresh()
    }

    private func setTarget(_ target: Monitor?) {
        current = DesktopModes.current(for: target)
        guard target != selected else { return }
        selected = target
        page = .quick
        history.removeAll()
        confirm = nil
        data.removeAll()
        profiles.removeAll()
        online = false
        lastKey = nil
        keyReset?.cancel()
        guard let target else { return }
        preferred = target
        if let raw = prefs.data(forKey: target.profileKey),
            let saved = try? JSONDecoder().decode([Profile].self, from: raw)
        {
            profiles = saved
        }
    }

    func value(_ key: Int) -> Int? { data[key]?.value }
    func source(_ key: Int = 0xe02d) -> String {
        guard let n = value(key) else { return L("未读取", "Unavailable") }
        if key == 0x60 {
            // Some GBT displays reuse the second DP code for USB-C.
            let labels = [
                1: "VGA 1", 2: "VGA 2", 3: "DVI 1", 4: "DVI 2", 15: "DisplayPort 1",
                16: "DP 2 / USB-C", 17: "HDMI 1", 18: "HDMI 2",
            ]
            return labels[n] ?? String(format: "0x%02X", n)
        }
        guard inputNames.indices.contains(n) else { return L("未读取", "Unavailable") }
        return inputNames[n]
    }
    var upstream: String {
        switch value(0xe069) {
        case 0: return "USB-B";
        case 1: return "USB-C";
        default: return L("未读取", "Unavailable")
        }
    }
    var modeLabel: String {
        guard let v = value(0xe02c) else { return L("未读取", "Unavailable") }
        return modeName(v)
    }
    func modeName(_ index: Int) -> String {
        if let alias = modeNames[String(index)], !alias.isEmpty { return "\(index) · \(alias)" }
        return L("模式 \(index)", "Mode \(index)")
    }
    func labelMode(_ n: Int, _ name: String) {
        modeNames[String(n)] = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(15))
        prefs.set(modeNames, forKey: "modeNames")
    }
    func show(_ s: String, error: Bool = false, notice: Bool = false) {
        warning = error
        transient = notice && !error
        message = s
    }
    private var history: [Page] = []
    func go(_ p: Page, reload: Bool = true) {
        guard p == .quick || selected?.supports(p) == true else { return }
        if p == .quick {
            history.removeAll()
        } else if let earlier = history.firstIndex(of: p) {
            history.removeSubrange(earlier...)
        } else if p != page {
            history.append(page)
        }
        page = p
        if reload { refresh() }
    }
    func back() {
        guard page != .quick else { return }
        page = history.popLast() ?? .quick
        refresh()
    }
    // Refresh hardware values only while a relevant panel is visible and idle.
    func checkDisplayValues(now: Date = Date()) {
        guard let target = selected, online, !busy, !reading, confirm == nil,
            page == .quick || page == .image,
            now.timeIntervalSince(max(lastSync, lastPhysicalCheck)) >= 12
        else { return }
        lastPhysicalCheck = now
        refreshTask?.cancel()
        let codes =
            extended
            ? [0x62, 0x8d, 0x10, 0x12]
            : Monitor.standardCodes.filter { data[$0] != nil || retryFeatures.contains($0) }
        refreshTask = Task {
            var received = 0
            for code in codes {
                guard !Task.isCancelled, !busy, !reading, online, selected == target else { return }
                let item = await wire.read(code, from: target)
                guard !Task.isCancelled, !busy, !reading, online, selected == target else { return }
                if let item {
                    received += 1
                    retryFeatures.remove(code)
                    if item != data[code] { data[code] = item }
                } else if !extended {
                    retryFeatures.insert(code)
                    data[code] = nil
                }
            }
            if !codes.isEmpty && received == 0 {
                refresh()
            }
        }
    }
    func refreshIfNeeded() {
        if !reading && !busy && Date().timeIntervalSince(lastSync) > 8 { refresh() }
    }
    func refresh(keepMessage: Bool = false) {
        if busy { pendingRefresh = true; return }
        refreshTask?.cancel()
        // Do not apply a dialog prepared against the previous device snapshot.
        confirm = nil
        session = UUID()
        retryFeatures.removeAll()
        reading = true
        if !keepMessage { show(L("正在读取显示器…", "Reading display settings…")) }
        refreshTask = Task {
            guard !Task.isCancelled else { return }
            let result = await wire.open(preferred: preferred)
            guard !Task.isCancelled else { return }
            monitors = result.monitors
            setTarget(result.selected)
            guard let target = result.selected else {
                reading = false
                online = false
                lastSync = Date()
                switch result.error {
                case 0: show(L("请选择显示器。", "Select a display."))
                case -2:
                    show(
                        L(
                            "无法区分显示器连接，请重新连接后刷新。",
                            "Can’t identify each display. Reconnect them and refresh."), error: true)
                case -3:
                    show(
                        L(
                            "此 macOS 版本不提供所需的显示器接口。",
                            "This version of macOS doesn’t support display control."), error: true)
                default:
                    show(
                        L(
                            "未找到可用的技嘉显示器，请检查连接后刷新。",
                            "No compatible GIGABYTE display found. Check the connection and refresh."),
                        error: true)
                }
                return
            }
            let codes = target.codes(for: page)
            var updates = [Int: Reading]()
            for code in codes {
                guard !Task.isCancelled else { return }
                updates[code] = await wire.read(code, from: target)
            }
            guard !Task.isCancelled, selected == target else { return }
            for code in codes { data[code] = updates[code] }
            lastSync = Date()
            reading = false
            guard !codes.isEmpty else { return }
            online = !updates.isEmpty
            if !online {
                show(
                    L(
                        "显示器没有返回可用设置，请检查 DDC/CI 和视频连接。",
                        "No settings available. Check DDC/CI and the video connection."), error: true)
            } else if !keepMessage {
                if target.extended && updates.count < codes.count {
                    let missing = codes.count - updates.count
                    let english =
                        missing == 1
                        ? "One setting could not be read and is temporarily disabled."
                        : "\(missing) settings could not be read and are temporarily disabled."
                    show(L("有 \(missing) 项未能读取，已暂时停用。", english), error: true)
                } else {
                    let time = lastSync.formatted(date: .omitted, time: .standard)
                    show(L("已从显示器读取  \(time)", "Last updated at \(time)"))
                }
            }
        }
    }
    func ask(_ title: String, _ note: String, _ action: String, perform: @escaping () -> Void) {
        guard !busy && confirm == nil else { return }
        guard let target = selected else { return }
        let expectedSession = session
        confirm = Request(title: title, note: note, action: action) { [weak self] in
            guard self?.session == expectedSession, self?.selected == target, self?.reading == false else {
                return
            }
            perform()
        }
    }
    func change(_ code: Int, _ n: Int, _ name: String) {
        guard !busy, !reading, online, let old = value(code), old != n,
            selected?.permits(code, value: n, reading: data[code]) == true
        else { return }
        let send = { self.commit(code, n, name) }
        switch code {
        case 0xe02d:
            guard inputNames.indices.contains(n) else { return }
            ask(
                L("切换到 \(inputNames[n])？", "Switch to \(inputNames[n])?"),
                L(
                    "当前输入为 \(source())。画面和键鼠可能一起切走，Mac 会暂时失去控制。请先安全推出显示器上的移动硬盘，确认目标设备有信号。可用底部摇杆或 KVM 键切回。",
                    "Switching from \(source()) may move the display, keyboard and mouse away from this Mac. Eject drives connected to the display and check that the new input has a signal. Use the joystick or KVM button to switch back."
                ), L("切换输入", "Switch Input"),
                perform: send)
        case 0xe06a, 0xe06b, 0xe06c:
            ask(
                L("更改 \(name)？", "Change \(name)?"),
                L(
                    "此操作可能改变键盘、鼠标和 USB 设备的归属。若有移动硬盘接在显示器上，请先安全推出。",
                    "The keyboard, mouse and other USB devices may switch to a different computer. Eject any drives connected to the display first."
                ), L("更改", "Change"), perform: send)
        case 0xe00e, 0xe00f, 0xe00c, 0xe00a:
            ask(
                L("更改\(name)？", "Change \(name)?"),
                L(
                    "视频信号可能重新连接，画面会短暂变黑。若未恢复，请用底部摇杆选择原输入源。",
                    "The screen may go black briefly while reconnecting. If it stays black, use the joystick to select the original input."
                ), L("继续", "Continue"), perform: send)
        default: send()
        }
    }
    var canKVM: Bool {
        guard extended, online, !reading, !busy, value(0xe06a) == 1, let side = value(0xe069),
            (0...1).contains(side),
            let b = value(0xe06b), let c = value(0xe06c),
            inputNames.indices.contains(b), inputNames.indices.contains(c), b != c
        else { return false }
        return true
    }
    func kvm() {
        guard canKVM, let side = value(0xe069) else { return }
        let target = side == 1 ? "USB-B" : "USB-C"
        let src = source(side == 1 ? 0xe06b : 0xe06c)
        let pairing = data.filter { (0xe069...0xe06c).contains($0.key) }
        ask(
            L("切换 KVM 到另一台设备？", "Switch KVM to another device?"),
            L(
                "当前为 \(upstream)，另一组为 \(target)（\(src)）。画面和键鼠可能离开 Mac。请先推出显示器上的移动硬盘，切回时可按实体 KVM 键。",
                "Switching from \(upstream) to \(target) (\(src)) may move the display, keyboard and mouse away from this Mac. Eject any drives connected to the display first. Press the KVM button to switch back."
            ), L("切换 KVM", "Switch KVM")
        ) { self.commit(0xe069, 1, "KVM", action: true, expected: pairing) }
    }
    func swap() {
        guard extended else { return }
        ask(
            L("交换主副画面？", "Swap the main and secondary inputs?"),
            L(
                "请先安全推出显示器上的移动硬盘。主画面可能离开 Mac，显示器会重新连接。可通过显示器底部摇杆恢复。",
                "Eject any drives connected to the display first. After the display reconnects, the main picture may switch away from this Mac. Use the joystick to switch back."
            ), L("交换", "Swap")
        ) {
            self.commit(0xe010, 1, L("交换画面", "Swap Inputs"), action: true)
        }
    }
    func press(_ k: Int) {
        guard extended, (0xe05f...0xe063).contains(k), online, !busy, !reading else { return }
        let labels = [L("中键", "Center"), L("向上", "Up"), L("向下", "Down"), L("向右", "Right"), L("向左", "Left")]
        let act = { self.commit(k, 1, labels[k - 0xe05f], action: true) }
        let shortcut = k == 0xe05f ? nil : value(0xe032 + k - 0xe060)
        if k == 0xe061 {
            ask(
                L("确认向下拨动？", "Press Down?"),
                L(
                    "若当前显示的是圆形主菜单，向下会关闭显示器，之后可能需要按实体键开机。在设置列表中则是向下移动。若绑定了 KVM，请先安全推出移动硬盘。",
                    "In the circular main menu, Down turns off the display. You may need the physical button to turn it back on. In a list, Down moves the selection. If Down is assigned to KVM, eject external drives first."
                ), L("向下", "Down"),
                perform: act)
        } else if k != 0xe05f && (shortcut == 8 || shortcut == nil) {
            ask(
                L("确认拨动摇杆？", "Move the joystick?"),
                L(
                    "此方向可能绑定 KVM。若屏幕上没有菜单，操作可能切走画面和键鼠。请先安全推出显示器上的移动硬盘。",
                    "This direction may trigger KVM when the on-screen menu is closed. The display, keyboard and mouse could switch devices. Eject any drives connected to the display first."
                ), L("继续", "Continue"), perform: act)
        } else {
            act()
        }
    }
    func commit(_ code: Int, _ n: Int, _ name: String, action: Bool = false, expected: [Int: Reading] = [:]) {
        guard let target = selected, !busy, !reading, online,
            target.permits(code, value: n, reading: data[code])
        else { return }
        let key = (0xe05f...0xe063).contains(code)
        let reroute = [0xe069, 0xe02d, 0xe010, 0xe00e, 0xe00f, 0xe06a, 0xe06b, 0xe06c, 0xe00c, 0xe00a].contains(
            code)
        busy = true; reading = false; refreshTask?.cancel()
        let previous = page
        show(L("正在发送「\(name)」…", "Sending \(name)…"))
        Task {
            defer {
                busy = false
                if pendingRefresh || previous != page || reroute || [0xe02c, 0x14].contains(code) {
                    pendingRefresh = false
                    refresh(keepMessage: true)
                }
            }
            if code == 0xe069 {
                for feature in [0xe069, 0xe06a, 0xe06b, 0xe06c] {
                    guard let state = await wire.read(feature, from: target),
                        state.value == expected[feature]?.value
                    else {
                        show(
                            L(
                                "KVM 配对已改变或无法读取，已取消切换。请在刷新后重试。",
                                "Switch canceled. The KVM pairing changed or couldn’t be read. Refresh and try again."
                            ), error: true)
                        return
                    }
                }
            }
            let sendValue = code == 0xe030 ? (n / 5 - 1) : n
            let status = await wire.write(code, value: sendValue, to: target)
            guard status == 0 else {
                if [-1, -2, -3].contains(status) { online = false; data.removeAll() }
                show(L("「\(name)」未发送成功，请刷新后再试。", "Couldn’t send \(name). Refresh and try again."), error: true)
                return
            }
            if key {
                lastKey = code
                keyReset?.cancel()
                keyReset = Task {
                    try? await Task.sleep(for: .milliseconds(270))
                    if !Task.isCancelled { lastKey = nil }
                }
                show(L("已发送\(name)，请看显示器菜单。", "Sent \(name). Check the on-screen menu."), notice: true)
                try? await Task.sleep(for: .milliseconds(170))
                return
            }
            if reroute {
                show(
                    L("已发送「\(name)」，正在等待显示器重新连接…", "Sent \(name). Waiting for the display to reconnect…"),
                    notice: true)
                try? await Task.sleep(for: .seconds(3))
            } else {
                try? await Task.sleep(for: .milliseconds(390))
            }
            if action {
                show(
                    L("已发送「\(name)」，请在显示器上确认结果。", "Sent \(name). Check the result on the display."),
                    notice: true)
                return
            }
            let readback = await wire.read(code, from: target)
            data[code] = readback
            if let val = readback?.value {
                if n == val {
                    show(L("「\(name)」已由显示器确认", "The display confirmed \(name)."))
                } else {
                    show(
                        L(
                            "「\(name)」未按预期更改。已显示实测值，请检查当前图像模式。",
                            "\(name) differs from the requested value. The current reading is shown. Check the picture mode."
                        ), error: true)
                }
            } else {
                show(
                    L(
                        "已发送「\(name)」，暂时无法确认。请稍后刷新。",
                        "Sent \(name), but the display hasn’t confirmed it. Refresh in a moment."), error: true)
            }
        }
    }
    func saveProfile(_ name: String) {
        let s = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(18))
        let dict = Dictionary(
            uniqueKeysWithValues: profileItems.compactMap { k, _ in value(k).map { (k, $0) } })
        guard !s.isEmpty, !dict.isEmpty, selected != nil, online, !reading, !busy else { return }
        profiles.append(Profile(name: s, fields: dict)); storeProfiles()
    }
    func delete(_ p: Profile) {
        ask(
            L("删除「\(p.name)」？", "Delete “\(p.name)”?"),
            L("只移除这份本地方案，显示器设置保持不变。", "This removes the local profile. Display settings will stay the same."),
            L("删除", "Delete")
        ) {
            self.profiles.removeAll { $0.id == p.id }; self.storeProfiles()
        }
    }
    private func storeProfiles() {
        guard let target = selected else { return }
        prefs.set(try? JSONEncoder().encode(profiles), forKey: target.profileKey)
    }
    func apply(_ p: Profile) {
        guard let target = selected, profiles.contains(where: { $0.id == p.id && $0.fields == p.fields }),
            !p.fields.isEmpty,
            p.fields.allSatisfy({ key, n in
                profileItems.contains(where: { $0.0 == key }) && n >= 0 && n <= (data[key]?.maximum ?? -1)
            })
        else {
            show(
                L("当前显示器不支持这份方案的全部设置。", "This display doesn’t support all the settings in this profile."),
                error: true)
            return
        }
        ask(L("应用「\(p.name)」？", "Apply “\(p.name)”?"), p.summary, L("应用", "Apply")) {
            guard self.online, !self.busy else { return }
            self.busy = true; self.refreshTask?.cancel(); self.reading = false
            self.show(L("正在应用「\(p.name)」…", "Applying “\(p.name)”…"))
            Task {
                var failed = [String]()
                for (code, title) in Profile.items where p.fields[code] != nil {
                    guard let desired = p.fields[code], (0...100).contains(desired),
                        let prior = await self.wire.read(code, from: target), desired <= prior.maximum
                    else { failed.append(title); continue }
                    if prior.value != desired {
                        guard await self.wire.write(code, value: desired, to: target) == 0 else {
                            failed.append(title); continue
                        }
                        try? await Task.sleep(for: .milliseconds(370))
                    }
                    let res = await self.wire.read(code, from: target)
                    self.data[code] = res
                    if res?.value != desired { failed.append(title) }
                }
                if failed.isEmpty {
                    self.show(L("已确认应用「\(p.name)」", "Applied “\(p.name)”."), notice: true)
                } else {
                    let settings = failed.joined(separator: L("、", ", "))
                    self.show(
                        L("未能确认\(settings)，已重新读取。", "Couldn’t verify \(settings). Refreshing settings."),
                        error: true)
                }
                self.busy = false; self.pendingRefresh = false; self.refresh(keepMessage: true)
            }
        }
    }
}
