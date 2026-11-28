import Foundation

/// Uygulama ve uzantı dili. Ayar dosyasında saklanır, böylece Finder menüsü de aynı dili kullanır.
enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system, tr, en

    var id: String { rawValue }

    /// `system` için macOS'un tercih edilen dilini Türkçe/İngilizceye indirger.
    var resolved: AppLanguage {
        guard self == .system else { return self }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("tr") == true ? .tr : .en
    }

    var displayName: String {
        switch self {
        case .system: return Loc.s("Sistem Dili", "System Language")
        case .tr: return "Türkçe"
        case .en: return "English"
        }
    }
}

/// Basit iki dilli metin seçici: `Loc.s("Türkçe", "English")`.
/// Dil az ve metinler kod içinde olduğundan .strings dosyalarına gerek kalmadan iki hedefte de çalışır.
enum Loc {
    static var language: AppLanguage = .system {
        didSet { resolved = language.resolved }
    }
    private(set) static var resolved: AppLanguage = AppLanguage.system.resolved

    static func s(_ tr: String, _ en: String) -> String {
        resolved == .tr ? tr : en
    }
}
