import CryptoKit
import Darwin
import Foundation
import Security

struct UpdateError: Error, Equatable {
    let text: String
    init(_ text: String) { self.text = text }
}

/// 확인을 마치고 풀어 둔 새 앱.
struct PreparedUpdate {
    let version: String
    let app: URL
    let folder: URL         // 바꾸고 나면 쓰던 앱이 여기로 온다
}

/// 앱을 바꾸는 동안 새 앱과 바꾸는 쪽이 주고받는 파일.
enum UpdateFiles {
    static var started: URL { Bridge.folder.appendingPathComponent("update-started") }
    static var failed: URL { Bridge.folder.appendingPathComponent("update-failed") }

    static func takeFailure() -> String? {
        defer { try? FileManager.default.removeItem(at: failed) }
        return (try? String(contentsOf: failed, encoding: .utf8)).flatMap { ReleaseCheck.numbers($0) == nil ? nil : $0 }
    }
}

/// 새 버전을 내려받아 확인하고 바꾼다. 스스로 설치하는 코드라서 GitHub을 믿는 것만으로는 모자라다.
/// 이 앱에 든 공개 키로 확인되는 파일만 풀고, 짝이 되는 비밀 키는 배포하는 사람만 갖는다.
enum Installer {
    static let appName = "Non-Stop Sound.app"
    static let publicKey = "Afn86kfZ0gARw/iSJS+QziZJUi4EKZZjI0D+zsWyKWo="
    static let limit = 60_000_000
    private static let site = "https://github.com"

    static func file(_ version: String) -> String { "NonStopSound-\(version).zip" }
    static func address(_ project: String, _ version: String, _ file: String) -> URL? {
        URL(string: "\(site)/\(project)/releases/download/v\(version)/\(file)")
    }

    /// 관리자 암호 없이 앱을 바꿀 수 있는지.
    static var canReplace: Bool {
        let app = Bundle.main.bundleURL
        return Place.isReady && access(app.path, W_OK) == 0 && access(app.deletingLastPathComponent().path, W_OK) == 0
    }

    static func isSigned(_ archive: Data, _ signature: Data, key: String = publicKey) -> Bool {
        guard let raw = Data(base64Encoded: key), let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              let text = String(data: signature, encoding: .utf8),
              let signature = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        return key.isValidSignature(signature, for: archive)
    }

    /// 압축 안의 모든 것이 앱 폴더 안에 풀리는지. entries는 zipinfo의 줄이고 첫 글자가 종류다. 링크는 받지 않는다.
    static func isSafe(names: [String], entries: [String]) -> Bool {
        !names.isEmpty && names.allSatisfy { name in
            name.hasPrefix(appName + "/") && !name.contains("\\") && !name.split(separator: "/", omittingEmptySubsequences: false).contains("..")
        } && !entries.contains { $0.hasPrefix("l") }
    }

