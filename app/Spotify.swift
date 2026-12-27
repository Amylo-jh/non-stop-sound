import AppKit

/// Spotify의 AppleScript가 알려 준 값.
struct SpotifyReply: Codable, Equatable {
    var state = "stopped"           // playing, paused, stopped
    var position = 0.0              // 초
    var duration = 0.0              // 초
    var id = ""
    var title = ""
    var error = 0                   // AppleScript 오류 번호. 0이면 정상이다
}

/// 답을 차례로 보고 왜 멈춰 있는지 알아낸다. 크롬 확장이 알려 주는 것과 같은 꼴로 만든다.
struct SpotifyTracker {
    static let nearEnd = 2.5        // 1초마다 물으므로 끝나기 직전에 본 자리와 이만큼 차이 날 수 있다
    private var playing: (id: String, position: Double, duration: Double, at: Date)?
    private var stop: Hold.Stop = .unknown
    private var us = false

    /// 우리가 멈추라고 했다.
    mutating func paused() { us = true }

    mutating func read(_ reply: SpotifyReply, at now: Date) -> MusicState {
        let hasSong = !reply.id.isEmpty, ad = reply.id.hasPrefix("spotify:ad")
        if reply.state == "playing" {
            playing = (reply.id, reply.position, reply.duration, now)
            stop = .unknown
            us = false
        } else if us {
            stop = .us
            playing = nil
        } else if let last = playing {
            // 마지막 곡이 끝나면 처음으로 돌아가 멈추거나 정지한다. 곡 가운데에서 멈춘 것은 직접 멈춘 것이다.
            let reached = last.position + now.timeIntervalSince(last.at)
            let atEnd = last.duration > 0 && reached >= last.duration - Self.nearEnd
            stop = atEnd && (reply.state == "stopped" || reply.position < 1 || reply.position >= last.duration - 1) ? .ended
                : reply.state == "stopped" ? .changing : .paused
            playing = nil
        }
        return MusicState(others: false, open: true, hasSong: hasSong, paused: reply.state != "playing", blocked: false,
                          title: ad ? L("spotify.ad") : reply.title, version: "", stop: stop.rawValue, finished: stop == .ended)
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") Spotify: \(label)")
            if !passed { ok = false }
        }
        func t(_ s: Double) -> Date { Date(timeIntervalSince1970: s) }
        func play(_ p: Double, _ id: String = "spotify:track:1") -> SpotifyReply { SpotifyReply(state: "playing", position: p, duration: 200, id: id, title: "곡") }
        func rest(_ p: Double, _ state: String = "paused") -> SpotifyReply { SpotifyReply(state: state, position: p, duration: 200, id: "spotify:track:1", title: "곡") }
        var s = SpotifyTracker()
        check(s.read(rest(10), at: t(0)).why == .unknown, "켜기 전부터 멈춰 있던 까닭은 추측하지 않는다")
        _ = s.read(play(50), at: t(1))
        check(s.read(rest(51), at: t(2)).why == .paused && s.read(rest(51), at: t(9)).why == .paused, "곡 가운데에서 멈추면 직접 멈춘 것이다")
        _ = s.read(play(50), at: t(10)); s.paused()
        check(s.read(rest(51), at: t(11)).why == .us, "우리가 멈춘 것을 구분한다")
        _ = s.read(play(199), at: t(20))
        let end = s.read(rest(0), at: t(21))
        check(end.why == .ended && end.finished == true && s.read(rest(0), at: t(30)).why == .ended, "마지막 곡이 끝나면 플레이리스트 끝이다")
        _ = s.read(play(198.6), at: t(40))
        check(s.read(rest(0, "stopped"), at: t(41)).why == .ended, "끝나고 정지해도 알아본다")
        _ = s.read(play(30), at: t(50))
        check(s.read(rest(0, "stopped"), at: t(51)).why == .changing, "곡 가운데에서 정지하면 다음을 기다린다")
        check(!s.read(SpotifyReply(), at: t(60)).hasSong, "고른 곡이 없는 것을 안다")
        check(s.read(play(3, "spotify:ad:9"), at: t(70)).title != "곡", "광고 제목은 보이지 않는다")
        return ok
    }
}

/// Spotify 앱을 Apple 이벤트로 다룬다. 답을 기다리느라 앱이 멈추지 않게, 같은 실행 파일을 따로 띄워(--spotify) 물어본다.
/// Spotify를 고른 사람에게만 macOS가 자동화 권한을 묻는다.
final class SpotifyPlayer: Player {
    enum Status: Equatable {
        case missing, closed, asking, denied, failed(Int), ready

        var text: String {
            switch self {
            case .missing: return L("spotify.missing")
            case .closed: return L("spotify.closed")
            case .asking: return L("spotify.asking")
            case .denied: return L("spotify.denied")
            case .failed(let code): return L("spotify.failed", ["code": code])
            case .ready: return L("common.connected")
            }
        }

        var advice: String {
            switch self {
            case .missing: return L("spotify.missing_advice")
            case .closed: return L("spotify.closed_advice")
            case .asking: return L("spotify.asking_advice")
            case .denied: return L("spotify.denied_advice")
            case .failed: return L("spotify.failed_advice")
            case .ready: return ""
            }
        }
    }
    static let appID = "com.spotify.client"

