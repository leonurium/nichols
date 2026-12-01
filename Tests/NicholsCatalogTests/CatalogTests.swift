import XCTest
@testable import NicholsKernel

/// Guards the gap that existed in v0.0.1: the docs promised `en` + `id`, but no
/// String Catalog existed at all. These tests fail if a key is missing from
/// either language, or if a format specifier does not match between them.
final class CatalogTests: XCTestCase {
    private typealias Translations = [String: [String: String]]   // key -> lang -> value

    /// Every `LocKey` constant must exist in the catalog for both languages.
    func testEveryLocKeyExistsInBothLanguages() throws {
        let catalog = try Self.loadTranslations()
        let keys = try Self.locKeyValues()
        XCTAssertFalse(keys.isEmpty, "No LocKey constants found")

        for key in keys {
            guard let langs = catalog[key] else {
                XCTFail("Missing catalog entry for \(key)")
                continue
            }
            for lang in ["en", "id"] {
                guard let value = langs[lang] else {
                    XCTFail("Missing \(lang) translation for \(key)")
                    continue
                }
                XCTAssertFalse(value.isEmpty, "Empty \(lang) translation for \(key)")
            }
        }
    }

    /// Format specifiers must match across languages or `String(format:)` breaks.
    func testFormatSpecifiersMatchAcrossLanguages() throws {
        let catalog = try Self.loadTranslations()
        for (key, langs) in catalog {
            guard let en = langs["en"], let id = langs["id"] else { continue }
            XCTAssertEqual(
                Self.specifiers(in: en),
                Self.specifiers(in: id),
                "Format specifiers differ for \(key): en=\(Self.specifiers(in: en)) id=\(Self.specifiers(in: id))"
            )
        }
    }

    /// No key should be present in only one language.
    func testNoOrphanedTranslations() throws {
        let catalog = try Self.loadTranslations()
        for (key, langs) in catalog {
            XCTAssertEqual(Set(langs.keys), ["en", "id"], "\(key) has languages \(langs.keys.sorted())")
        }
    }

    // MARK: - Helpers

    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // NicholsCatalogTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // repo root
    }

    private static func loadTranslations() throws -> Translations {
        let url = repoRoot.appendingPathComponent("Packaging/Localizable.xcstrings")
        let data = try Data(contentsOf: url)
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let strings = root?["strings"] as? [String: Any] ?? [:]

        var out: Translations = [:]
        for (key, rawEntry) in strings {
            guard let entry = rawEntry as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any]
            else { continue }

            var langs: [String: String] = [:]
            for (lang, rawLocalization) in localizations {
                guard let localization = rawLocalization as? [String: Any],
                      let unit = localization["stringUnit"] as? [String: Any],
                      let value = unit["value"] as? String
                else { continue }
                langs[lang] = value
            }
            out[key] = langs
        }
        return out
    }

    /// Parses `public static let x = "y"` declarations out of Localization.swift.
    private static func locKeyValues() throws -> [String] {
        let url = repoRoot.appendingPathComponent("Sources/NicholsKernel/Localization.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        let regex = try NSRegularExpression(pattern: #"public static let \w+ = "([^"]+)""#)
        let range = NSRange(source.startIndex..., in: source)
        return regex.matches(in: source, range: range).compactMap { match in
            Range(match.range(at: 1), in: source).map { String(source[$0]) }
        }
    }

    /// Extracts printf-style specifiers such as `%@`, `%lld`, `%1$@`, `%2$lld`.
    private static func specifiers(in string: String) -> [String] {
        let regex = try! NSRegularExpression(
            pattern: #"%(\d+\$)?[-+ 0#]*[\d.]*(hh|h|ll|l|q|L|z|t|j)?[@dDiuUxXoOfFeEgGcsSpaA]"#
        )
        let range = NSRange(string.startIndex..., in: string)
        return regex.matches(in: string, range: range)
            .compactMap { Range($0.range, in: string).map { String(string[$0]) } }
            .sorted()
    }
}
