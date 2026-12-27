import AppKit
import Observation

enum AppLanguage: String {
    case system, chinese, english

    var isChinese: Bool {
        switch self {
        case .system: return Locale.preferredLanguages.first?.hasPrefix("zh") == true
        case .chinese: return true
        case .english: return false
        }
    }
}

enum PanelAppearance: String {
    case system, light, dark

    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

@Observable
final class Preferences {
    static let shared = Preferences()
    private let defaults: UserDefaults

    var icon: MenuIcon { didSet { defaults.set(icon.rawValue, forKey: "icon") } }
    var language: AppLanguage { didSet { defaults.set(language.rawValue, forKey: "language") } }
    var appearance: PanelAppearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        icon = defaults.string(forKey: "icon").flatMap(MenuIcon.init(rawValue:)) ?? .squirrel
        language = defaults.string(forKey: "language").flatMap(AppLanguage.init(rawValue:)) ?? .system
        appearance = defaults.string(forKey: "appearance").flatMap(PanelAppearance.init(rawValue:)) ?? .system
    }
}
