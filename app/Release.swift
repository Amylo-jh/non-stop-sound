import Foundation

/// GitHub에 공개된 최신 버전을 확인한 결과.
enum ReleaseCheck: Equatable {
    case idle, checking
    case latest                 // 지금 쓰는 것이 최신이다
    case newer(String)
    case none                   // 저장소에 공개된 버전이 없다
    case offline, limited, unreadable

    var text: String {
        switch self {
        case .idle: return ""
        case .checking: return "확인하는 중…"
        case .latest: return "최신 버전입니다"
        case .newer(let version): return "새 버전이 있습니다 (\(version))"
        case .none: return "아직 공개된 버전이 없습니다"
        case .offline: return "GitHub에 연결하지 못했습니다. 인터넷 연결을 확인해 주세요."
        case .limited: return "GitHub이 잠시 요청을 받지 않습니다. 나중에 다시 확인해 주세요."
        case .unreadable: return "GitHub의 답을 읽지 못했습니다. 나중에 다시 확인해 주세요."
        }
    }

    var version: String? { if case .newer(let version) = self { return version } else { return nil } }

    /// "1.10"이나 "v1.10"을 숫자로. 버전이 아니면 nil이다.
    static func numbers(_ text: String) -> [Int]? {
        let parts = text.drop { $0 == "v" || $0 == "V" }.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { $0.allSatisfy { $0.isASCII && $0.isNumber } ? Int($0) : nil }
        return numbers.count == parts.count ? numbers : nil
    }

    static func isNewer(_ a: [Int], than b: [Int]) -> Bool {
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        guard let a = numbers(a), let b = numbers(b) else { return false }
        return isNewer(a, than: b)
    }

    /// GitHub의 답을 읽는다. 버전 이름만 쓰고 답에 든 주소는 쓰지 않는다.
    static func read(status: Int, data: Data, current: String) -> ReleaseCheck {
        struct Answer: Decodable { let tag_name: String }
        switch status {
        case 200:
            guard let tag = try? JSONDecoder().decode(Answer.self, from: data).tag_name,
                  let found = numbers(tag), let mine = numbers(current) else { return .unreadable }
            return isNewer(found, than: mine) ? .newer(found.map(String.init).joined(separator: ".")) : .latest
        case 404: return .none
        case 403, 429: return .limited
        default: return .unreadable
        }
    }

    private static let api = "https://api.github.com"
    static let timeout: TimeInterval = 10

    /// 저장소 이름만 보낸다. 앱 버전, macOS 버전, 언어는 알리지 않는다.
    static func ask(_ repository: String, current: String, done: @escaping (ReleaseCheck) -> Void) {
        guard let url = URL(string: "\(api)/repos/\(repository)/releases/latest") else { return done(.unreadable) }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("NonStopSound", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let setup = URLSessionConfiguration.ephemeral        // 쿠키와 캐시를 남기지 않는다
        setup.timeoutIntervalForRequest = timeout
        setup.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: setup, delegate: SameHost(), delegateQueue: nil)
        session.dataTask(with: request) { data, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode
            let result = data.flatMap { data in status.map { read(status: $0, data: data, current: current) } } ?? .offline
            DispatchQueue.main.async { done(result) }
        }.resume()
        session.finishTasksAndInvalidate()
    }

    /// 저장소 이름이 바뀌면 GitHub이 다른 주소로 보낸다. 같은 서버 안에서만 따라간다.
    private final class SameHost: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            let from = task.originalRequest?.url, to = request.url
            completionHandler(from?.host == to?.host && from?.scheme == to?.scheme && from?.port == to?.port ? request : nil)
        }
    }
}

extension ReleaseCheck {
    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 최신 버전: \(label)")
            if !passed { ok = false }
        }
        func newer(_ a: String, _ b: String) -> Bool { isNewer(a, than: b) }
        check(newer("v1.11.0", "1.10") && !newer("1.10", "1.11.0") && newer("1.11.10", "1.11.9") && !newer("x", "1.0"), "두 자리 버전과 세 자리 버전을 함께 비교한다")
        check(newer("1.10", "1.9") && !newer("1.9", "1.10") && newer("2.0", "1.99"), "숫자로 비교해 1.10이 1.9보다 새롭다")
        check(!newer("1.9.0", "1.9") && !newer("1.9", "1.9.0") && newer("1.9.1", "1.9"), "빠진 자리는 0으로 본다")
        check(numbers("v1.10") == [1, 10] && ["", "v", "1.", "1..2", "1.x", "1.9-beta", "최신", "١.٢", "99999999999999999999"].allSatisfy { numbers($0) == nil }, "버전이 아닌 이름은 읽지 않는다")
        func answer(_ status: Int, _ text: String) -> ReleaseCheck { read(status: status, data: Data(text.utf8), current: "1.10") }
        check(answer(200, #"{"tag_name":"v1.11","html_url":"https://example.com/"}"#) == .newer("1.11"), "더 새로운 버전을 알린다")
        check(answer(200, #"{"tag_name":"1.10"}"#) == .latest && answer(200, #"{"tag_name":"v1.9"}"#) == .latest, "같거나 낮으면 최신으로 본다")
        check(answer(404, #"{"message":"Not Found"}"#) == .none, "공개된 버전이 없는 것을 안다")
        check(answer(403, "") == .limited && answer(429, "") == .limited, "요청이 막힌 것을 안다")
        check(["", "[]", "{}", #"{"tag_name":7}"#, #"{"tag_name":"next"}"#, "<html>"].allSatisfy { answer(200, $0) == .unreadable }
              && answer(500, "") == .unreadable, "비었거나 깨진 답을 최신으로 보지 않는다")
        return ok
    }
}
