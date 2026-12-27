import AppKit

/// 어떤 앱이 마이크를 쓸 때 음악을 멈출지.
enum MicMode: String, CaseIterable {
    case off, calls, any
    var title: String {
        switch self {
        case .off: return L("common.off")
        case .calls: return L("calls.mode_calls")
        case .any: return L("calls.mode_any")
        }
    }
}

/// 마이크 사용이 끝난 뒤 할 일.
enum MicEnd: String, CaseIterable {
    case now, delay, manual
    var title: String {
        switch self {
        case .now: return L("calls.end_now")
        case .delay: return L("calls.end_delay")
        case .manual: return L("calls.end_manual")
        }
    }
}

/// 미리 넣어 둔 통화 앱. 앱 ID는 확인된 것만 넣는다. 출처는 CONTRIBUTING.md에 있다.
struct CallApp: Identifiable {
    let id: String
    let name: String
    var also: [String] = []         // 같은 앱의 다른 ID

    /// 크롬은 마이크를 쓰면서 통화 사이트가 열려 있을 때만 통화로 본다.
    static let chrome = CallApp(id: Switcher.chrome, name: "Google Chrome")

    static let all = [
        CallApp(id: "us.zoom.xos", name: "Zoom"),
        CallApp(id: "com.microsoft.teams2", name: "Microsoft Teams", also: ["com.microsoft.teams"]),
        CallApp(id: "com.hnc.Discord", name: "Discord"),
        // FaceTime과 iPhone에서 넘어온 통화는 macOS의 avconferenced가 마이크를 연다.
        CallApp(id: "com.apple.FaceTime", name: "FaceTime", also: ["com.apple.avconferenced"]),
        CallApp(id: "com.tinyspeck.slackmacgap", name: "Slack"),
        CallApp(id: "Cisco-Systems.Spark", name: "Webex", also: ["com.webex.meetingmanager"]),
        CallApp(id: "com.kakao.KakaoTalkMac", name: "KakaoTalk"),
        CallApp(id: "jp.naver.line.mac", name: "LINE"),
        CallApp(id: "ru.keepcoder.Telegram", name: "Telegram", also: ["com.tdesktop.Telegram", "org.telegram.desktop"]),
        CallApp(id: "net.whatsapp.WhatsApp", name: "WhatsApp"),
        CallApp(id: "org.whispersystems.signal-desktop", name: "Signal"),
        chrome,
    ]
    private static let main = Dictionary(uniqueKeysWithValues: all.flatMap { app in ([app.id] + app.also).map { ($0, app) } })
    static func find(_ id: String) -> CallApp? { main[id] }
}

/// 마이크를 쓰는 앱 가운데 어느 것에 음악을 멈출지. 소리는 듣지 않고 마이크를 열었는지만 본다.
struct MicRules: Equatable {
    var mode = MicMode.calls
    var off: Set<String> = []               // 끈 통화 앱
    var added: [String: String] = [:]       // 사용자가 더한 통화 앱: id -> 이름
    var ignored: [String: String] = [:]     // "어떤 앱이든"에서 뺄 앱

    /// browserCall: 크롬에 통화 사이트가 열려 있는지. isApp: 창을 띄우는 보통 앱인지.
    func calls(_ users: [SoundSource], browserCall: Bool, isApp: (String) -> Bool) -> [SoundSource] {
        var found: [String: SoundSource] = [:]
        for user in users {
            let app = CallApp.find(user.id), id = app?.id ?? user.id
            let counts: Bool
            switch mode {
            case .off: counts = false
            case .calls: counts = added[id] != nil || app != nil && !off.contains(id) && (id != Switcher.chrome || browserCall)
            // Siri처럼 macOS가 늘 마이크를 열어 두는 것은 앱이 아니므로 뺀다.
            case .any: counts = ignored[id] == nil && (app != nil || isApp(id))
            }
            if counts { found[id] = SoundSource(id: id, name: added[id] ?? app?.name ?? user.name) }
        }
        return found.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    /// 이 앱 때문에는 멈추지 않게 한다.
    mutating func exclude(_ app: SoundSource) {
        if mode == .any { ignored[app.id] = app.name; return }
        added[app.id] = nil
        if CallApp.find(app.id) != nil { off.insert(app.id) }
    }
}

/// 마이크를 쓰는 동안과 끝난 뒤 잠깐 음악을 멈춰 두는 순서.
struct MicHold {
    enum State: Equatable { case none, using([SoundSource]), waiting(Date) }
    enum Event: Equatable { case began([SoundSource]), changed([SoundSource]), ended(MicEnd), resumed }

    /// 앱이 켜질 때 마이크를 잠깐 열어 보기만 하는 것은 세지 않는다.
    static let confirm: TimeInterval = 0.6

    private(set) var state = State.none
    private var since: Date?

    var isActive: Bool { state != .none }

