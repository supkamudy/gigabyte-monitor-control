import SwiftUI
import AppKit

// Keep the native tracking behavior, keyboard and accessibility of NSSlider.
private struct Track: NSViewRepresentable {
    let value: Int
    let limit: Int
    let name: String
    let changed: (Int) -> Void
    let ended: () -> Void
    @Environment(\.isEnabled) var enabled
    final class Coordinator: NSObject {
        var parent: Track
        init(_ parent: Track) { self.parent = parent }
        var pending: DispatchWorkItem?
        @objc func moved(_ s: NSSlider) {
            pending?.cancel()
            parent.changed(Int(s.doubleValue.rounded()))
            // Mouse-up is handled by the slider subclass. Coalesce arrow key steps.
            if (s as? TrackedSlider)?.dragging != true {
                // Keep the original display binding if the view updates before the timer fires.
                let item = DispatchWorkItem(block: parent.ended)
                pending = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: item)
            }
        }
    }
    // Keep NSSlider's tracking, key events and VoiceOver behavior. The bar
    // uses the same accent and thumb treatment in active and inactive windows.
    final class SliderCell: NSSliderCell {
        override func drawBar(inside bounds: NSRect, flipped: Bool) {
            let x = knobThickness / 2
            let bar = NSRect(
                x: bounds.minX + x, y: (bounds.midY - 2.5).rounded(.down),
                width: max(0, bounds.width - 2 * x), height: 5)
            let path = NSBezierPath(roundedRect: bar, xRadius: 2.5, yRadius: 2.5)
            NSColor.labelColor.withAlphaComponent(0.14).setFill()
            path.fill()
            let ratio = CGFloat((doubleValue - minValue) / max(1, maxValue - minValue))
            let fill = NSRect(x: bar.minX, y: bar.minY, width: bar.width * ratio, height: bar.height)
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: fill, xRadius: 2.5, yRadius: 2.5).fill()
        }
        override func drawKnob(_ rect: NSRect) {
            let thumb = NSRect(x: rect.midX - 8.5, y: rect.midY - 8.5, width: 17, height: 17)
            let path = NSBezierPath(ovalIn: thumb)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.20)
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            shadow.shadowBlurRadius = 2
            shadow.set()
            NSColor.white.setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSColor.black.withAlphaComponent(0.12).setStroke()
            path.lineWidth = 0.5
            path.stroke()
        }
    }
    final class TrackedSlider: NSSlider {
        var dragging = false
        weak var coordinator: Coordinator?
        override func mouseDown(with event: NSEvent) {
            guard isEnabled, let binding = coordinator?.parent else { return }
            coordinator?.pending?.cancel()
            dragging = true
            super.mouseDown(with: event)
            dragging = false
            binding.changed(Int(doubleValue.rounded()))
            binding.ended()
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> TrackedSlider {
        let s = TrackedSlider(frame: .zero)
        s.cell = SliderCell()
        s.controlSize = .regular
        s.sliderType = .linear
        s.trackFillColor = .controlAccentColor
        s.minValue = 0; s.maxValue = Double(limit); s.doubleValue = Double(value)
        s.coordinator = context.coordinator
        s.target = context.coordinator; s.action = #selector(Coordinator.moved(_:))
        s.isContinuous = true; s.altIncrementValue = 1
        s.setContentHuggingPriority(.defaultLow, for: .horizontal)
        s.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        s.setAccessibilityLabel(name)
        return s
    }
    func updateNSView(_ s: TrackedSlider, context: Context) {
        context.coordinator.parent = self
        s.isEnabled = enabled
        if !s.dragging {
            s.maxValue = Double(limit)
            s.doubleValue = Double(value)
        }
        s.needsDisplay = true
    }
    static func dismantleNSView(_ view: TrackedSlider, coordinator: Coordinator) {
        coordinator.pending?.cancel()
    }
}
struct GaugeRow: View {
    @EnvironmentObject var panel: Panel
    let title: String
    let code: Int
    let icon: String?
    var limit: Int
    var active: Bool
    var symbolColor: Color?
    @LocalState private var draft: Int?
    init(
        _ title: String, _ code: Int, _ icon: String? = nil, max: Int = 100, active: Bool = true,
        color: Color? = nil
    ) {
        self.title = title; self.code = code; self.icon = icon; limit = max; self.active = active;
        symbolColor = color
    }
    var body: some View {
        let r = panel.data[code]
        let target = panel.selected
        let page = panel.page
        let top = Swift.max(1, Swift.min(limit, r?.maximum ?? limit))
        let n = draft ?? r?.value ?? 0
        let valid = r != nil && active && panel.online && (r?.maximum ?? 0) > 0 && (r?.value ?? 0) <= top
        let quick = panel.page == .quick
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                if let icon {
                    if let symbolColor {
                        Image(systemName: icon).foregroundStyle(symbolColor).font(.system(size: 11)).frame(
                            width: 16)
                    } else {
                        Symbol(icon)
                    }
                }
                Text(title).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }.frame(
                width: quick
                    ? (InterfaceLanguage.shared.value == .english ? 115 : 84)
                    : (InterfaceLanguage.shared.value == .english ? 125 : (icon == nil ? 80 : 99)),
                alignment: .leading)
            Track(
                value: n, limit: top, name: title, changed: { draft = $0 },
                ended: {
                    guard let draft, panel.selected == target, panel.page == page,
                        !panel.reading, panel.confirm == nil
                    else { self.draft = nil; return }
                    panel.change(code, draft, title)
                    if !panel.busy { self.draft = nil }
                }
            ).frame(minWidth: 72, maxWidth: .infinity, minHeight: 26, maxHeight: 26)
            Text(r == nil ? "—" : String(n) + (quick && top == 100 ? "%" : ""))
                .monospacedDigit()
                .font(face(quick ? 14 : 13, 500))
                .foregroundStyle(draft == nil ? Color.secondary : Color.accentColor)
                .frame(width: quick ? 46 : 34, alignment: .trailing).lineLimit(1)
                .accessibilityHidden(true)
        }.help("\(title)  0 – \(top)")
            .frame(minHeight: quick && !panel.denseControls ? 44 : 40)
            .opacity(valid ? 1 : 0.55).disabled(!valid || panel.busy || panel.reading)
            .onChange(of: panel.busy) { _, busy in if !busy { draft = nil } }
            .onDisappear { draft = nil }
    }
}

