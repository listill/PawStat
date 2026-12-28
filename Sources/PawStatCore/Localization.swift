import Foundation

/// User-selectable application language mode.
public enum AppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"

    public var id: String { rawValue }

    /// Human-readable option name shown in Settings.
    public var displayName: String {
        switch self {
        case .system: return L("跟随系统", "Follow System")
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }

    /// Concrete resolved language used at runtime.
    public var resolved: ResolvedAppLanguage {
        switch self {
        case .zhHans:
            return .zhHans
        case .en:
            return .en
        case .system:
            return Self.detectSystemLanguage()
        }
    }

    public static func detectSystemLanguage(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedAppLanguage {
        guard let first = preferredLanguages.first?.lowercased() else {
            return .en
        }
        if first.hasPrefix("zh") {
            return .zhHans
        }
        return .en
    }
}

/// Concrete runtime language resolved from `AppLanguage`.
/// Extensible for additional locales (e.g. `ja`, `ko`, `zh-Hant`) via external JSON catalogs.
public enum ResolvedAppLanguage: String, CaseIterable, Codable, Sendable {
    case zhHans = "zh-Hans"
    case en = "en"

    public var localeIdentifier: String {
        switch self {
        case .zhHans: return "zh_CN"
        case .en: return "en_US"
        }
    }
}

public extension Notification.Name {
    static let pawStatLanguageDidChange = Notification.Name("app.pawstat.languageDidChange")
}

/// Lightweight, thread-safe, runtime-switchable multi-language engine for PawStat.
///
/// Design goals:
/// - Works identically in packaged `.app` bundles, `.saver` bundles, and raw SwiftPM CLI/binaries.
/// - Supports instant in-app switching between `Follow System`, `简体中文`, and `English` without restart.
/// - Extensible via optional external JSON catalogs (`Application Support/PawStat/Locales/<lang>.json`)
///   so additional community languages can override strings without recompiling.
public enum PawL10n {
    public static let storageKey = "app.pawstat.language"

    private final class State: @unchecked Sendable {
        let lock = NSLock()
        var language: AppLanguage
        var externalCatalogs: [String: [String: String]] = [:]

        init() {
            if let raw = UserDefaults.standard.string(forKey: PawL10n.storageKey),
               let saved = AppLanguage(rawValue: raw) {
                self.language = saved
            } else {
                self.language = .system
            }
        }
    }

    private static let state = State()

    /// Current user language preference (`system`, `zh-Hans`, or `en`).
    public static var language: AppLanguage {
        get {
            state.lock.lock()
            defer { state.lock.unlock() }
            return state.language
        }
        set {
            setLanguage(newValue, persist: true)
        }
    }

    /// Resolved active language (`zh-Hans` or `en`).
    public static var resolved: ResolvedAppLanguage {
        language.resolved
    }

    /// Convenience check for English UI formatting / layout adjustments.
    public static var isEnglish: Bool {
        resolved == .en
    }

    /// Active `Locale` matching the resolved app language (for `DateFormatter` / number formatting).
    public static var currentLocale: Locale {
        Locale(identifier: resolved.localeIdentifier)
    }

    /// Updates the active language immediately and broadcasts `.pawStatLanguageDidChange`.
    public static func setLanguage(_ newValue: AppLanguage, persist: Bool = true) {
        let changed: Bool
        state.lock.lock()
        changed = state.language != newValue
        state.language = newValue
        state.lock.unlock()

        if persist {
            UserDefaults.standard.set(newValue.rawValue, forKey: storageKey)
        }
        if changed {
            NotificationCenter.default.post(name: .pawStatLanguageDidChange, object: newValue)
        }
    }

    /// Registers an optional translation dictionary for a given language code (e.g. `"ja"`, `"ko"`).
    /// Keys may match either the English or Simplified Chinese base string.
    public static func registerCatalog(languageCode: String, entries: [String: String]) {
        state.lock.lock()
        var merged = state.externalCatalogs[languageCode] ?? [:]
        for (k, v) in entries {
            merged[k] = v
        }
        state.externalCatalogs[languageCode] = merged
        state.lock.unlock()
    }

    /// Loads an external JSON `[String: String]` catalog file for a language code.
    @discardableResult
    public static func loadExternalCatalog(languageCode: String, from url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url),
              let dict = try? JSONDecoder().decode([String: String].self, from: data) else {
            return false
        }
        registerCatalog(languageCode: languageCode, entries: dict)
        return true
    }

    /// Clears all externally registered catalogs (primarily for unit tests).
    public static func clearExternalCatalogs() {
        state.lock.lock()
        state.externalCatalogs.removeAll()
        state.lock.unlock()
    }

    /// Translates a string using the active language (and any registered external locale catalog).
    @inline(__always)
    public static func t(_ zh: String, _ en: String) -> String {
        state.lock.lock()
        let active = state.language.resolved
        let catalog = state.externalCatalogs[active.rawValue]
        state.lock.unlock()

        if let catalog {
            if let mapped = catalog[en] ?? catalog[zh] {
                return mapped
            }
        }
        return active == .en ? en : zh
    }

    /// Temporarily overrides language for the duration of `body` (useful in tests & exports).
    public static func withLanguage<T>(_ temporary: AppLanguage, _ body: () throws -> T) rethrows -> T {
        let previous = language
        setLanguage(temporary, persist: false)
        defer { setLanguage(previous, persist: false) }
        return try body()
    }
}

/// Concise bilingual localization helper available across all PawStat targets.
@inline(__always)
public func L(_ zh: String, _ en: String) -> String {
    PawL10n.t(zh, en)
}
