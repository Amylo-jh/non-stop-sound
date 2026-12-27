import Foundation

/// 크롬에서 돌고 있는 확장이 설치된 폴더의 것과 같은 버전인지.
/// 끌어다 놓은 확장은 폴더가 바뀌어도 다시 읽기 전까지 예전 코드로 돈다.
enum ExtensionUpdate: Equatable {
    case current        // 그대로 두면 된다
    case ask            // 스스로 다시 읽으라고 한 번 지시한다
    case manual         // 사용자가 크롬에서 새로고침을 눌러야 한다

    static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/NonStopSound-extension")

    static let steps = "크롬 주소창에 chrome://extensions 를 입력하고 Non-Stop Sound의 새로고침(↻)을 한 번 눌러 주세요. 그 전에도 예전처럼 동작하지만, 직접 멈춘 음악과 끝난 플레이리스트를 구분하지 못합니다."

    /// running: 확장이 알려 준 버전. 1.5까지는 알려 주지 않는다. asked: 이미 다시 읽으라고 한 버전.
    static func check(running: String?, installed: String?, asked: String?) -> ExtensionUpdate {
        guard let running else { return .manual }
        guard let installed, running.compare(installed, options: .numeric) == .orderedAscending else { return .current }
        return asked == installed ? .manual : .ask
    }

    static func installedVersion() -> String? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("manifest.json")),
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return manifest["version"] as? String
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ got: ExtensionUpdate, _ expected: ExtensionUpdate, _ label: String) {
            print("\(got == expected ? "ok  " : "FAIL") 확장 버전: \(label)")
            if got != expected { ok = false }
        }
        check(Self.check(running: nil, installed: "1.6", asked: nil), .manual, "버전을 알리지 않는 예전 확장은 직접 새로고침해야 한다")
        check(Self.check(running: "1.6", installed: "1.6", asked: nil), .current, "같은 버전이면 그대로 둔다")
        check(Self.check(running: "1.9", installed: "1.10", asked: nil), .ask, "폴더의 버전이 더 높으면 다시 읽게 한다")
        check(Self.check(running: "1.9", installed: "1.10", asked: "1.10"), .manual, "같은 버전으로 두 번 지시하지 않는다")
        check(Self.check(running: "1.9", installed: "1.11", asked: "1.10"), .ask, "더 새로운 버전이 나오면 다시 지시한다")
        check(Self.check(running: "1.10", installed: "1.9", asked: nil), .current, "폴더의 버전이 더 낮으면 그대로 둔다")
        check(Self.check(running: "1.6", installed: nil, asked: nil), .current, "폴더가 없으면 그대로 둔다")
        return ok
    }
}
