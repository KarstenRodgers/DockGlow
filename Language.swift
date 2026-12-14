import Foundation

enum AppLanguage: String, CaseIterable {
    case system, english = "en", simplified = "zh-Hans", traditional = "zh-Hant"

    static func resolve(_ selection: AppLanguage, preferred: [String]) -> AppLanguage {
        guard selection == .system else { return selection }
        for raw in preferred {
            let parts = raw.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" })
            if parts.first == "en" { return .english }
            guard parts.first == "zh" else { continue }
            if parts.contains("hans") { return .simplified }
            if parts.contains(where: { ["hant", "tw", "hk", "mo"].contains($0) }) { return .traditional }
            return .simplified
        }
        return .english
    }

    static var selected: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey:"language") ?? "") ?? .system
    }

    static var current: AppLanguage {
        resolve(selected, preferred: Locale.preferredLanguages)
    }

    private static let resources: [AppLanguage:Bundle] = {
        var result = [AppLanguage: Bundle]()
        for lang in allCases where lang != .system {
            if let path = Bundle.main.path(forResource:lang.rawValue, ofType:"lproj") {
                result[lang] = Bundle(path:path)
            }
        }
        return result
    }()

    func string(_ key: String) -> String {
        Self.resources[self]?.localizedString(forKey:key, value:key, table:nil) ?? key
    }
}

func L(_ key: String) -> String { AppLanguage.current.string(key) }
