import Foundation

/// 플레이리스트가 끝나면 할 일. 재생 화면과 메뉴에서 고른다.
enum QueueEnd: String, CaseIterable {
    case restart, stop
    static var label: String { L("playback.queue_end") }
    var title: String { self == .restart ? L("playback.queue_restart") : L("playback.queue_stop") }
}

/// 사용자가 직접 멈췄거나 플레이리스트가 끝나서, 다시 틀지 않고 기다리는 상태를 정하는 규칙.
struct Hold {
    enum Reason: String {
        case owner, ended, stuck, call

        var title: String {
            switch self {
            case .owner: return L("notice.paused")
            case .ended: return L("notice.ended")
            case .stuck: return L("notice.stuck")
            case .call: return L("notice.call")
            }
        }

        var why: String {
            switch self {
            case .owner: return L("hold.owner", ["app": MusicApp.current.name])
            case .ended: return L("hold.ended")
            case .stuck: return L("hold.stuck")
            case .call: return L("hold.call")
            }
        }
    }

    /// 확장이 알려 주는, 음악이 멈춰 있는 까닭.
    enum Stop: String {
        case us             // 우리가 보낸 지시로 멈춤
        case paused         // 듣던 곡이 우리 지시 없이 멈춤
        case ended          // 끝까지 재생함
        case changing       // 곡이 바뀌거나 불러오는 중
        case asking         // "계속 시청하시겠습니까?" 창이 떠 있음
        case unknown        // 확장이 재생을 본 적이 없음
    }

    /// 틀어도 되는지, 까닭을 확인하느라 잠깐 기다리는지, 멈춰 둔 채로 있을지.
    enum Step: Equatable { case go, wait, hold }

    static let confirm: TimeInterval = 0.8          // 직접 멈춘 것이 맞는지 확인하는 시간
    static let nextSong: TimeInterval = 4           // 다음 곡이 이어지는지 기다리는 시간
    static let nearOutputChange: TimeInterval = 3   // 출력 기기가 바뀔 때 크롬이나 macOS가 멈추기도 한다
    static let retry: TimeInterval = 10             // 끝난 플레이리스트가 다시 시작되기를 기다리는 시간
    static let realPlay: TimeInterval = 5           // 이만큼 이어서 나왔으면 제대로 재생된 것이다
    static let tries = 3                            // 제대로 재생되지 않고 또 끝나면 이만큼만 다시 튼다

    private(set) var reason: Reason?
    private var playing = false                     // 우리가 틀어 두려는 동안 재생되는 것을 봤는지
    private var seen: (stop: Stop, since: Date)?
    private var heldSince = Date.distantPast        // 멈춘 것을 처음 본 때
    private var outputChangedAt = Date.distantPast
    private var restarting = false                  // 끝난 플레이리스트를 다시 트는 중인지
    private var fromEnd = false                     // 그 뒤로 끝난 것을 확인했는지
    private var tryingSince: Date?
    private(set) var tried = 0                      // 제대로 재생되지 않은 채 이어서 다시 튼 횟수
    private(set) var restarts = 0                   // 스스로 다시 틀기로 한 횟수. 기록에 쓴다
    private var playingSince: Date?
    private var reallyPlayed = false                // 마지막으로 다시 튼 뒤 제대로 재생됐는지

    /// wanted: 음악을 틀어 두려던 중인지. at: 확장이 이 상태를 알려 준 때.
    /// finished: 끝난 곡이 건너뛰지 않고 끝까지 나왔는지. blocked: 크롬이 자동 재생을 막았는지.
    mutating func update(paused: Bool, stop: Stop, wanted: Bool, at: Date,
                         atEnd: QueueEnd = .stop, finished: Bool = false, blocked: Bool = false) -> Step {
        guard paused else {
            played()
            if wanted { playing = true }
            let since = playingSince ?? at
            playingSince = since
            if at.timeIntervalSince(since) >= Self.realPlay { reallyPlayed = true }
            return .go
        }
        playingSince = nil
        if reason != nil { return .hold }
        if seen?.stop != stop { seen = (stop, at) }
        let since = seen!.since, lasted = at.timeIntervalSince(since)
        switch stop {
        case .us, .unknown:
            playing = false
            restarting = false
            return .go
        case .asking:
            return .go
        case .changing:
            if restarting && fromEnd { return trying(wanted && !blocked, at) }
            return playing && lasted < Self.nextSong ? .wait : .go
        case .paused:
            guard playing else { return .go }
            if abs(since.timeIntervalSince(outputChangedAt)) <= Self.nearOutputChange {
                playing = false
                return .go
            }
            return lasted < Self.confirm ? .wait : hold(.owner, since)
        case .ended:
            if !restarting {
                if lasted < Self.nextSong { return .wait }
                if atEnd == .stop { return hold(.ended, since) }
                if reallyPlayed || finished { tried = 0 }
                if tried >= Self.tries { return hold(.stuck, since) }
                tried += 1
                restarts += 1
                reallyPlayed = false
                restarting = true
                tryingSince = nil
            }
            fromEnd = true
            return trying(wanted && !blocked, at)
        }
    }

