import AppKit
import SwiftUI

@main @MainActor struct InteractionTests {
    static func sliders(_ v: NSView) -> [NSSlider] {
        if let s = v as? NSSlider { return [s] }
        return v.subviews.flatMap { sliders($0) }
    }
    static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let model = Panel()
        model.refresh()
        while model.reading { try await Task.sleep(for: .milliseconds(10)) }
        precondition(model.online && model.value(0x10) == 87)
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 82), styleMask: .borderless, backing: .buffered,
            defer: false)
        let view = NSHostingView(
            rootView: GaugeRow(L("亮度", "Brightness"), 0x10, "sun.max").styled().environmentObject(model))
        w.contentView = view
        try await Task.sleep(for: .milliseconds(260))
        view.layoutSubtreeIfNeeded()
        let all = sliders(view)
        precondition(all.count == 1)
        let slider = all[0]
        precondition(slider.isEnabled && slider.intValue == 87)
        for v in [60, 61, 62] {
            slider.intValue = Int32(v)
            precondition(slider.sendAction(slider.action, to: slider.target))
            try await Task.sleep(for: .milliseconds(35))
        }
        precondition(writes.isEmpty)
        try await Task.sleep(for: .milliseconds(850))
        precondition(writes.count == 1 && writes[0].0 == 0x10 && writes[0].1 == 62)
        precondition(model.value(0x10) == 62 && !model.busy && !model.warning)
        // Change selection while an arrow-key edit is waiting to commit.
        availableDisplays = [fixtureMO, fixtureBasic]
        model.refresh()
        while model.reading { try await Task.sleep(for: .milliseconds(10)) }
        slider.intValue = 73
        precondition(slider.sendAction(slider.action, to: slider.target))
        model.select(fixtureBasic)
        try await Task.sleep(for: .milliseconds(500))
        precondition(writes.count == 1 && model.selected == fixtureBasic && model.value(0x10) == 62)
        print("Deferred slider edit cancelled across display selection.")
        print("Mocked slider input, deferred write and readback passed.")
        exit(0)
    }
}
