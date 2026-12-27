import SwiftUI
import AppKit

typealias LocalState<Value> = SwiftUI.State<Value>
let appName = "GIGABYTE Control Center"

enum Ink {
    static let accent = Color.accentColor, muted = Color.secondary, warning = Color.orange
    static let bg = Color(nsColor: .windowBackgroundColor)
    static let symbol = Color(nsColor: .secondaryLabelColor)
    static let chevron = Color.primary.opacity(0.40)
    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(.sRGB, red: 0.108, green: 0.109, blue: 0.12)
            : Color(.sRGB, red: 0.952, green: 0.954, blue: 0.966)
    }
}

// Optional local fonts. Process-only registration, with system fallbacks.
enum TypeSet {
    static let files: [(Int, String, String)] = [
        (400, "CaustenRound-Regular.otf", "CaustenRound-Regular"),
        (500, "CaustenRound-Medium.otf", "CaustenRound-Medium"),
        (600, "CaustenRound-SemiBold.otf", "CaustenRound-SemiBold"),
        (700, "CaustenRound-Bold.otf", "CaustenRound-Bold"),
        (400, "AlibabaPuHuiTi-3-55-Regular.woff2", "AlibabaPuHuiTi_3_55_Regular"),
        (500, "AlibabaPuHuiTi-3-65-Medium.woff2", "AlibabaPuHuiTi_3_65_Medium"),
        (700, "AlibabaPuHuiTi-3-85-Bold.woff2", "AlibabaPuHuiTi_3_85_Bold"),
    ]
    static let installed: Set<String> = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        var folders = [support.appendingPathComponent("DisplayPanel/PersonalFonts", isDirectory: true)]
        if let local = Bundle.main.object(forInfoDictionaryKey: "LocalFontDirectory") as? String {
            folders.insert(support.appendingPathComponent(local, isDirectory: true), at: 0)
        }
        var ok = Set<String>()
        for (_, name, psName) in files {
            for folder in folders {
                let url = folder.appendingPathComponent(name)
                guard
                    let props = try? url.resourceValues(forKeys: [
                        .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
                    ]),
                    props.isRegularFile == true, props.isSymbolicLink != true,
                    (props.fileSize ?? Int.max) < 6_000_000
                else { continue }
                if CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) { break }
            }
            if NSFont(name: psName, size: 14) != nil { ok.insert(psName) }
        }
        return ok
    }()
    static let descriptors: [Int: NSFontDescriptor] = {
        var result = [Int: NSFontDescriptor]()
        for weight in [400, 500, 600, 700] {
            let latin = files.first { $0.0 == weight && $0.1.hasSuffix(".otf") }!.2
            let chinese = files.first { $0.0 == (weight == 600 ? 700 : weight) && $0.1.hasSuffix(".woff2") }!.2
            let fallback = NSFont.systemFont(
                ofSize: 14,
                weight: weight == 400 ? .regular : weight == 500 ? .medium : weight == 600 ? .semibold : .bold)
            let first =
                installed.contains(latin) ? NSFontDescriptor(name: latin, size: 0) : fallback.fontDescriptor
            let cn =
                installed.contains(chinese)
                ? chinese
                : (weight >= 600
                    ? "PingFangSC-Semibold" : weight >= 500 ? "PingFangSC-Medium" : "PingFangSC-Regular")
            result[weight] = first.addingAttributes([.cascadeList: [NSFontDescriptor(name: cn, size: 0)]])
        }
        return result
    }()
    static func native(_ size: CGFloat, _ weight: Int) -> NSFont {
        NSFont(descriptor: descriptors[weight] ?? descriptors[500]!, size: size)
            ?? NSFont.systemFont(ofSize: size)
    }
}

func face(_ size: CGFloat = 13, _ weight: Int = 400) -> Font {
    Font(TypeSet.native(size, weight))
}

struct ActionStyle: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(face()).lineLimit(1).fixedSize()
            .padding(.horizontal, 13).frame(height: 26)
            .foregroundStyle(primary ? Color.white : Color.primary)
            .background(primary ? Color.accentColor : Color.primary.opacity(0.075), in: Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.58 : 1) : 0.42)
    }
}

extension View {
    func dialog(_ width: CGFloat = 366) -> some View {
        self.padding(22).frame(width: width).styled()
    }
    func styled() -> some View { self.font(face()).toggleStyle(.switch) }
    func entry() -> some View { self.textFieldStyle(.roundedBorder).controlSize(.large) }
    func groupSurface() -> some View { modifier(PanelSurface()) }
}
private struct PanelSurface: ViewModifier {
    @Environment(\.colorScheme) var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        content.background(scheme == .dark ? Color.white.opacity(0.066) : Color.white, in: shape)
            .overlay(
                shape.strokeBorder(Color.primary.opacity(scheme == .dark ? 0.095 : 0.10), lineWidth: 0.65)
                    .allowsHitTesting(false))
    }
}
struct Rule: View {
    var body: some View { Rectangle().fill(Color.primary.opacity(0.11)).frame(height: 0.5) }
}
struct Note: View {
    let text: String
    init(_ value: String) { text = value }
    var body: some View {
        Text(text).font(face(12)).foregroundStyle(.secondary).lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct Block<Content: View>: View {
    let title: String
    let content: Content
    var actionName: String?
    var action: (() -> Void)?
    var disabled: Bool
    init(
        _ title: String, _ actionName: String? = nil, disabled: Bool = false, action: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title; self.actionName = actionName; self.action = action; self.disabled = disabled;
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !title.isEmpty {
                HStack {
                    Text(title).font(face(13, 600))
                    Spacer()
                    if let action, let actionName {
                        Button(actionName, action: action).buttonStyle(.link).disabled(disabled)
                    }
                }.padding(.horizontal, 4)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 16).padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading).groupSurface()
        }
    }
}

struct Symbol: View {
    let name: String
    let navigation: Bool
    init(_ name: String, navigation: Bool = false) { self.name = name; self.navigation = navigation }
    var body: some View {
        Image(systemName: name).font(.system(size: 15, weight: .medium))
            .foregroundStyle(navigation ? Ink.accent : Ink.symbol)
            .frame(width: 21, height: 20).accessibilityHidden(true)
    }
}

struct Row<Content: View>: View {
    let title: String
    let icon: String?
    let content: Content
    init(_ title: String, icon: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title; self.icon = icon; self.content = content()
    }
    var body: some View {
        HStack(spacing: 10) {
            if let icon { Symbol(icon) }
            Text(title).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            content
        }.frame(minHeight: 40)
    }
}
