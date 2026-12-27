// Run with bash preview.sh. Links only the in-process display fixtures.
import AppKit
import SwiftUI

@main @MainActor struct Previews {
    static func wait(_ model: Panel) async throws {
        for _ in 0..<300 {
            if !model.reading && !model.busy { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        fatalError("Fixture did not finish reading")
    }
    static func main() async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let language = PanelLanguage(rawValue: CommandLine.arguments[2])!
        InterfaceLanguage.shared.select(language, persist: false)
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let suite = UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        let model = Panel(prefs: prefs)
        let window = NSWindow(
            contentRect: .init(x: 0, y: 0, width: 470, height: 550),
            styleMask: [.titled, .resizable, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = .windowBackgroundColor
        let view = NSHostingView(rootView: LocalizedPanel().environmentObject(model))
        window.contentView = view
        let generic = Monitor(id: 2, product: 0x2222, name: "M32U", extended: false)
        availableDisplays = [fixtureMO, generic]
        fixtureValues[0x10] = 68
        fixtureValues[0x62] = 32
        maxima = [0x87: 10, 0x8d: 2]
        model.refresh()
        try await wait(model)
        let pages: [String: Page] = [
            "more": .more, "remote": .remote, "image": .image, "input": .input, "dual": .dual, "game": .game,
            "desktop": .desktop, "system": .system, "profiles": .profiles,
        ]
        var captures = [String: CGImage]()
        for name in [
            "select", "standard", "extended", "light", "dark", "remote", "more", "image", "input", "dual",
            "game", "desktop", "system", "profiles", "compact", "dense", "partial", "offline",
        ] {
            let dark = ["extended", "remote", "dark", "image", "game", "system", "dense"].contains(name)
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.appearance = NSApp.appearance
            let small = name == "compact"
            window.setContentSize(small ? NSSize(width: 428, height: 470) : NSSize(width: 470, height: 550))
            switch name {
            case "standard":
                unsupported = [0x87, 0x8d]
                model.select(generic)
            case "extended":
                unsupported = []
                fixtureValues[0x10] = 82
                fixtureValues[0x62] = 35
                model.select(fixtureMO)
            case "light": availableDisplays = [fixtureMO]; model.refresh()
            case "compact": model.go(.quick)
            case "dense":
                availableDisplays = [generic]; model.refresh()
                try await wait(model)
                if model.selected != generic { model.select(generic) }
            case "partial": unsupported = [0x60, 0x87, 0x62, 0x8d]; model.refresh()
            case "offline": availableDisplays = []; model.refresh()
            default: if let page = pages[name] { model.go(page) }
            }
            try await wait(model)
            if model.selected != nil {
                model.current = DesktopMode(
                    id: 1, width: 2560, height: 1440, hz: model.extended ? 240 : 144, retina: true)
            }
            try await Task.sleep(for: .milliseconds(235))
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            let bounds = view.bounds
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * 2), pixelsHigh: Int(bounds.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = bounds.size
            view.cacheDisplay(in: bounds, to: rep)
            let url = output.appendingPathComponent(name + ".png")
            try rep.representation(using: .png, properties: [:])!.write(to: url)
            if ["select", "standard", "extended", "remote"].contains(name) { captures[name] = rep.cgImage! }
        }
        try Gallery.render(
            captures["standard"]!, captures["extended"]!, to: output.appendingPathComponent("overview.png"))
        try Gallery.render(
            captures["select"]!, captures["remote"]!, to: output.appendingPathComponent("tools.png"))
        print(
            language.label, TypeSet.native(14, 500).fontName, TypeSet.installed.count, "registered fonts,",
            writes.count, "writes")
        precondition(writes.isEmpty)
        prefs.removePersistentDomain(forName: suite)
        exit(0)
    }
}
