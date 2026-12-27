import SwiftUI
import AppKit

struct Sources: View {
    @EnvironmentObject private var p: Panel
    var body: some View {
        Block("") {
            Choice(
                L("输入源", "Input Source"), 0xe02d, inputNames, active: !p.reading,
                icon: "cable.connector.horizontal")
        }
    }
}

struct KVMButton: View {
    @EnvironmentObject var p: Panel
    var body: some View {
        Button(L("切换 KVM…", "Switch KVM…")) { p.kvm() }.buttonStyle(ActionStyle()).disabled(!p.canKVM)
            .help(
                L(
                    "请先启用 KVM 键，并将两个 USB 上行口配对到不同输入源。",
                    "Enable the KVM button and pair each USB upstream port with a different input."))
    }
}

struct QuickPane: View {
    var room: CGFloat = 505
    @EnvironmentObject private var p: Panel
    private static let device: NSImage? = {
        if let url = Bundle.main.url(forResource: "Display", withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        #if CAPTURE
            return NSImage(contentsOfFile: "Display.png")
        #else
            return nil
        #endif
    }()
    private var canSelect: Bool { !p.busy && !p.reading && p.confirm == nil }

    private var subtitle: String {
        if !p.online {
            return p.reading ? L("正在读取…", "Reading settings…") : L("DDC/CI 未响应", "No response from DDC/CI")
        }
        if let d = p.current { return "\(d.width) × \(d.height)  ·  \(d.rateText)" }
        return L("已连接", "Connected")
    }

    @ViewBuilder private func display(height: CGFloat) -> some View {
        if let device = Self.device {
            Image(nsImage: device).resizable().interpolation(.high)
                .frame(width: height * 1.33, height: height)
                .accessibilityHidden(true)
                .saturation(p.online || p.reading || p.selected == nil && !p.monitors.isEmpty ? 1 : 0)
        } else {
            Image(systemName: "display").font(.system(size: height * 0.55, weight: .light)).frame(
                height: height)
        }
    }

    private func details(_ current: Monitor, compact: Bool) -> some View {
        VStack(alignment: compact ? .leading : .center, spacing: 4) {
            let name = Text(p.displayName(current)).font(face(compact ? 18 : 22, 700)).lineLimit(1)
            if p.monitors.count > 1 {
                Menu {
                    ForEach(p.monitors) { monitor in
                        Button {
                            p.select(monitor)
                        } label: {
                            if monitor == current {
                                Label(p.displayName(monitor), systemImage: "checkmark")
                            } else {
                                Text(p.displayName(monitor))
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        name
                        Image(systemName: "chevron.down.circle.fill").symbolRenderingMode(.hierarchical).font(
                            .system(size: 15, weight: .medium)
                        ).foregroundStyle(.secondary)
                    }
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .disabled(!canSelect).help(L("切换显示器", "Switch Display"))
            } else {
                name.textSelection(.enabled)
            }
            Text(subtitle).font(face(13, 500)).foregroundStyle(.secondary)
        }
    }

    private func heading(_ monitor: Monitor, count: Int) -> some View {
        let space = room - CGFloat(max(0, count - 4)) * 40 + (count > 4 ? 16 : 0)
        return Group {
            if space < 428 {
                HStack(spacing: 14) {
                    display(height: 54)
                    details(monitor, compact: true)
                }.frame(height: max(54, space - 367))
            } else {
                VStack(spacing: 4) {
                    display(height: min(135, max(49, space - 389)))
                    details(monitor, compact: false)
                }
            }
        }.frame(maxWidth: .infinity).padding(.top, 3).padding(.bottom, 5)
    }

    private var discovery: some View {
        VStack(spacing: 16) {
            if !p.reading && p.monitors.count > 1 {
                ZStack {
                    display(height: 103).offset(x: -45, y: -15)
                    display(height: 103).offset(x: 45, y: 15)
                }.frame(height: 133)
            } else {
                display(height: 118)
            }
            if p.reading {
                Text(L("正在查找显示器…", "Looking for displays…")).foregroundStyle(.secondary)
            } else if p.monitors.isEmpty {
                Text(L("未连接技嘉显示器", "No GIGABYTE Display Found")).font(face(18, 600)).multilineTextAlignment(
                    .center)
                if !p.warning {
                    Note(
                        L(
                            "请检查视频线连接，确认显示器已开启 DDC/CI。",
                            "Check the video cable and enable DDC/CI on your display."))
                    Button(L("重新查找", "Scan Again")) { p.refresh() }.buttonStyle(ActionStyle())
                }
            } else {
                Text(L("选择显示器", "Choose a Display")).font(face(21, 700))
                Block("") {
                    ForEach(p.monitors) { monitor in
                        if monitor.id != p.monitors.first?.id { Rule() }
                        Button {
                            p.select(monitor)
                        } label: {
                            HStack(spacing: 10) {
                                Symbol("display", navigation: true)
                                Text(p.displayName(monitor)).font(face(14, 500)).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(monitor.extended ? L("扩展控制", "Extended") : L("标准控制", "Standard"))
                                    .font(face(13, 400)).foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Ink.chevron)
                            }.frame(minHeight: 50).contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(!canSelect)
                    }
                }
            }
        }.frame(maxWidth: .infinity, minHeight: max(0, room - 65))
    }

    @ViewBuilder private func control(_ code: Int) -> some View {
        switch code {
        case 0x10: GaugeRow(L("亮度", "Brightness"), code, "sun.max")
        case 0x12: GaugeRow(L("对比度", "Contrast"), code, "circle.lefthalf.filled")
        case 0x87: GaugeRow(L("锐度", "Sharpness"), code, "triangle")
        case 0x62: GaugeRow(L("音量", "Volume"), code, p.value(0x8d) == 1 ? "speaker" : "speaker.wave.2")
        case 0x8d:
            SwitchRow(L("静音", "Mute"), code, off: 2, icon: "speaker.slash").frame(
                minHeight: p.denseControls ? 40 : 44)
        case 0x60:
            Row(L("输入源", "Input Source"), icon: "cable.connector.horizontal") {
                Text(p.source(code)).foregroundStyle(.secondary)
            }.frame(minHeight: p.denseControls ? 40 : 44)
        case 0xe02d:
            Choice(
                L("输入源", "Input Source"), code, inputNames, active: !p.reading,
                icon: "cable.connector.horizontal"
            )
            .frame(minHeight: p.denseControls ? 40 : 44)
        default: EmptyView()
        }
    }

    var body: some View {
        if let monitor = p.selected {
            let codes = p.quickCodes
            VStack(spacing: 14) {
                heading(monitor, count: codes.count)
                if !codes.isEmpty {
                    Block("") {
                        ForEach(codes, id: \.self) { code in
                            if code != codes.first { Rule() }
                            control(code)
                        }
                    }.font(face(14, 500))
                } else if !p.reading && !p.warning {
                    Note(
                        L(
                            "未读到可用设置。请在显示器菜单中开启 DDC/CI 后刷新。",
                            "No controls available. Enable DDC/CI in your display’s menu and refresh."))
                }
                Block("") {
                    if p.extended {
                        Navigate(.remote); Rule()
                        Navigate(.more)
                    } else {
                        Navigate(.desktop)
                        if !p.profileItems.isEmpty || !p.profiles.isEmpty {
                            Rule()
                            Navigate(.profiles)
                        }
                    }
                }
            }
        } else {
            discovery
        }
    }
}

struct ProfilesPane: View {
    @EnvironmentObject private var p: Panel
    @LocalState private var editing = false
    @LocalState private var name = ""
    var canSave: Bool { p.online && !p.busy && !p.reading && !p.profileItems.isEmpty }
    private func canApply(_ profile: Profile) -> Bool {
        canSave && !profile.fields.isEmpty
            && profile.fields.allSatisfy { code, value in
                guard p.profileItems.contains(where: { $0.0 == code }), let reading = p.data[code] else {
                    return false
                }
                return value >= 0 && value <= reading.maximum
            }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            let items = p.profileItems
            if !items.isEmpty {
                Block(L("当前设置", "Current Settings")) {
                    ForEach(items.indices, id: \.self) { i in
                        if i > 0 { Rule() }
                        let item = items[i]
                        Row(item.1) {
                            Text(p.value(item.0).map(String.init) ?? "—").foregroundStyle(.secondary)
                        }
                    }
                }
                HStack {
                    Spacer()
                    Button(L("保存为新方案…", "Save as New Profile…")) {
                        name = ""; editing = true
                    }.buttonStyle(ActionStyle(primary: true)).disabled(!canSave)
                }
            } else if p.reading {
                Note(L("正在读取显示器…", "Reading display settings…"))
            } else {
                Note(
                    L(
                        "当前没有可保存的设置。请检查 DDC/CI 后刷新。",
                        "No settings to save. Check DDC/CI on the display and refresh."))
            }
            if !p.profiles.isEmpty {
                Block(L("已保存", "Saved Profiles")) {
                    ForEach(p.profiles) { profile in
                        if p.profiles.first?.id != profile.id { Rule() }
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(profile.name).font(face(14, 600)).lineLimit(1)
                                Text(profile.summary).font(face(12)).foregroundStyle(.secondary).fixedSize(
                                    horizontal: false, vertical: true)
                            }
                            Spacer()
                            Button(L("应用…", "Apply…")) { p.apply(profile) }.buttonStyle(ActionStyle())
                                .fixedSize().disabled(!canApply(profile))
                            Button {
                                p.delete(profile)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(L("删除方案 \(profile.name)", "Delete profile \(profile.name)"))
                        }.padding(.vertical, 12)
                    }
                }
            }
        }.sheet(isPresented: $editing) {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("保存为新方案", "Save as New Profile")).font(face(16, 600))
                TextField(L("方案名称", "Profile name"), text: $name).entry()
                HStack {
                    Spacer()
                    Button(L("取消", "Cancel")) { editing = false }.keyboardShortcut(.cancelAction)
                    Button(L("保存", "Save")) {
                        p.saveProfile(name); editing = false
                    }.keyboardShortcut(.defaultAction)
                        .disabled(!canSave || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.dialog()
        }
    }
}

struct RemotePane: View {
    @EnvironmentObject private var p: Panel
    @LocalState private var hover: Int?
    private var names: [String] {
        [
            L("打开菜单或确认", "Open Menu or Select"), L("向上", "Up"),
            L("向下，主菜单中会关机", "Down, powers off in the main menu"), L("向右", "Right"), L("向左", "Left"),
        ]
    }
    private let icons = ["circle", "chevron.up", "chevron.down", "chevron.right", "chevron.left"]
    private let keys: [KeyEquivalent] = [.return, .upArrow, .downArrow, .rightArrow, .leftArrow]
    private let positions: [(CGFloat, CGFloat)] = [(0, 0), (0, -1), (0, 1), (1, 0), (-1, 0)]
    var body: some View {
        VStack(spacing: 17) {
            ZStack {
                Circle().fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(Circle().fill(Color.primary.opacity(0.04)))
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7))
                    .shadow(color: .black.opacity(0.045), radius: 5, y: 2)
                ForEach(0..<5, id: \.self) { i in
                    let main = i == 0
                    let lit = p.lastKey == 0xe05f + i
                    Button {
                        p.press(0xe05f + i)
                    } label: {
                        Group {
                            if main {
                                Text(L("菜单", "Menu")).font(face(15, 600))
                            } else {
                                Image(systemName: icons[i]).font(.system(size: 17, weight: .semibold))
                            }
                        }.frame(width: main ? 82 : 52, height: main ? 82 : 52)
                            .foregroundStyle(main ? Color.white : Color.primary)
                            .background(
                                main ? Color.accentColor : hover == i ? Color.primary.opacity(0.06) : .clear,
                                in: Circle()
                            )
                            .contentShape(Circle()).scaleEffect(lit ? 0.9 : 1)
                            .animation(.easeOut(duration: 0.14), value: lit)
                    }.buttonStyle(.plain).help(names[i]).accessibilityLabel(names[i]).onHover {
                        hover = $0 ? i : nil
                    }
                    .disabled(!p.online || p.busy || p.confirm != nil)
                    .keyboardShortcut(keys[i], modifiers: [])
                    .offset(x: positions[i].0 * 78, y: positions[i].1 * 78)
                }
            }.frame(width: 222, height: 222).opacity(p.online ? 1 : 0.45).padding(.top, 6)
            let delay = p.value(0xe030) ?? 15
            Note(
                L(
                    "方向键移动，回车确认。菜单约 \(delay) 秒后自动关闭。",
                    "Use the arrow keys to move and Return to select.\nThe menu closes after \(delay) seconds.")
            ).multilineTextAlignment(.center)
            Block(L("显示器主菜单", "Main Menu")) {
                HStack {
                    hint("arrow.up", L("设置", "Settings")); hint("arrow.right", L("游戏辅助", "Game Assist"))
                }.frame(height: 44)
                Rule()
                HStack {
                    hint("arrow.left", L("OLED 保护", "OLED Care"));
                    hint("arrow.down", L("关闭显示器", "Power Off"), true)
                }.frame(height: 44)
            }
            Note(
                L(
                    "菜单关闭时，方向键可能会切换输入源或 KVM。",
                    "When the menu is closed, the arrow keys may switch inputs or KVM.")
            ).multilineTextAlignment(.center)
        }
    }
    private func hint(_ icon: String, _ title: String, _ danger: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium))
            Text(title)
        }.foregroundStyle(danger ? Color.red : Color.primary).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PicturePane: View {
    @EnvironmentObject private var p: Panel
    @LocalState private var naming = false
    @LocalState private var newLabel = ""
    @LocalState private var target = 0
    @LocalState private var axis = 0
    @LocalState private var advanced = false
    private var axes: [String] {
        [
            L("红", "Red"), L("绿", "Green"), L("蓝", "Blue"), L("青", "Cyan"),
            L("洋红", "Magenta"), L("黄", "Yellow"),
        ]
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Block("") {
                GaugeRow(L("亮度", "Brightness"), 0x10); Rule()
                GaugeRow(L("对比度", "Contrast"), 0x12); Rule()
                GaugeRow(L("色彩饱和度", "Saturation"), 0xe008, max: 20); Rule()
                GaugeRow(L("锐度", "Sharpness"), 0x87, max: 10); Rule()
                GaugeRow(L("低蓝光", "Low Blue Light"), 0xe00b, max: 10)
            }
            Block("") {
                Choice(
                    L("画面模式", "Picture Mode"), 0xe02c,
                    (0...min(10, p.data[0xe02c]?.maximum ?? 10)).map(p.modeName),
                    active: p.value(0xe053) == 0)
                Rule()
                Choice("Gamma", 0xe007, [L("关闭", "Off"), "1.8", "2.0", "2.2", "2.4", "2.6"]); Rule()
                Choice(
                    L("色温", "Color Temperature"), 0x14,
                    ["5000 K", "6500 K", "8200 K", "9300 K", L("用户自定义", "Custom")],
                    values: [4, 5, 7, 8, 11])
                if p.value(0x14) == 11 {
                    Rule(); GaugeRow(L("红色增益", "Red Gain"), 0xe004, "circle.fill", color: .red)
                    Rule(); GaugeRow(L("绿色增益", "Green Gain"), 0xe005, "circle.fill", color: .green)
                    Rule(); GaugeRow(L("蓝色增益", "Blue Gain"), 0xe006, "circle.fill", color: .blue)
                }
            }
            HStack {
                Note(L("切换模式可能改变亮度和色彩。", "Switching modes can change brightness and color."))
                Spacer()
                Button(L("命名当前模式…", "Rename Mode…")) {
                    target = p.value(0xe02c) ?? 0
                    newLabel = p.modeNames[String(target)] ?? ""
                    naming = true
                }.buttonStyle(ActionStyle()).fixedSize().disabled(p.value(0xe02c) == nil || p.busy)
            }
            Block("") {
                Row(L("六轴颜色", "Six-Axis Color")) {
                    let label = L("允许调整六轴颜色", "Allow six-axis color adjustments")
                    Toggle(label, isOn: $advanced).labelsHidden().controlSize(.small)
                        .accessibilityLabel(label)
                }
                if advanced {
                    Rule()
                    let colors = Picker(L("颜色", "Color"), selection: $axis) {
                        ForEach(axes.indices, id: \.self) { i in Text(axes[i]).tag(i) }
                    }
                    ViewThatFits(in: .horizontal) {
                        colors.labelsHidden().pickerStyle(.segmented)
                        colors.labelsHidden().pickerStyle(.segmented).controlSize(.small)
                        colors.pickerStyle(.menu)
                    }.padding(.vertical, 10)
                    GaugeRow(L("饱和度", "Saturation"), 0xe073 + axis * 2).id(axis * 2); Rule()
                    GaugeRow(L("色调", "Hue"), 0xe074 + axis * 2).id(axis * 2 + 1)
                    Note(
                        L(
                            "刻度因固件而异。请记下原值，并核对机身菜单。",
                            "Ranges vary by firmware. Note the original values and check the display menu.")
                    )
                    .padding(.vertical, 8)
                }
            }
        }.sheet(isPresented: $naming) {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("命名模式 \(target)", "Rename Mode \(target)")).font(face(16, 600))
                TextField(L("模式名称", "Mode name"), text: $newLabel).entry()
                Note(
                    L(
                        "名称仅保存在此 Mac 上。留空可恢复编号。",
                        "Names are saved only on this Mac. Leave blank to use the mode number."))
                HStack {
                    Spacer()
                    Button(L("取消", "Cancel")) { naming = false }.keyboardShortcut(.cancelAction)
                    Button(L("保存", "Save")) {
                        p.labelMode(target, newLabel); naming = false
                    }.keyboardShortcut(.defaultAction)
                }
            }.dialog()
        }
    }
}