    /// 다시 틀어도 되는 동안에만 시간을 센다. 다른 소리가 나는 동안에는 그칠 때까지 기다린다.
    private mutating func trying(_ allowed: Bool, _ at: Date) -> Step {
        guard allowed else { tryingSince = nil; return .go }
        let since = tryingSince ?? at
        tryingSince = since
        return at.timeIntervalSince(since) < Self.retry ? .go : hold(.stuck, since)
    }

    private mutating func hold(_ why: Reason, _ since: Date) -> Step {
        reason = why
        heldSince = since
        playing = false
        restarting = false
        tried = 0
        return .hold
    }

    /// 음악이 다시 나온다. 멈춰 둘 까닭이 없어졌다.
    mutating func played() {
        reason = nil
        seen = nil
        restarting = false
    }

    /// 메뉴에서 다시 재생을 골랐거나 자동 전환을 껐다 켰다. 끝난 플레이리스트도 다시 튼다.
    mutating func release() {
        reason = nil
        seen = nil
        playing = false
        restarting = true
        fromEnd = false
        tryingSince = nil
        tried = 0
    }

    /// 앱을 다시 켜기 전에 멈춰 둔 상태를 이어받거나, 통화가 끝난 뒤 멈춰 둔다.
    mutating func restore(_ why: Reason) {
        reason = why
        playing = false
        restarting = false
    }

    /// 자동 전환을 쉰다. 멈춰 둔 상태는 남긴다.
    mutating func idle() {
        playing = false
        playingSince = nil
        tryingSince = nil
        seen = nil
    }

    /// 출력 기기가 바뀌었다. 바로 앞에서 멈춘 것은 직접 멈춘 것이 아니었다.
    mutating func outputChanged(at: Date) {
        outputChangedAt = at
        guard reason == .owner, abs(at.timeIntervalSince(heldSince)) <= Self.nearOutputChange else { return }
        reason = nil
        seen = nil
    }

    /// 확인하는 동안에는 확장에게 더 자주 묻는다.
    var checking: Bool { reason == nil && (seen?.stop == .paused || seen?.stop == .ended) }
}