    /// 내려받아 확인한다. 막히는 곳이 있으면 아무것도 바꾸지 않고 임시 폴더를 지운다.
    static func prepare(project: String, version: String, done: @escaping (Result<PreparedUpdate, UpdateError>) -> Void) {
        let app = Bundle.main.bundleURL
        DispatchQueue.global(qos: .utility).async {
            let result = Result { () throws -> PreparedUpdate in
                guard let archiveURL = address(project, version, file(version)), let signatureURL = address(project, version, file(version) + ".sig") else {
                    throw UpdateError(L("update.error_address"))
                }
                let signature = try Download.get(signatureURL, limit: 1000, timeout: 30)
                let archive = try Download.get(archiveURL, limit: limit, timeout: 300)
                guard isSigned(archive, signature) else { throw UpdateError(L("update.error_signature")) }
                // 한 번에 바꿀 수 있게 앱과 같은 디스크에 만든다. 이 폴더는 사용자 본인만 열 수 있다.
                guard let folder = try? FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true) else {
                    throw UpdateError(L("update.error_folder"))
                }
                do { return PreparedUpdate(version: version, app: try unpack(archive, into: folder, version: version), folder: folder) }
                catch { try? FileManager.default.removeItem(at: folder); throw error }
            }
            DispatchQueue.main.async { done(result.mapError { $0 as? UpdateError ?? UpdateError($0.localizedDescription) }) }
        }
    }

    static func unpack(_ archive: Data, into folder: URL, version: String) throws -> URL {
        let zip = folder.appendingPathComponent("update.zip"), out = folder.appendingPathComponent("new")
        try archive.write(to: zip)
        let broken = UpdateError(L("update.error_content"))
        guard let names = run("/usr/bin/zipinfo", ["-1", zip.path]), let entries = run("/usr/bin/zipinfo", ["-s", zip.path]),
              isSafe(names: lines(names), entries: lines(entries)) else { throw broken }
        guard run("/usr/bin/ditto", ["-x", "-k", zip.path, out.path]) != nil else { throw broken }
        try? FileManager.default.removeItem(at: zip)
        let app = out.appendingPathComponent(appName)
        try check(app, version: version)
        return app
    }

    /// 풀어 놓은 것이 이 앱의 더 새로운 버전이 맞는지.
    static func check(_ app: URL, version: String) throws {
        guard let data = try? Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier else { throw UpdateError(L("update.error_other_app")) }
        let inside = info["CFBundleShortVersionString"] as? String ?? ""
        guard inside == version, ReleaseCheck.isNewer(inside, than: AppDelegate.version) else { throw UpdateError(L("update.error_not_newer")) }
        let needs = (info["LSMinimumSystemVersion"] as? String).flatMap(ReleaseCheck.numbers) ?? [0]
        let system = ProcessInfo.processInfo.operatingSystemVersion
        guard !ReleaseCheck.isNewer(needs, than: [system.majorVersion, system.minorVersion, system.patchVersion]) else {
            throw UpdateError(L("update.error_macos", ["version": needs.map(String.init).joined(separator: ".")]))
        }
        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess else { throw UpdateError(L("update.error_damaged")) }
    }

    private static func lines(_ data: Data) -> [String] { String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init) }

    private static func run(_ tool: String, _ arguments: [String]) -> Data? {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    // MARK: 바꾸기

    /// 바꾸는 일은 쓰던 앱의 실행 파일을 한 번 더 띄워 맡긴다. 이 앱이 끝난 뒤에 바꾼다.
    static func hand(_ update: PreparedUpdate) -> Bool {
        try? FileManager.default.removeItem(at: UpdateFiles.started)
        let process = Process()
        process.executableURL = Bundle.main.executableURL
        process.arguments = ["--finish-update", String(getpid()), Bundle.main.bundlePath, update.app.path, update.folder.path, update.version,
                             UpdateFiles.started.path, UpdateFiles.failed.path]
        return (try? process.run()) != nil
    }

    static let startLimit: TimeInterval = 30

    /// 쓰던 앱이 끝나면 새 앱과 자리를 맞바꾸고 켠다. 새 앱이 켜졌다고 알리지 않으면 되돌린다.
    static func finish(_ arguments: [String]) -> Int32 {
        guard arguments.count == 7, let pid = pid_t(arguments[0]) else { return 2 }
        let app = arguments[1], new = arguments[2], folder = arguments[3], version = arguments[4], started = arguments[5], failed = arguments[6]
        func swap() -> Bool { renamex_np(new, app, UInt32(RENAME_SWAP)) == 0 }
        func open() { _ = run("/usr/bin/open", [app]) }
        func wait(_ seconds: TimeInterval, _ check: () -> Bool) -> Bool {
            for end in [Date().addingTimeInterval(seconds)] { while Date() < end { if check() { return true }; usleep(100_000) } }
            return check()
        }
        _ = setsid()        // 쓰던 앱과 함께 끝나지 않게 한다
        defer { try? FileManager.default.removeItem(atPath: folder) }
        guard wait(20, { kill(pid, 0) != 0 }) else { return 1 }
        guard swap() else {
            try? version.write(toFile: failed, atomically: true, encoding: .utf8)
            open()
            return 1
        }
        open()
        if wait(startLimit, { (try? String(contentsOfFile: started, encoding: .utf8)) == version }) { return 0 }
        end(app)
        _ = swap()
        try? version.write(toFile: failed, atomically: true, encoding: .utf8)
        open()
        return 1
    }

    /// 이 위치의 앱으로 도는 것을 모두 끝낸다. 되돌리기 전에만 쓴다.
    private static func end(_ app: String) {
        let real = URL(fileURLWithPath: app).resolvingSymlinksInPath().path.replacingOccurrences(of: "/private/", with: "/", options: .anchored)
        func running() -> [pid_t] {
            var pids = [pid_t](repeating: 0, count: 8192)
            let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
            return pids.prefix(max(0, count)).filter { pid in
                var path = [CChar](repeating: 0, count: 4096)
                guard pid > 0, pid != getpid(), proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return false }
                return String(cString: path).replacingOccurrences(of: "/private/", with: "/", options: .anchored).hasPrefix(real + "/")
            }
        }
        for signal in [SIGTERM, SIGKILL] {
            running().forEach { kill($0, signal) }
            for _ in 0..<20 where !running().isEmpty { usleep(100_000) }
        }
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 업데이트 설치: \(label)")
            if !passed { ok = false }
        }
        let mine = Curve25519.Signing.PrivateKey(), other = Curve25519.Signing.PrivateKey(), data = Data("새 앱".utf8)
        let key = mine.publicKey.rawRepresentation.base64EncodedString()
        func sign(_ key: Curve25519.Signing.PrivateKey) -> Data { Data(((try? key.signature(for: data)) ?? Data()).base64EncodedString().utf8) }
        check(isSigned(data, sign(mine) + Data("\n".utf8), key: key), "맞는 서명을 받는다")
        check(!isSigned(data, sign(other), key: key) && !isSigned(data + Data([0]), sign(mine), key: key), "다른 키의 서명이나 바뀐 파일은 받지 않는다")
        check(!isSigned(data, Data(), key: key) && !isSigned(data, Data("<html>".utf8), key: key) && !isSigned(data, sign(mine), key: ""), "서명이 없거나 깨지면 받지 않는다")
        let good = [appName + "/", appName + "/Contents/Info.plist"], plain = ["-rw-r--r-- a", "drwxr-xr-x b"]
        check(isSafe(names: good, entries: plain), "앱 폴더 안의 것만 있으면 푼다")
        check([[], ["/etc/hosts"], ["../x"], [appName + "/../../x"], ["다른 것"], [appName + "2/x"], [appName + "/a\\..\\b"]].allSatisfy { !isSafe(names: $0.isEmpty ? [] : good + $0, entries: plain) }
              && !isSafe(names: good, entries: plain + ["lrwxr-xr-x c"]), "밖으로 나가는 경로나 링크가 있으면 풀지 않는다")
        check(address("a/b", "1.11.0", file("1.11.0"))?.path == "/a/b/releases/download/v1.11.0/NonStopSound-1.11.0.zip", "정한 저장소에서만 받는다")
        check(Data(base64Encoded: publicKey)?.count == 32, "공개 키의 꼴이 맞다")
        return ok
    }
}

