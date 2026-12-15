import Foundation

enum ToggleAction: String {
    case hide, minimize
}

enum Preferences {
    private static let defaults = UserDefaults.standard

    static var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }

    static var action: ToggleAction {
        get { defaults.string(forKey: "action").flatMap(ToggleAction.init) ?? .hide }
        set { defaults.set(newValue.rawValue, forKey: "action") }
    }

    /// Bundle ids de las apps en las que no intervenimos.
    static var excluded: Set<String> {
        get { Set(defaults.stringArray(forKey: "excluded") ?? []) }
        set { defaults.set(newValue.sorted(), forKey: "excluded") }
    }
}