extension Hold {
    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 멈춰 두기: \(label)")
            if !passed { ok = false }
        }
        func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 1000 + s) }
        /// 0초에 재생 중이던 상태.
        func listening() -> Hold {
            var h = Hold()
            _ = h.update(paused: false, stop: .unknown, wanted: true, at: t(0))
            return h
        }
        func held(_ why: Reason) -> Hold {
            var h = listening()
            _ = h.update(paused: true, stop: why == .owner ? .paused : .ended, wanted: true, at: t(10))
            _ = h.update(paused: true, stop: why == .owner ? .paused : .ended, wanted: true, at: t(15))
            return h
        }

        var h = listening()
        check(h.update(paused: true, stop: .paused, wanted: true, at: t(1)) == .wait && h.reason == nil, "멈춘 것을 보면 바로 다시 틀지 않는다")
        check(h.update(paused: true, stop: .paused, wanted: true, at: t(2)) == .hold && h.reason == .owner, "우리 지시 없이 멈췄으면 직접 멈춘 것이다")
        check(h.update(paused: true, stop: .paused, wanted: false, at: t(60)) == .hold
            && h.update(paused: true, stop: .paused, wanted: true, at: t(90)) == .hold, "다른 소리가 났다가 그쳐도 멈춰 둔다")
        check(h.update(paused: false, stop: .paused, wanted: true, at: t(91)) == .go && h.reason == nil, "YouTube Music에서 틀면 풀린다")
        h = listening()
        _ = h.update(paused: true, stop: .paused, wanted: true, at: t(1))
        check(h.update(paused: true, stop: .paused, wanted: false, at: t(2)) == .hold, "멈추자마자 다른 소리가 나도 직접 멈춘 것이다")

        h = listening()
        check(h.update(paused: true, stop: .us, wanted: false, at: t(1)) == .go
            && h.update(paused: true, stop: .us, wanted: true, at: t(30)) == .go, "우리가 멈춘 음악은 이어서 튼다")
        h = listening()
        _ = h.update(paused: false, stop: .unknown, wanted: false, at: t(1))
        check(h.update(paused: true, stop: .us, wanted: true, at: t(2)) == .go && h.reason == nil, "늦게 반영된 우리 지시는 직접 멈춘 것이 아니다")
        h = listening()
        check(h.update(paused: true, stop: .changing, wanted: true, at: t(1)) == .wait
            && h.update(paused: false, stop: .unknown, wanted: true, at: t(3)) == .go && h.reason == nil, "곡이 바뀌는 동안에는 기다린다")
        _ = h.update(paused: true, stop: .changing, wanted: true, at: t(10))
        check(h.update(paused: true, stop: .changing, wanted: true, at: t(15)) == .go && h.reason == nil, "불러온 곡이 시작되지 않으면 튼다")
        h = listening()
        check(h.update(paused: true, stop: .unknown, wanted: true, at: t(5)) == .go, "새로 연 페이지에서는 이어서 튼다")
        h = listening()
        check(h.update(paused: true, stop: .asking, wanted: true, at: t(1)) == .go
            && h.update(paused: true, stop: .asking, wanted: true, at: t(9)) == .go, "계속 듣는지 묻는 창에는 계속 재생한다")
        h = Hold()
        check(h.update(paused: true, stop: .paused, wanted: true, at: t(0)) == .go
            && h.update(paused: true, stop: .paused, wanted: true, at: t(9)) == .go, "재생된 적이 없으면(자동 재생 막힘) 직접 멈춘 것이 아니다")

        h = listening()
        h.outputChanged(at: t(1))
        check(h.update(paused: true, stop: .paused, wanted: true, at: t(3)) == .go
            && h.update(paused: true, stop: .paused, wanted: true, at: t(6)) == .go, "출력 기기가 바뀐 직후에 멈추면 이어서 튼다")
        h = listening()
        _ = h.update(paused: true, stop: .paused, wanted: true, at: t(1))
        _ = h.update(paused: true, stop: .paused, wanted: true, at: t(2))
        h.outputChanged(at: t(3))
        check(h.reason == nil && h.update(paused: true, stop: .paused, wanted: true, at: t(3.5)) == .go, "멈춘 직후에 출력 기기가 바뀌어도 이어서 튼다")
        h = held(.owner)
        h.outputChanged(at: t(60))
        check(h.reason == .owner, "한참 뒤에 출력 기기가 바뀌면 멈춰 둔다")
        h = listening()
        h.outputChanged(at: t(1))
        _ = h.update(paused: true, stop: .paused, wanted: true, at: t(5))
        check(h.update(paused: true, stop: .paused, wanted: true, at: t(6)) == .hold, "출력 기기가 바뀌고 3초가 지난 뒤에 멈추면 직접 멈춘 것이다")

        h = listening()
        check(h.update(paused: true, stop: .ended, wanted: true, at: t(1)) == .wait
            && h.update(paused: true, stop: .ended, wanted: true, at: t(4)) == .wait, "곡이 끝나면 다음 곡을 기다린다")
        check(h.update(paused: true, stop: .ended, wanted: true, at: t(5)) == .hold && h.reason == .ended, "이어지는 곡이 없으면 플레이리스트 끝이다")
        h = listening()
        _ = h.update(paused: true, stop: .ended, wanted: true, at: t(1))
        _ = h.update(paused: true, stop: .changing, wanted: true, at: t(3))
        check(h.update(paused: false, stop: .unknown, wanted: true, at: t(5)) == .go && h.reason == nil, "다음 곡이 이어지면 그대로 둔다")

        h = held(.ended)
        h.release()
        check(h.update(paused: true, stop: .ended, wanted: true, at: t(20)) == .go && h.reason == nil, "다시 재생을 고르면 끝난 플레이리스트도 튼다")
        check(h.update(paused: true, stop: .ended, wanted: true, at: t(31)) == .hold && h.reason == .stuck, "그래도 시작되지 않으면 다시 멈춰 둔다")
        h = held(.owner)
        h.release()
        check(h.update(paused: true, stop: .paused, wanted: true, at: t(20)) == .go
            && h.update(paused: true, stop: .paused, wanted: true, at: t(25)) == .go, "다시 재생을 고르거나 껐다 켜면 직접 멈춘 음악도 튼다")
        h = held(.owner)
        h.idle()
        check(h.reason == .owner && h.update(paused: true, stop: .paused, wanted: true, at: t(40)) == .hold, "쉬거나 연결이 잠깐 끊겨도 멈춰 둔다")
        h = listening()
        h.idle()
        check(h.update(paused: true, stop: .paused, wanted: true, at: t(40)) == .go, "쉬는 동안 멈춘 음악은 평소대로 튼다")

        func ended(_ h: inout Hold, _ s: Double, wanted: Bool = true, finished: Bool = false, blocked: Bool = false) -> Step {
            h.update(paused: true, stop: .ended, wanted: wanted, at: t(s), atEnd: .restart, finished: finished, blocked: blocked)
        }
        h = listening()
        check(ended(&h, 1) == .wait && ended(&h, 4) == .wait && h.tried == 0, "처음부터 다시 재생: 먼저 다음 곡을 기다린다")
        check(ended(&h, 5) == .go && h.reason == nil && h.tried == 1, "처음부터 다시 재생: 이어지는 곡이 없으면 다시 튼다")
        _ = h.update(paused: true, stop: .changing, wanted: true, at: t(6), atEnd: .restart)
        check(h.update(paused: false, stop: .unknown, wanted: true, at: t(7), atEnd: .restart) == .go && h.reason == nil, "처음부터 다시 재생: 불러와서 재생되면 멈춰 두지 않는다")
        _ = h.update(paused: true, stop: .paused, wanted: true, at: t(20), atEnd: .restart)
        check(h.update(paused: true, stop: .paused, wanted: true, at: t(21), atEnd: .restart) == .hold && h.reason == .owner, "처음부터 다시 재생: 그 뒤에 직접 멈추면 멈춰 둔다")
        h = listening()
        _ = ended(&h, 1, wanted: false)
        check(ended(&h, 5, wanted: false) == .go && ended(&h, 60, wanted: false) == .go && ended(&h, 61) == .go && ended(&h, 65) == .go
            && h.reason == nil && h.tried == 1, "처음부터 다시 재생: 다른 소리가 나는 동안은 실패로 세지 않는다")
        check(ended(&h, 72) == .hold && h.reason == .stuck, "처음부터 다시 재생: 끝내 시작되지 않으면 멈춰 두고 알린다")
        h = listening()
        _ = ended(&h, 1); _ = ended(&h, 5)
        _ = h.update(paused: true, stop: .changing, wanted: true, at: t(6), atEnd: .restart)
        check(h.update(paused: true, stop: .changing, wanted: true, at: t(16), atEnd: .restart) == .hold && h.reason == .stuck, "처음부터 다시 재생: 첫 곡을 불러오지 못해도 멈춰 둔다")
        h = listening()
        _ = ended(&h, 1); _ = ended(&h, 5)
        check(ended(&h, 30, blocked: true) == .go && h.reason == nil, "처음부터 다시 재생: 자동 재생이 막힌 것은 전처럼 안내한다")

        /// 플레이리스트가 끝나고, 다시 틀면 seconds초 동안 나오다가 또 끝나기를 되풀이한다.
        func rounds(_ count: Int, seconds: Double, finished: Bool) -> Hold {
            var h = listening(), time = 1.0
            for _ in 0..<count where h.reason == nil {
                _ = ended(&h, time, finished: finished)
                _ = ended(&h, time + 4, finished: finished)
                if h.reason != nil { break }
                var s = 0.0
                while s <= seconds { _ = h.update(paused: false, stop: .unknown, wanted: true, at: t(time + 5 + s), atEnd: .restart); s += 1 }
                time += 6 + seconds
            }
            return h
        }
        check(rounds(3, seconds: 0, finished: false).reason == nil && rounds(4, seconds: 0, finished: false).reason == .stuck, "처음부터 다시 재생: 틀자마자 끝나면 세 번까지만 해 본다")
        check(rounds(20, seconds: 2, finished: true).reason == nil && rounds(20, seconds: 2, finished: true).restarts == 20, "처음부터 다시 재생: 짧은 곡도 끝까지 나왔으면 계속 되풀이한다")
        check(rounds(20, seconds: 6, finished: false).reason == nil, "처음부터 다시 재생: 한동안 나왔으면 계속 되풀이한다")
        return ok
    }
}
