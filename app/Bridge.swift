import Darwin
import Foundation

struct MusicState: Decodable {
    let others: Bool     // 음악 말고 소리 나는 크롬 탭이 있는지
    let open: Bool
    let hasSong: Bool
    let paused: Bool
    let blocked: Bool    // 크롬이 자동 재생을 막았는지
    let title: String
    var version: String? = nil      // 1.5까지의 확장은 보내지 않는다
    var stop: String? = nil         // 멈춰 있는 까닭 (Hold.Stop)
    var finished: Bool? = nil       // 끝난 곡이 끝까지 나왔는지
    var restarted: String? = nil    // 끝난 플레이리스트를 어느 곡부터 다시 틀었는지: first, last
    var call: Bool? = nil           // 통화 사이트가 열려 있는지. 1.8부터 보낸다
    var musicSounds: Bool? = nil    // 음악 탭에서 소리가 나는지. 1.8부터 보낸다

    var why: Hold.Stop { stop.flatMap(Hold.Stop.init) ?? .unknown }
}

/// 크롬 확장과의 연결. 크롬이 이 실행 파일을 한 번 더 띄우면(relay) 그 입출력을 앱의 소켓으로 이어 준다.
final class Bridge {
    static let extensionID = "jnbmdgmhnhmdfpjnbmggjlfkggeohjek"
    private static let hostName = "local.nonstopsound"
    private static let support = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support")
    static let folder = support.appendingPathComponent("NonStopSound")
    private static let socketPath = folder.appendingPathComponent("bridge.sock").path

    private var client: Int32 = -1            // 메인 스레드에서만 쓴다
    private var state: MusicState?
    private(set) var stateAt = Date.distantPast
    private var lastSent = ""
    private var hostInstalled = false
    private var sentAt = Date.distantPast

    /// 최근에 소식이 온 경우에만 값이 있다.
    var music: MusicState? { Date().timeIntervalSince(stateAt) < 5 ? state : nil }

    func start() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        installHost()
        unlink(Self.socketPath)
        let server = socket(AF_UNIX, SOCK_STREAM, 0)
        guard server >= 0, Self.withAddress({ bind(server, $0, $1) }) == 0,
              chmod(Self.socketPath, 0o600) == 0, listen(server, 4) == 0 else {
            NSLog("Non-Stop Sound: 소켓을 열지 못했습니다 (\(errno))")
            return
        }
        Thread.detachNewThread { [weak self] in
            while true {
                let fd = accept(server, nil, nil)
                if fd < 0 { if errno == EINTR { continue } else { return } }
                var on: Int32 = 1
                setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
                DispatchQueue.main.async { self?.attach(fd) }
            }
        }
    }

    /// start: 멈춰 있는 음악을 튼다. 새 확장은 이것이 있을 때에만 틀고, 예전 확장은 want만 본다.
    /// hurry: 1초를 기다리지 않고 바로 묻는다.
    func send(_ want: String, start: Bool = false, hurry: Bool = false) {
        let body = "{\"want\":\"\(want)\",\"start\":\(start)}"
        guard body != lastSent || hurry || Date().timeIntervalSince(sentAt) >= 1 else { return }
        write(body)
    }

    /// 확장에게 스스로 다시 읽으라고 한다.
    func reloadExtension() { write("{\"want\":\"none\",\"reload\":true}") }

    private func write(_ text: String) {
        guard client >= 0 else { return }
        lastSent = text
        sentAt = Date()
        let body = Data(text.utf8)
        var size = UInt32(body.count).littleEndian
        _ = Self.writeAll(client, Data(bytes: &size, count: 4) + body)
    }

    private func attach(_ fd: Int32) {
        // 이미 연결된 크롬 프로필이 있으면 그쪽을 유지한다.
        guard client < 0 else { close(fd); return }
        client = fd
        lastSent = ""
        send("none")
        Thread.detachNewThread { [weak self] in
            while let header = Self.read(fd, 4) {
                let size = header.enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
                guard size <= 1_000_000, let body = Self.read(fd, size) else { break }
                guard let state = try? JSONDecoder().decode(MusicState.self, from: body) else { continue }
                DispatchQueue.main.async { self?.state = state; self?.stateAt = Date() }
            }
            DispatchQueue.main.async {
                close(fd)
                self?.client = -1
                self?.state = nil
            }
        }
    }

    // MARK: 크롬이 띄우는 쪽

    static var isRelay: Bool { CommandLine.arguments.contains("chrome-extension://\(extensionID)/") }

    static func relay() -> Never {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0, withAddress({ connect(fd, $0, $1) }) == 0 else { exit(0) }   // 앱이 꺼져 있음
        signal(SIGPIPE, SIG_IGN)
        Thread.detachNewThread { pump(STDIN_FILENO, fd); exit(0) }
        pump(fd, STDOUT_FILENO)
        exit(0)
    }

    private static func pump(_ from: Int32, _ to: Int32) {
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = Darwin.read(from, &buffer, buffer.count)
            if count < 0 && errno == EINTR { continue }
            guard count > 0, writeAll(to, Data(buffer[0..<count])) else { return }
        }
    }

    /// 크롬을 앱보다 나중에 설치할 수 있으므로, 쓸 때까지 다시 해 본다.
    func installHost() { if !hostInstalled { hostInstalled = Self.installHostManifest() } }

    /// 크롬에게 확장이 어떤 프로그램과 통신할 수 있는지 알려 주는 파일.
    private static func installHostManifest() -> Bool {
        let chrome = support.appendingPathComponent("Google/Chrome")
        guard FileManager.default.fileExists(atPath: chrome.path), let path = Bundle.main.executablePath else { return false }
        let folder = chrome.appendingPathComponent("NativeMessagingHosts")
        let manifest: [String: Any] = [
            "name": hostName, "description": "Non-Stop Sound", "path": path, "type": "stdio",
            "allowed_origins": ["chrome-extension://\(extensionID)/"],
        ]
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .withoutEscapingSlashes])
                .write(to: folder.appendingPathComponent("\(hostName).json"), options: .atomic)
            return true
        } catch {
            NSLog("Non-Stop Sound: 크롬 연결 파일을 쓰지 못했습니다 (\(error))")
            return false
        }
    }

    // MARK: 소켓 도우미

    private static func withAddress<T>(_ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: socketPath.utf8.prefix($0.count - 1)) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    private static func read(_ fd: Int32, _ count: Int) -> Data? {
        var data = [UInt8](repeating: 0, count: count)
        var done = 0
        while done < count {
            let n = data.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress! + done, count - done) }
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else { return nil }
            done += n
        }
        return Data(data)
    }

    private static func writeAll(_ fd: Int32, _ data: Data) -> Bool {
        data.withUnsafeBytes { raw in
            var done = 0
            while done < raw.count {
                let n = Darwin.write(fd, raw.baseAddress! + done, raw.count - done)
                if n < 0 && errno == EINTR { continue }
                guard n > 0 else { return false }
                done += n
            }
            return true
        }
    }
}
