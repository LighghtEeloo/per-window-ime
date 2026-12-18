import Foundation

@MainActor
enum Preferences {
    private static let defaults = UserDefaults.standard

    static var paused: Bool {
        get { defaults.bool(forKey: "paused") }
        set { defaults.set(newValue, forKey: "paused") }
    }
    static var hidden: Bool {
        get { defaults.bool(forKey: "hidden") }
        set { defaults.set(newValue, forKey: "hidden") }
    }
    static var preferred: SourceID? {
        get { defaults.string(forKey: "source").map(SourceID.init) }
        set { defaults.set(newValue?.rawValue, forKey: "source") }
    }
    static var excluded: Set<String> {
        get { Set(defaults.stringArray(forKey: "excluded") ?? []) }
        set { defaults.set(newValue.sorted(), forKey: "excluded") }
    }
}