struct Choice: View {
    @EnvironmentObject var panel: Panel
    let title: String
    let code: Int
    let labels: [String]
    let tags: [Int]
    let active: Bool
    var icon: String?
    init(
        _ title: String, _ code: Int, _ labels: [String], values: [Int]? = nil, active: Bool = true,
        icon: String? = nil
    ) {
        self.title = title; self.code = code; self.labels = labels; self.tags = values ?? Array(labels.indices);
        self.active = active; self.icon = icon
    }
    var body: some View {
        let v = panel.value(code) ?? -1
        let target = panel.selected
        let selected = tags.firstIndex(of: v).map { labels[$0] } ?? (v < 0 ? "—" : L("当前值 \(v)", "Value \(v)"))
        let usable = active && v >= 0 && panel.online
        Row(title, icon: icon) {
            Menu {
                ForEach(labels.indices, id: \.self) { i in
                    Button {
                        guard panel.selected == target else { return }
                        panel.change(code, tags[i], title)
                    } label: {
                        if tags[i] == v { Label(labels[i], systemImage: "checkmark") } else { Text(labels[i]) }
                    }
                }
            } label: {
                Text(selected).lineLimit(1).foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton).fixedSize()
            .accessibilityLabel(title).accessibilityValue(selected)
        }.opacity(usable ? 1 : 0.55).disabled(!usable || panel.busy || panel.reading)
    }
}

struct SwitchRow: View {
    @EnvironmentObject var panel: Panel
    let title: String
    let code: Int
    var off: Int
    var active: Bool
    var icon: String?
    init(_ title: String, _ code: Int, off: Int = 0, active: Bool = true, icon: String? = nil) {
        self.title = title; self.code = code; self.off = off; self.active = active; self.icon = icon
    }
    var body: some View {
        let target = panel.selected
        Row(title, icon: icon) {
            if panel.value(code) == nil {
                Text("—").foregroundStyle(.secondary)
            } else {
                Toggle(
                    title,
                    isOn: Binding(
                        get: { panel.value(code) == 1 },
                        set: {
                            guard panel.selected == target else { return }
                            panel.change(code, $0 ? 1 : off, title)
                        })
                )
                .labelsHidden().toggleStyle(.switch).controlSize(.small).accessibilityLabel(title)
            }
        }.disabled(!active || panel.value(code) == nil || !panel.online || panel.busy || panel.reading)
    }
}