    mutating func update(_ users: [SoundSource], end: MicEnd, delay: TimeInterval, now: Date) -> Event? {
        if !users.isEmpty {
            switch state {
            case .using(let old):
                state = .using(users)
                return old == users ? nil : .changed(users)
            case .waiting:                  // 끊겼다가 이어진 통화다
                state = .using(users)
                return .began(users)
            case .none:
                let start = since ?? now
                since = start
                guard now.timeIntervalSince(start) >= Self.confirm else { return nil }
                state = .using(users)
                return .began(users)
            }
        }
        since = nil
        switch state {
        case .none: return nil
        case .using:
            state = end == .delay ? .waiting(now.addingTimeInterval(delay)) : .none
            return .ended(end)
        case .waiting(let until):
            guard now >= until else { return nil }
            state = .none
            return .resumed
        }
    }

    /// 기다리지 않고 이어서 튼다. 마이크를 쓰는 동안에는 바꾸지 않는다.
    mutating func skip() { if case .waiting = state { state = .none } }
    mutating func idle() { self = MicHold() }

    /// 남은 초. 끝날 때까지 1보다 작아지지 않는다.
    static func left(_ until: Date, now: Date) -> Int { max(1, Int(until.timeIntervalSince(now).rounded(.up))) }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 통화: \(label)")
            if !passed { ok = false }
        }
        func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 1000 + s) }
        func app(_ id: String) -> SoundSource { SoundSource(id: id, name: id) }
        let zoom = app("us.zoom.xos"), notes = app("com.example.notes"), siri = app("com.apple.CoreSpeech"), chrome = app(Switcher.chrome)
        let isApp: (String) -> Bool = { !$0.hasPrefix("com.apple.") }
        func ids(_ r: MicRules, _ users: [SoundSource], call: Bool = false) -> [String] { r.calls(users, browserCall: call, isApp: isApp).map(\.id) }
        var r = MicRules()
        check(ids(r, [zoom, notes, siri]) == [zoom.id], "통화 앱만: 받아쓰기 앱이 마이크를 써도 멈추지 않는다")
        check(ids(r, [app("com.apple.avconferenced"), app("com.microsoft.teams")]) == ["com.apple.FaceTime", "com.microsoft.teams2"], "마이크를 대신 여는 프로그램도 그 통화 앱으로 본다")
        check(ids(r, [chrome]) == [] && ids(r, [chrome], call: true) == [chrome.id], "크롬은 통화 사이트가 열려 있을 때만 통화다")
        r.off = [zoom.id]; r.added = [notes.id: "메모"]
        check(r.calls([zoom, notes], browserCall: false, isApp: isApp) == [SoundSource(id: notes.id, name: "메모")], "끈 앱은 빼고 더한 앱은 센다")
        r = MicRules(mode: .any)
        check(Set(ids(r, [zoom, notes, siri, chrome])) == [notes.id, chrome.id, zoom.id], "어떤 앱이든: 늘 마이크를 열어 두는 macOS 프로그램은 뺀다")
        r.exclude(notes)
        check(ids(r, [notes]) == [] && ids(MicRules(mode: .off), [zoom]) == [], "뺀 앱과 끈 기능에는 멈추지 않는다")
        var e = MicRules(added: [notes.id: "메모"])
        e.exclude(zoom); e.exclude(notes)
        check(ids(e, [zoom, notes]) == [], "통화 앱만: 화면에서 바로 뺄 수 있다")
        check(Set(CallApp.all.flatMap { [$0.id] + $0.also }).count == CallApp.all.reduce(0) { $0 + 1 + $1.also.count }, "앱 ID가 겹치지 않는다")

        var h = MicHold()
        check(h.update([zoom], end: .delay, delay: 3, now: t(0)) == nil && !h.isActive && h.update([], end: .delay, delay: 3, now: t(0.4)) == nil && !h.isActive, "마이크를 잠깐 열어 보기만 하면 멈추지 않는다")
        _ = h.update([zoom], end: .delay, delay: 3, now: t(1))
        check(h.update([zoom], end: .delay, delay: 3, now: t(1.8)) == .began([zoom]), "마이크를 쓰면 멈춘다")
        check(h.update([zoom], end: .delay, delay: 3, now: t(3000)) == nil && h.isActive, "통화가 길어도 그대로다")
        check(h.update([], end: .delay, delay: 3, now: t(3001)) == .ended(.delay) && h.state == .waiting(t(3004)), "끝나면 정한 시간을 센다")
        check(h.update([zoom], end: .delay, delay: 3, now: t(3002)) == .began([zoom]), "기다리는 동안 다시 쓰면 바로 이어서 멈춰 둔다")
        _ = h.update([], end: .delay, delay: 3, now: t(3010))
        check(h.update([], end: .delay, delay: 3, now: t(3012.9)) == nil && h.isActive && h.update([], end: .delay, delay: 3, now: t(3013)) == .resumed && !h.isActive, "시간이 되면 끝난다")
        for end in [MicEnd.now, .manual] {
            _ = h.update([zoom], end: end, delay: 3, now: t(4000)); _ = h.update([zoom], end: end, delay: 3, now: t(4001))
            check(h.update([], end: end, delay: 3, now: t(4002)) == .ended(end) && !h.isActive, "기다리지 않는 설정: \(end.rawValue)")
        }
        check(left(t(3), now: t(0)) == 3 && left(t(3), now: t(0.1)) == 3 && left(t(3), now: t(2.5)) == 1 && left(t(3), now: t(4)) == 1, "남은 초를 올려서 센다")
        return ok
    }
}
