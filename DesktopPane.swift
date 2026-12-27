import AppKit
import Combine
import SwiftUI

private struct DesktopSize: Hashable {
    let width: Int
    let height: Int
    let retina: Bool

    init(_ mode: DesktopMode) {
        width = mode.width
        height = mode.height
        retina = mode.retina
    }

    var title: String { "\(width) × \(height)" + (retina ? "  HiDPI" : "") }
}

private extension DesktopMode {
    var rateLabel: String {
        hz == 0 ? L("自动", "Automatic") : hz.formatted(.number.precision(.fractionLength(0...2))) + " Hz"
    }
    var summary: String { DesktopSize(self).title + "   ·   " + rateLabel }
}

@MainActor
private final class DesktopPreview: ObservableObject {
    @Published private(set) var active: DesktopMode?
    @Published private(set) var options: [DesktopMode] = []
    @Published private(set) var selection: DesktopMode?
    @Published private(set) var seconds = 0
    @Published private(set) var message: String?
    @Published private(set) var failed = false

    private var monitor: Monitor?
    private var target: DesktopModes.Target?
    private weak var owner: NSWindow?
    private var timer: Task<Void, Never>?
    private var deadline: ContinuousClock.Instant?
    var previewing: Bool { deadline != nil }

    var sizes: [DesktopSize] {
        var seen = Set<DesktopSize>()
        return options.map(DesktopSize.init).filter { seen.insert($0).inserted }
    }

    func choose(_ mode: DesktopMode) {
        guard !previewing, options.contains(mode) else { return }
        selection = mode
        message = nil
    }

    func chooseSize(_ size: DesktopSize) {
        let rates = options.filter { DesktopSize($0) == size }
        let preferred = selection?.hz ?? 0
        if let mode = rates.min(by: { abs($0.hz - preferred) < abs($1.hz - preferred) }) {
            choose(mode)
        }
    }

    func select(_ monitor: Monitor?) {
        if monitor != self.monitor {
            restore()
            self.monitor = monitor
        }
        refresh(force: true)
    }

    func refresh(force: Bool = false) {
        guard !previewing else { return }
        let bound = DesktopModes.target(for: monitor)
        let live = bound.flatMap { DesktopModes.current(on: $0) }
        guard force || bound != target || live != active || options.isEmpty else { return }
        target = bound
        active = live
        options = bound.map { DesktopModes.available(on: $0) } ?? []
        selection = live.flatMap { options.contains($0) ? $0 : nil }
        message = nil
    }

    private func report(_ text: String, error: Bool = false) {
        refresh(force: true)
        failed = error
        message = text
    }

    func start(for selected: Monitor?) {
        guard !previewing, let active, let selection, active != selection else { return }
        guard let target, target.monitor == selected, DesktopModes.current(on: target) == active else {
            report(L("显示设置已改变，请重新选择。", "Display settings changed. Select a mode again."), error: true)
            return
        }

        owner = NSApp.keyWindow ?? NSApp.mainWindow
        do {
            try DesktopModes.apply(selection, on: target, replacing: active)
        } catch {
            report(error.localizedDescription, error: true)
            return
        }
        // Measure elapsed time, even if the Mac sleeps or the UI is briefly busy.
        let end = ContinuousClock.now.advanced(by: .seconds(15))
        deadline = end
        seconds = 15
        timer = Task {
            for left in (0..<15).reversed() {
                do {
                    try await Task.sleep(until: end.advanced(by: .seconds(-left)), clock: .continuous)
                } catch { return }
                guard !Task.isCancelled, deadline == end else { return }
                seconds = left
            }
            restore()
        }
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
        deadline = nil
        owner = nil
        seconds = 0
    }

    func closing(_ window: NSWindow?) {
        if let window, window === owner { restore() }
    }

    func restore(reason: String? = nil) {
        guard previewing, let active, let selection else { return }
        stopTimer()
        // Don't overwrite a change made elsewhere or write to a disconnected screen.
        guard let target, let live = DesktopModes.current(on: target) else {
            report(
                L(
                    "无法确认屏幕连接。预览未保存，请重新连接后检查桌面设置。",
                    "The display connection changed. The preview wasn’t saved. Reconnect the display and check its settings."
                ), error: true)
            return
        }
        if live != active {
            guard DesktopSize(live) == DesktopSize(selection), live.hz == selection.hz else {
                report(
                    L("显示模式已在其他地方更改，已结束预览。", "The display mode changed elsewhere, so the preview ended."),
                    error: true)
                return
            }
            do {
                try DesktopModes.apply(active, on: target, replacing: live)
            } catch {
                report(
                    L(
                        "恢复失败，请退出应用并检查系统显示设置。\(error.localizedDescription)",
                        "Couldn’t restore the previous mode. Quit the app and check Displays in System Settings. \(error.localizedDescription)"
                    ), error: true)
                return
            }
        }
        guard DesktopModes.current(on: target) == active else {
            report(
                L(
                    "未能确认原模式已恢复，请检查系统显示设置。",
                    "Couldn’t verify the previous mode. Check Displays in System Settings."), error: true)
            return
        }
        report(reason ?? L("已恢复原来的显示模式。", "Previous display mode restored."), error: reason != nil)
    }

