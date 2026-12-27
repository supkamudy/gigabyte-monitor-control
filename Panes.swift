import SwiftUI
import AppKit

struct Sources: View {
    @EnvironmentObject private var p: Panel
    var body: some View {
        Block("") { Choice("输入源", 0xe02d, inputNames, active: !p.reading, icon: "cable.connector.horizontal") }
    }
}

struct KVMButton: View {
    @EnvironmentObject var p: Panel
    var body: some View {
        Button("切换 KVM…") { p.kvm() }.disabled(!p.canKVM)
            .help("请先启用 KVM 键，并将两个 USB 上行口配对到不同输入源。")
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

    private var visibleCodes: [Int] {
        if p.extended { return [0x10, 0x62, 0x8d, 0xe02d] }
        return [0x10, 0x12, 0x87, 0x62, 0x8d, 0x60].filter { p.data[$0] != nil }
    }

    private var subtitle: String {
        if !p.online { return p.reading ? "正在读取…" : "DDC/CI 未响应" }
        if let d = p.current { return "\(d.width) × \(d.height)  ·  \(d.rateText)" }
        return "已连接"
    }

    @ViewBuilder private func display(height: CGFloat) -> some View {
        if let device = Self.device {
            Image(nsImage: device).resizable().interpolation(.high)
                .frame(width: height * 1.33, height: height)
                .accessibilityHidden(true)
                .saturation(p.online || p.reading ? 1 : 0)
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
                        Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(!canSelect).help("切换显示器")
            } else {
                name.textSelection(.enabled)
            }
            Text(subtitle).font(face(13, 500)).foregroundStyle(.secondary)
        }
    }

    private func heading(_ monitor: Monitor, count: Int) -> some View {
        let space = room - CGFloat(max(0, count - 4)) * 51
        return Group {
            if space < 450 {
                HStack(spacing: 14) {
                    display(height: 54)
                    details(monitor, compact: true)
                }.frame(height: max(54, space - 345))
            } else {
                VStack(spacing: 4) {
                    display(height: min(118, max(57, space - 396)))
                    details(monitor, compact: false)
                }
            }
        }.frame(maxWidth: .infinity).padding(.top, 3).padding(.bottom, 5)
    }

