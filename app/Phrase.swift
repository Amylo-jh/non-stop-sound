import Foundation
import JavaScriptCore

/// 화면에 쓸 수 있는 언어. translations 폴더의 파일 하나가 언어 하나라서, 파일을 더하면 저절로 늘어난다.
struct Language: Hashable, Identifiable {
    let code: String            // 파일 이름. "ko", "zh-Hant"
    let name: String            // 그 언어를 쓰는 사람이 알아보는 이름
    var id: String { code }
    var locale: Locale { Locale(identifier: code) }

    static let folder = Bundle.main.resourceURL?.appendingPathComponent("translations")
    fileprivate static let files: [String: Translation] = {
        let urls = folder.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        let pairs = urls.filter { $0.pathExtension == "json" }.compactMap { url in
            (try? Data(contentsOf: url)).flatMap(Translation.init).map { (url.deletingPathExtension().lastPathComponent, $0) }
        }
        return Dictionary(uniqueKeysWithValues: pairs)
    }()
    static let all = files.map { Language(code: $0.key, name: $0.value.name) }.sorted { $0.code < $1.code }
    static let english = find("en") ?? Language(code: "en", name: "English")
    static func find(_ code: String) -> Language? { all.first { $0.code == code } }

    /// macOS에서 정한 순서대로 보고 처음 맞는 언어. 하나도 없으면 영어다. 글자가 다르면(번체와 간체) 다른 언어로 본다.
    static func pick(_ preferred: [String], from codes: [String]) -> String {
        for id in preferred {
            let want = Locale.Language(identifier: id)
            let same = codes.filter {
                let have = Locale.Language(identifier: $0)
                return have.languageCode == want.languageCode && have.script == want.script
            }
            if let best = same.first(where: { Locale.Language(identifier: $0).region == want.region }) ?? same.first { return best }
        }
        return "en"
    }

    /// macOS 전체에서 정한 언어. 이 앱에 따로 정한 값은 빼고 본다.
    static var system: Language {
        let preferred = CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String]
        return find(pick(preferred ?? Locale.preferredLanguages, from: all.map(\.code))) ?? english
    }

    /// 지금 쓰는 언어. 설정에서 바꾸면 다음에 그리는 글부터 바뀐다.
    static var current = Language.system
}

/// 언어 파일 하나. 화면별로 묶인 글을 "calls.title" 같은 이름으로 편다. 밑줄로 시작하는 것은 번역하는 사람에게 남긴 말이다.
struct Translation {
    enum Text: Equatable { case one(String), plural([String: String]) }
    var name = ""
    var texts: [String: Text] = [:]

    init?(_ data: Data) {
        guard let groups = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        name = groups["_language"] as? String ?? ""
        for (group, content) in groups {
            for (key, value) in content as? [String: Any] ?? [:] where !key.hasPrefix("_") {
                if let text = value as? String { texts["\(group).\(key)"] = .one(text) }
                if let forms = value as? [String: String] { texts["\(group).\(key)"] = .plural(forms) }
            }
        }
    }

    /// 수에 따라 글이 달라지면 count의 값을 보고 고른다.
    func text(_ key: String, _ values: [String: Any], plural: (Double) -> String) -> String? {
        switch texts[key] {
        case .one(let text)?: return Self.fill(text, values)
        case .plural(let forms)?:
            let n = (values["count"] as? NSNumber)?.doubleValue ?? 0
            return (forms[plural(n)] ?? forms["other"]).map { Self.fill($0, values) }
        case nil: return nil
        }
    }

    /// {이름}을 값으로 바꾼다. 값에 {이름} 같은 글이 들어 있어도 다시 바꾸지 않는다.
    static func fill(_ text: String, _ values: [String: Any]) -> String {
        guard !values.isEmpty else { return text }
        var result = "", rest = Substring(text)
        while let open = rest.firstIndex(of: "{") {
            result += rest[..<open]
            rest = rest[open...]
            if let close = rest.firstIndex(of: "}"), let value = values[String(rest[rest.index(after: open)..<close])] {
                result += "\(value)"
                rest = rest[rest.index(after: close)...]
            } else {
                result.append(rest.removeFirst())
            }
        }
        return result + rest
    }

    /// 언어마다 다른 수의 갈래(one, few, other 등). macOS에 든 자바스크립트 엔진이 모든 언어의 규칙을 안다.
    static func category(_ n: Double, _ code: String) -> String {
        if let known = categories["\(code) \(n)"] { return known }
        let found = JSContext()?.evaluateScript("(code, n) => new Intl.PluralRules(code).select(n)")?.call(withArguments: [code, n])?.toString() ?? "other"
        categories["\(code) \(n)"] = found
        return found
    }
    private static var categories: [String: String] = [:]

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 언어: \(label)")
            if !passed { ok = false }
        }
        let codes = ["en", "es", "ja", "ko", "pt-BR", "zh-Hant"]
        func pick(_ ids: String...) -> String { Language.pick(ids, from: codes) }
        check(pick("ko-KR", "en-KR") == "ko" && pick("fr-FR", "ja-JP") == "ja" && pick("es-419") == "es" && pick("pt-PT") == "pt-BR", "macOS에서 정한 순서대로 고른다")
        check(pick("fr-FR") == "en" && pick() == "en", "맞는 언어가 없으면 영어")
        check(pick("zh-Hant-TW") == "zh-Hant" && pick("zh-HK") == "zh-Hant" && pick("zh-Hans-CN", "en") == "en", "번체와 간체를 구분한다")
        check(fill("{b}, {a}", ["a": "{b}", "b": 3]) == "3, {b}" && fill("{x} {", ["a": 1]) == "{x} {", "값을 이름에 맞게 넣는다")
        let sample = Translation(Data(#"{"_language":"A","g":{"_about":"x","t":{"one":"{count} day","other":"{count} days"},"u":"hi"}}"#.utf8))!
        func days(_ n: Int) -> String? { sample.text("g.t", ["count": n]) { category($0, "en") } }
        check(days(1) == "1 day" && days(2) == "2 days" && sample.texts.count == 2 && category(3, "ru") == "few" && category(1, "ja") == "other", "수에 맞는 글을 고른다")
        check(["ko", "en"].allSatisfy { Language.find($0) != nil } && Language.all.allSatisfy { !$0.name.isEmpty }, "언어 파일을 찾는다 (\(Language.all.map(\.code).joined(separator: ", ")))")
        return ok
    }
}

/// 지금 언어의 글. 번역에 없으면 영어로 보인다. 글은 모두 translations 폴더에 있고, 이름이 맞는지는 tools/translations.py가 확인한다.
func L(_ key: String, _ values: [String: Any] = [:]) -> String {
    for code in [Language.current.code, "en", "ko"] {
        if let text = Language.files[code]?.text(key, values, plural: { Translation.category($0, code) }) { return text }
    }
    assertionFailure("없는 글: \(key)")
    return ""
}
