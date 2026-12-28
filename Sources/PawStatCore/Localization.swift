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
        var resolvedLanguage: ResolvedAppLanguage
        var externalCatalogs: [String: [String: String]] = [:]
        var cacheVersion: UInt64 = 1

        init() {
            if let raw = UserDefaults.standard.string(forKey: PawL10n.storageKey),
               let saved = AppLanguage(rawValue: raw) {
                self.language = saved
                self.resolvedLanguage = saved.resolved
            } else {
                self.language = .system
                self.resolvedLanguage = AppLanguage.system.resolved
            }
        }
    }

    private static let state = State()

    /// Monotonically increasing version counter bumped whenever the active language or
    /// external translation catalogs change. Used by `LanguageVersionedCache`.
    public static var cacheVersion: UInt64 {
        state.lock.lock()
        let v = state.cacheVersion
        state.lock.unlock()
        return v
    }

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
        state.lock.lock()
        let r = state.resolvedLanguage
        state.lock.unlock()
        return r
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
        state.resolvedLanguage = newValue.resolved
        if changed {
            state.cacheVersion &+= 1
        }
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
        state.cacheVersion &+= 1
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
        if !state.externalCatalogs.isEmpty {
            state.externalCatalogs.removeAll()
            state.cacheVersion &+= 1
        }
        state.lock.unlock()
    }

    /// Translates a string using the active language (and any registered external locale catalog).
    @inline(__always)
    public static func t(_ zh: String, _ en: String) -> String {
        state.lock.lock()
        let active = state.resolvedLanguage
        let catalog = state.externalCatalogs.isEmpty ? nil : state.externalCatalogs[active.rawValue]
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

/// Thread-safe cache automatically invalidated whenever `PawL10n.cacheVersion` changes
/// (on in-app language switch or external locale catalog registration).
public final class LanguageVersionedCache<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var cachedVersion: UInt64 = 0
    private var cachedValue: Value?

    public init() {}

    public func value(_ build: () -> Value) -> Value {
        let version = PawL10n.cacheVersion
        lock.lock()
        if let existing = cachedValue, cachedVersion == version {
            lock.unlock()
            return existing
        }
        lock.unlock()

        let built = build()
        lock.lock()
        if PawL10n.cacheVersion == version {
            cachedVersion = version
            cachedValue = built
        }
        lock.unlock()
        return built
    }
}

/// Concise bilingual localization helper available across all PawStat targets.
@inline(__always)
public func L(_ zh: String, _ en: String) -> String {
    PawL10n.t(zh, en)
}