    private var discovery: some View {
        VStack(spacing: 16) {
            display(height: 118)
            if p.reading {
                Text("正在查找显示器…").foregroundStyle(.secondary)
            } else if p.monitors.isEmpty {
                Text("未连接技嘉显示器").font(face(18, 600))
                if !p.warning {
                    Note("请检查视频线连接，确认显示器已开启 DDC/CI。")
                    Button("重新查找") { p.refresh() }.buttonStyle(ActionStyle())
                }
            } else {
                Text("选择显示器").font(face(18, 600))
                Block("") {
                    ForEach(p.monitors) { monitor in
                        if monitor.id != p.monitors.first?.id { Rule() }
                        Button {
                            p.select(monitor)
                        } label: {
                            Row(p.displayName(monitor), icon: "display") {
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }.frame(minHeight: 46).contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(!canSelect)
                    }
                }
            }
        }.frame(maxWidth: .infinity, minHeight: max(0, room - 65))
    }

    @ViewBuilder private func control(_ code: Int) -> some View {
        switch code {
        case 0x10: GaugeRow("亮度", code, "sun.max")
        case 0x12: GaugeRow("对比度", code, "circle.lefthalf.filled")
        case 0x87: GaugeRow("锐度", code, "triangle")
        case 0x62: GaugeRow("音量", code, p.value(0x8d) == 1 ? "speaker" : "speaker.wave.2")
        case 0x8d: SwitchRow("静音", code, off: 2, icon: "speaker.slash").frame(minHeight: 44)
        case 0x60:
            Row("输入源", icon: "cable.connector.horizontal") {
                Text(p.source(code)).foregroundStyle(.secondary)
            }.frame(minHeight: 45)
        case 0xe02d:
            Choice("输入源", code, inputNames, active: !p.reading, icon: "cable.connector.horizontal")
                .frame(minHeight: 45)
        default: EmptyView()
        }
    }

    var body: some View {
        if let monitor = p.selected {
            let codes = visibleCodes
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
                    Note("未读到可用设置。请在显示器菜单中开启 DDC/CI 后刷新。")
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
                Block("当前设置") {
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
                    Button("保存为新方案…") {
                        name = ""; editing = true
                    }.disabled(!canSave)
                }
            } else if p.reading {
                Note("正在读取显示器…")
            } else {
                Note("当前没有可保存的设置。请检查 DDC/CI 后刷新。")
            }
            if !p.profiles.isEmpty {
                Block("已保存") {
                    ForEach(p.profiles) { profile in
                        if p.profiles.first?.id != profile.id { Rule() }
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(profile.name).font(face(14, 600)).lineLimit(1)
                                Text(profile.summary).font(face(12)).foregroundStyle(.secondary).fixedSize(
                                    horizontal: false, vertical: true)
                            }
                            Spacer()
                            Button("应用…") { p.apply(profile) }.disabled(!canApply(profile))
                            Button {
                                p.delete(profile)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless).accessibilityLabel("删除方案 \(profile.name)")
                        }.padding(.vertical, 12)
                    }
                }
            }
        }.sheet(isPresented: $editing) {
            VStack(alignment: .leading, spacing: 14) {
                Text("保存为新方案").font(face(16, 600))
                TextField("方案名称", text: $name).entry()
                HStack {
                    Spacer()
                    Button("取消") { editing = false }.keyboardShortcut(.cancelAction)
                    Button("保存") {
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
    private let names = ["打开菜单或确认", "向上", "向下，主菜单中会关机", "向右", "向左"]
    private let icons = ["circle", "chevron.up", "chevron.down", "chevron.right", "chevron.left"]
    private let keys: [KeyEquivalent] = [.return, .upArrow, .downArrow, .rightArrow, .leftArrow]
    private let positions: [(CGFloat, CGFloat)] = [(0, 0), (0, -1), (0, 1), (1, 0), (-1, 0)]
    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(Color(nsColor: .controlBackgroundColor))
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
                                Text("菜单").font(face(15, 600))
                            } else {
                                Image(systemName: icons[i]).font(.system(size: 17, weight: .semibold))
                            }
                        }.frame(width: main ? 76 : 48, height: main ? 76 : 48)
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
                    .offset(x: positions[i].0 * 73, y: positions[i].1 * 73)
                }
            }.frame(width: 208, height: 208).opacity(p.online ? 1 : 0.45).padding(.top, 6)
            Note("方向键移动，回车确认。菜单约 \(p.value(0xe030) ?? 15) 秒后自动关闭。")
            Block("显示器主菜单") {
                HStack {
                    hint("arrow.up", "设置"); hint("arrow.right", "游戏辅助")
                }.frame(height: 41)
                Rule()
                HStack {
                    hint("arrow.left", "OLED 保护"); hint("arrow.down", "关闭显示器", true)
                }.frame(height: 41)
            }
            Note("未打开菜单时，方向键会触发机身快捷键，可能切换输入源或 KVM。")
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
    private let axes = ["红", "绿", "蓝", "青", "洋红", "黄"]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Block("") {
                GaugeRow("亮度", 0x10); Rule()
                GaugeRow("对比度", 0x12); Rule()
                GaugeRow("色彩饱和度", 0xe008, max: 20); Rule()
                GaugeRow("锐度", 0x87, max: 10); Rule()
                GaugeRow("低蓝光", 0xe00b, max: 10)
            }
            Block("") {
                Choice(
                    "画面模式", 0xe02c, (0...min(10, p.data[0xe02c]?.maximum ?? 10)).map(p.modeName),
                    active: p.value(0xe053) == 0)
                Rule()
                Choice("Gamma", 0xe007, ["关闭", "1.8", "2.0", "2.2", "2.4", "2.6"]); Rule()
                Choice(
                    "色温", 0x14, ["5000 K", "6500 K", "8200 K", "9300 K", "用户自定义"], values: [4, 5, 7, 8, 11])
                if p.value(0x14) == 11 {
                    Rule(); GaugeRow("红色增益", 0xe004, "circle.fill", color: .red)
                    Rule(); GaugeRow("绿色增益", 0xe005, "circle.fill", color: .green)
                    Rule(); GaugeRow("蓝色增益", 0xe006, "circle.fill", color: .blue)
                }
            }
            HStack {
                Note("切换模式可能改变亮度和色彩。")
                Spacer()
                Button("命名当前模式…") {
                    target = p.value(0xe02c) ?? 0
                    newLabel = p.modeNames[String(target)] ?? ""
                    naming = true
                }.disabled(p.value(0xe02c) == nil || p.busy)
            }
            Block("") {
                Row("六轴颜色") {
                    Toggle("允许调整六轴颜色", isOn: $advanced).labelsHidden().controlSize(.small)
                        .accessibilityLabel("允许调整六轴颜色")
                }
                if advanced {
                    Rule()
                    Picker("颜色", selection: $axis) {
                        ForEach(axes.indices, id: \.self) { i in Text(axes[i]).tag(i) }
                    }.labelsHidden().pickerStyle(.segmented).padding(.vertical, 10)
                    GaugeRow("饱和度", 0xe073 + axis * 2).id(axis * 2); Rule()
                    GaugeRow("色调", 0xe074 + axis * 2).id(axis * 2 + 1)
                    Note("刻度因固件而异。请记下原值，并核对机身菜单。").padding(.vertical, 8)
                }
            }
        }.sheet(isPresented: $naming) {
            VStack(alignment: .leading, spacing: 14) {
                Text("命名模式 \(target)").font(face(16, 600))
                TextField("模式名称", text: $newLabel).entry()
                Note("名称仅保存在此 Mac 上。留空可恢复编号。")
                HStack {
                    Spacer()
                    Button("取消") { naming = false }.keyboardShortcut(.cancelAction)
                    Button("保存") {
                        p.labelMode(target, newLabel); naming = false
                    }.keyboardShortcut(.defaultAction)
                }
            }.dialog()
        }
    }
}