/// 크기와 시간을 정해 두고 메모리로 받는다. 디스크에는 확인을 마친 뒤에 쓴다.
private final class Download: NSObject, URLSessionDataDelegate {
    private let limit: Int
    private var data = Data()
    private var problem: UpdateError?
    private let done = DispatchSemaphore(value: 0)
    private init(_ limit: Int) { self.limit = limit }

    static func get(_ url: URL, limit: Int, timeout: TimeInterval) throws -> Data {
        let setup = URLSessionConfiguration.ephemeral
        setup.timeoutIntervalForRequest = 20
        setup.timeoutIntervalForResource = timeout
        let download = Download(limit)
        let session = URLSession(configuration: setup, delegate: download, delegateQueue: nil)
        var request = URLRequest(url: url)
        request.setValue("NonStopSound", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        session.dataTask(with: request).resume()
        session.finishTasksAndInvalidate()
        download.done.wait()
        if let problem = download.problem { throw problem }
        return download.data
    }

    static func allows(_ url: URL?, from: URL?) -> Bool {
        guard let url, let from, url.scheme == from.scheme, url.port == from.port, let host = url.host else { return false }
        return host == from.host || host.hasSuffix(".githubusercontent.com")
    }

    /// GitHub은 파일을 다른 주소로 보낸다. GitHub의 파일 서버로만 따라간다.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(Self.allows(request.url, from: task.originalRequest?.url) ? request : nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 { problem = UpdateError(status == 404 ? L("update.error_no_file") : L("update.error_status", ["code": status])) }
        else if response.expectedContentLength > Int64(limit) { problem = UpdateError(L("update.error_too_big")) }
        completionHandler(problem == nil ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive part: Data) {
        data.append(part)
        if data.count > limit { problem = UpdateError(L("update.error_too_big")); dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if problem == nil, error != nil { problem = UpdateError(L("update.error_lost")) }
        done.signal()
    }
}
