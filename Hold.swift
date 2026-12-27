import Foundation

/// 사용자가 직접 멈췄거나 플레이리스트가 끝나서, 다시 틀지 않고 기다리는 상태를 정하는 규칙.
struct Hold {
    enum Reason: Equatable {
        case owner, ended

        var title: String { self == .owner ? "음악 일시정지됨" : "플레이리스트 끝" }
        var why: String { self == .owner ? "YouTube Music에서 직접 멈췄습니다" : "플레이리스트를 끝까지 재생했습니다" }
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
    static let retry: TimeInterval = 10             // 다시 재생하라고 한 뒤 끝난 곡이 다시 시작되기를 기다리는 시간

    private(set) var reason: Reason?
    private var playing = false                     // 우리가 틀어 두려는 동안 재생되는 것을 봤는지
    private var seen: (stop: Stop, since: Date)?
    private var heldSince = Date.distantPast        // 멈춘 것을 처음 본 때
    private var outputChangedAt = Date.distantPast
    private var restarting = false

    /// wanted: 음악을 틀어 두려던 중인지. at: 확장이 이 상태를 알려 준 때.
    mutating func update(paused: Bool, stop: Stop, wanted: Bool, at: Date) -> Step {
        guard paused else {
            played()
            if wanted { playing = true }
            return .go
        }
        if reason != nil { return .hold }
        if seen?.stop != stop { seen = (stop, at) }
        let since = seen!.since, lasted = at.timeIntervalSince(since)
        switch stop {
        case .us, .unknown:
            playing = false
            return .go
        case .asking:
            return .go
        case .changing:
            return playing && lasted < Self.nextSong ? .wait : .go
        case .paused:
            guard playing else { return .go }
            if abs(since.timeIntervalSince(outputChangedAt)) <= Self.nearOutputChange {
                playing = false
                return .go
            }
            return lasted < Self.confirm ? .wait : hold(.owner, since)
        case .ended:
            if restarting { return lasted < Self.retry ? .go : hold(.ended, since) }
            return lasted < Self.nextSong ? .wait : hold(.ended, since)
        }
    }

    private mutating func hold(_ why: Reason, _ since: Date) -> Step {
        reason = why
        heldSince = since
        playing = false
        restarting = false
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
    }

    /// 자동 전환을 쉰다. 멈춰 둔 상태는 남긴다.
    mutating func idle() {
        playing = false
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
        check(h.update(paused: true, stop: .ended, wanted: true, at: t(31)) == .hold && h.reason == .ended, "그래도 시작되지 않으면 다시 멈춰 둔다")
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
        return ok
    }
}