struct SettingsPane: View {
    @EnvironmentObject private var p: Panel
    private let shortcuts = ["超清动态", "黑平衡", "低蓝光", "音量", "输入源", "对比度", "亮度", "画面模式", "KVM"]
    @LocalState private var edit = false
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Block("") {
                GaugeRow("透明度", 0xe02f, max: 5); Rule()
                Choice("显示时间", 0xe030, (1...6).map { "\($0*5) 秒" }, values: [5, 10, 15, 20, 25, 30]); Rule()
                Choice("电源指示灯", 0xe031, ["常亮", "关闭", "仅待机时亮"])
            }
            Block("摇杆快捷键") {
                Row("允许修改快捷键") {
                    Toggle("允许修改快捷键", isOn: $edit).labelsHidden().controlSize(.small)
                }
                ForEach([0, 1, 3, 2], id: \.self) { num in
                    Rule()
                    Choice(
                        ["向上", "向下", "向右", "向左"][num], 0xe032 + num,
                        shortcuts.indices.map { String($0) + " · " + shortcuts[$0] }, active: edit,
                        icon: ["arrow.up", "arrow.down", "arrow.right", "arrow.left"][num])
                }
            }
            if edit { Note("名称参考同系列机型。修改后请在机身菜单中核对。") }
            Block("设备信息") {
                Row("显示器") { Text(p.selected.map { p.displayName($0) } ?? "—").foregroundStyle(.secondary) };
                Rule()
                Row("固件返回值") {
                    Text(p.value(0xe038).map { String(format: "0x%04X", $0) } ?? "—").foregroundStyle(
                        .secondary)
                }
            }
        }
    }
}
