import Carbon
import Foundation

@MainActor
struct InputSource {
    let id: SourceID
    let name: String
    private let source: TISInputSource

    private static func property(_ key: CFString, of source: TISInputSource) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }

    static var current: SourceID? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return property(kTISPropertyInputSourceID, of: source).map(SourceID.init)
    }

    static var enabled: [InputSource] {
        let properties =
            [
                kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as Any,
                kTISPropertyInputSourceIsSelectCapable as String: true,
                kTISPropertyInputSourceIsEnabled as String: true,
            ] as CFDictionary
        guard let list = TISCreateInputSourceList(properties, false)?.takeRetainedValue() else {
            return []
        }
        return (list as NSArray as? [TISInputSource] ?? []).compactMap { source in
            guard let id = property(kTISPropertyInputSourceID, of: source) else { return nil }
            let name = property(kTISPropertyLocalizedName, of: source) ?? id
            return InputSource(id: SourceID(rawValue: id), name: name, source: source)
        }
    }

    func select() -> Bool {
        TISSelectInputSource(source) == noErr
    }
}
