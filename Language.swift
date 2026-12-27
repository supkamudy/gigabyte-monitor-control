import Foundation
import Combine

/// App-only preference. Changing it never writes to AppleLanguages or the display.
enum PanelLanguage: String, CaseIterable {
    case english = "en"
    case chinese = "zh-Hans"

    var label: String { self == .english ? "English" : "简体中文" }
    var locale: Locale { Locale(identifier: rawValue) }

    static func resolve(_ override: String?, preferred: [String]) -> Self {
        if let override, let chosen = Self(rawValue: override) { return chosen }
        for tag in preferred {
            switch tag.prefix(2).lowercased() {
            case "zh": return .chinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }
}

final class InterfaceLanguage: ObservableObject {
    static let shared = InterfaceLanguage()
    private static let key = "interfaceLanguage"
    @Published private(set) var value: PanelLanguage

    private init() {
        value = .resolve(UserDefaults.standard.string(forKey: Self.key), preferred: Locale.preferredLanguages)
    }

    @MainActor func select(_ choice: PanelLanguage, persist: Bool = true) {
        if persist { UserDefaults.standard.set(choice.rawValue, forKey: Self.key) }
        if choice != value { value = choice }
    }
}

func L(_ zh: String, _ en: String) -> String {
    InterfaceLanguage.shared.value == .chinese ? zh : en
}