struct SettingsPane: View {
    @EnvironmentObject private var p: Panel
    private var shortcuts: [String] {
        [
            L("超清动态", "Motion Clarity"), L("黑平衡", "AI Black Equalizer"), L("低蓝光", "Low Blue Light"),
            L("音量", "Volume"), L("输入源", "Input Source"), L("对比度", "Contrast"), L("亮度", "Brightness"),
            L("画面模式", "Picture Mode"), "KVM",
        ]
    }
    @LocalState private var edit = false
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Block("") {
                GaugeRow(L("透明度", "Transparency"), 0xe02f, max: 5); Rule()
                Choice(
                    L("显示时间", "Menu Timeout"), 0xe030, (1...6).map { L("\($0 * 5) 秒", "\($0 * 5) sec") },
                    values: [5, 10, 15, 20, 25, 30])
                Rule()
                Choice(
                    L("电源指示灯", "Power LED"), 0xe031,
                    [L("常亮", "Always On"), L("关闭", "Off"), L("仅待机时亮", "Standby Only")])
            }
            Block(L("摇杆快捷键", "Joystick Shortcuts")) {
                let label = L("允许修改快捷键", "Edit Shortcuts")
                Row(label) {
                    Toggle(label, isOn: $edit).labelsHidden().controlSize(.small)
                }
                let directions = [L("向上", "Up"), L("向下", "Down"), L("向右", "Right"), L("向左", "Left")]
                let choices = shortcuts.enumerated().map { "\($0.offset) · \($0.element)" }
                ForEach([0, 1, 3, 2], id: \.self) { num in
                    Rule()
                    Choice(
                        directions[num], 0xe032 + num, choices, active: edit,
                        icon: ["arrow.up", "arrow.down", "arrow.right", "arrow.left"][num])
                }
            }
            if edit {
                Note(
                    L(
                        "名称参考同系列机型。修改后请在机身菜单中核对。",
                        "Names may vary by model. Check the shortcuts in the display menu after editing."))
            }
            Block(L("设备信息", "Device Info")) {
                Row(L("显示器", "Display")) {
                    Text(p.selected.map { p.displayName($0) } ?? "—").foregroundStyle(.secondary)
                }
                Rule()
                Row(L("固件返回值", "Firmware Code")) {
                    Text(p.value(0xe038).map { String(format: "0x%04X", $0) } ?? "—").foregroundStyle(
                        .secondary)
                }
            }
        }
    }
}