    private(set) var stateAt = Date.distantPast
    private var state: MusicState?
    private var tracker = SpotifyTracker()
    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var error: Int?
    private var askedAt: Date?              // 답을 기다리는 중이면 물은 때
    private var polledAt = Date.distantPast
    private var next = ""                   // 다음에 보낼 지시: play, pause

    static var isInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: appID) != nil }
    static var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: appID).isEmpty }

    var status: Status {
        if !Self.isInstalled { return .missing }
        if !Self.isRunning { return .closed }
        switch error {
        case .some(-1743): return .denied
        case let error? where error != 0: return .failed(error)
        case nil: return .asking
        // 권한 창이 떠 있는 동안에는 답이 오지 않는다.
        default: return askedAt.map { Date().timeIntervalSince($0) > 8 } == true ? .asking : .ready
        }
    }

    var music: MusicState? {
        switch status {
        case .closed: return MusicState(others: false, open: false, hasSong: false, paused: true, blocked: false, title: "", version: "")
        case .ready: return state
        default: return nil
        }
    }

    /// 0.4초마다 부른다. 켜져 있으면 1초마다 상태를 묻는다. 묻는 것만으로 Spotify를 켜지는 않는다.
    func tick() {
        guard Self.isInstalled, Self.isRunning else { return stop() }
        if process?.isRunning != true { launch() }
        guard askedAt == nil, !next.isEmpty || Date().timeIntervalSince(polledAt) >= (error == -1743 ? 5 : 1) else { return }
        ask(next.isEmpty ? "poll" : next)
        next = ""
    }

    func send(_ want: String, start: Bool, hurry: Bool) {
        if want == "pause", state?.paused == false { next = "pause" }
        else if want == "play", start, state?.paused == true { next = "play" }
        else { next = "" }
        tick()
    }

    func stop() {
        guard process != nil || state != nil else { return }
        try? input?.close()                 // 띄운 쪽은 입력이 닫히면 끝난다
        (process, input, state, error, askedAt) = (nil, nil, nil, nil, nil)
        (buffer, tracker, next, polledAt) = (Data(), SpotifyTracker(), "", .distantPast)
    }

    private func ask(_ what: String) {
        if what == "pause" { tracker.paused() }
        askedAt = Date()
        polledAt = Date()
        try? input?.write(contentsOf: Data((what + "\n").utf8))
    }

    private func launch() {
        stop()
        let child = Process(), toChild = Pipe(), fromChild = Pipe()
        child.executableURL = Bundle.main.executableURL
        child.arguments = ["--spotify"]
        child.standardInput = toChild
        child.standardOutput = fromChild
        _ = fcntl(toChild.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        fromChild.fileHandleForReading.readabilityHandler = { [weak self, weak child] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async { if let self, self.process === child { self.receive(data) } }
        }
        do { try child.run() } catch { return }
        (process, input) = (child, toChild.fileHandleForWriting)
    }

    private func receive(_ data: Data) {
        buffer += data
        while let end = buffer.firstIndex(of: 10) {
            let line = buffer[buffer.startIndex..<end]
            buffer = Data(buffer[buffer.index(after: end)...])
            guard let reply = try? JSONDecoder().decode(SpotifyReply.self, from: line) else { continue }
            askedAt = nil
            error = reply.error
            guard reply.error == 0 else { state = nil; continue }
            stateAt = Date()
            state = tracker.read(reply, at: stateAt)
        }
    }

    // MARK: 띄운 쪽

    static func serve() -> Never {
        while let line = readLine() {
            var data = (try? JSONEncoder().encode(answer(line))) ?? Data()
            data.append(10)
            FileHandle.standardOutput.write(data)
        }
        exit(0)
    }

    private static let poll = NSAppleScript(source: """
    with timeout of 5 seconds
    tell application id "\(appID)"
        set theState to player state as text
        try
            return {theState, player position, duration of current track, id of current track, name of current track}
        on error
            return {theState, 0, 0, "", ""}
        end try
    end tell
    end timeout
    """)

    private static func answer(_ what: String) -> SpotifyReply {
        var problem: NSDictionary?
        func code() -> Int { problem?[NSAppleScript.errorNumber] as? Int ?? -1 }
        if what == "play" || what == "pause" {
            NSAppleScript(source: "with timeout of 5 seconds\ntell application id \"\(appID)\" to \(what)\nend timeout")?.executeAndReturnError(&problem)
            if problem != nil { return SpotifyReply(error: code()) }
        }
        guard let list = poll?.executeAndReturnError(&problem), problem == nil, list.numberOfItems == 5 else { return SpotifyReply(error: code()) }
        func item(_ i: Int) -> NSAppleEventDescriptor? { list.atIndex(i) }
        // 곡 길이는 밀리초로 준다.
        return SpotifyReply(state: item(1)?.stringValue ?? "stopped", position: item(2)?.doubleValue ?? 0, duration: (item(3)?.doubleValue ?? 0) / 1000,
                            id: item(4)?.stringValue ?? "", title: item(5)?.stringValue ?? "")
    }
}