    func keep(for selected: Monitor?) {
        guard let deadline, let selection else { return }
        guard let target, target.monitor == selected, ContinuousClock.now < deadline else { restore(); return }
        do {
            try DesktopModes.keep(selection, on: target)
            stopTimer()
            guard DesktopModes.current(on: target) == selection else {
                report(
                    L("无法确认新模式，请检查系统显示设置。", "Couldn’t verify the new mode. Check Displays in System Settings."),
                    error: true)
                return
            }
            report(L("已保留新设置，注销后恢复。", "These settings will stay in effect until you log out."))
        } catch {
            restore(
                reason: L(
                    "无法保留预览。\(error.localizedDescription)",
                    "Couldn’t keep these settings. \(error.localizedDescription)"))
        }
    }
}

struct DesktopPane: View {
    @EnvironmentObject private var panel: Panel
    @StateObject private var model = DesktopPreview()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Block(L("桌面缩放", "Display Scaling")) {
                Row(L("当前显示", "Current Mode")) {
                    Text(model.active?.summary ?? L("未读取", "Unavailable"))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                Rule()
                if let choice = model.selection {
                    pickers(choice)
                } else {
                    HStack(spacing: 12) {
                        Note(
                            L(
                                "未能确认可恢复的显示模式。请关闭镜像，并确保只连接了一台此型号的显示器。",
                                "A safe preview is unavailable. Turn off mirroring and connect only one display of this model."
                            ))
                        Spacer(minLength: 0)
                        Button(L("重新读取", "Refresh")) { model.refresh(force: true) }
                            .buttonStyle(ActionStyle())
                    }
                    .padding(.vertical, 8)
                }
            }
            if let choice = model.selection {
                Note(
                    L(
                        "预览后 15 秒内未确认将自动恢复。确认后保留至注销。",
                        "The preview reverts after 15 seconds unless you confirm. Confirmed settings last until you log out."
                    ))
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button(L("撤销选择", "Reset")) {
                        if let current = model.active { model.choose(current) }
                    }
                    .buttonStyle(ActionStyle())
                    Button(L("预览设置", "Preview")) { model.start(for: panel.selected) }
                        .buttonStyle(ActionStyle(primary: true))
                }
                .disabled(choice == model.active || model.previewing)
            }
            if let message = model.message {
                Label(message, systemImage: model.failed ? "exclamationmark.triangle" : "checkmark.circle")
                    .font(face(12))
                    .foregroundStyle(model.failed ? Ink.warning : Ink.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if panel.selected?.extended == true {
                Note(
                    L(
                        "如需缩小屏幕实际显示区域，请在「按键遥控」按中键再向右，设置战术开关。",
                        "To shrink the image area, open Remote, press Menu, then press Right to configure Tactical Switch."
                    ))
            }
        }
        .onChange(of: panel.selected, initial: true) { _, monitor in model.select(monitor) }
        .onDisappear { model.restore() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
                .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
        ) { _ in model.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) {
            model.closing($0.object as? NSWindow)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            model.restore()
        }
        .sheet(isPresented: Binding(get: { model.previewing }, set: { if !$0 { model.restore() } })) {
            confirmation
                .interactiveDismissDisabled()
                .onDisappear { model.restore() }
        }
    }

    @ViewBuilder
    private func pickers(_ choice: DesktopMode) -> some View {
        let size = DesktopSize(choice)
        let sizes = model.sizes
        Row(L("分辨率", "Resolution")) {
            Picker(L("分辨率", "Resolution"), selection: Binding(get: { size }, set: model.chooseSize)) {
                ForEach([true, false], id: \.self) { retina in
                    let group = sizes.filter { $0.retina == retina }
                    if !group.isEmpty {
                        Section(retina ? "HiDPI" : L("标准", "Standard")) {
                            ForEach(group, id: \.self) { option in
                                Text(option.title).tag(option)
                            }
                        }
                    }
                }
            }
            .pickerStyle(.menu).labelsHidden().fixedSize()
            .disabled(model.previewing)
        }
        Rule()
        Row(L("刷新率", "Refresh Rate")) {
            Picker(L("刷新率", "Refresh Rate"), selection: Binding(get: { choice }, set: model.choose)) {
                ForEach(model.options.filter { DesktopSize($0) == size }) { mode in
                    Text(mode.rateLabel).tag(mode)
                }
            }
            .pickerStyle(.menu).labelsHidden().fixedSize()
            .disabled(model.previewing)
        }
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("保留新的显示设置？", "Keep these display settings?")).font(face(15, 600))
            Text(model.selection?.summary ?? "").monospacedDigit()
            Text(
                L(
                    "\(model.seconds) 秒后自动恢复原设置",
                    model.seconds == 1 ? "Reverting in 1 second" : "Reverting in \(model.seconds) seconds")
            )
            .font(face(12)).monospacedDigit().foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(L("恢复原设置", "Revert")) { model.restore() }
                    .buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Button(L("保留至注销", "Keep Until Logout")) { model.keep(for: panel.selected) }
                    .buttonStyle(ActionStyle(primary: true))
            }
            .padding(.top, 8)
        }
        .padding(22)
        .frame(width: 340).styled()
    }
}
