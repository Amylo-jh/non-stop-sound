import Foundation

/// 예시 소리를 들려주는 동안 음악을 잠깐 멈췄다가 이어 트는 순서.
struct Preview {
    private enum Phase { case quieting(Date), sounding(Date), resuming(Date), done }

    static let quiet: TimeInterval = 1.5        // 음악이 멈추기를 기다리는 시간
    static let resume: TimeInterval = 5         // 다시 재생되기를 기다리는 시간

    /// 시작할 때 음악이 나오고 있었는지. 멈춰 있던 음악은 끝난 뒤에도 틀지 않는다.
    let musicWasPlaying: Bool
    private var phase: Phase

    init(musicPlaying: Bool, now: Date) {
        musicWasPlaying = musicPlaying
        phase = .quieting(now.addingTimeInterval(musicPlaying ? Self.quiet : 0))
    }

    /// 음악을 멈춰 두어야 하는지.
    var silences: Bool {
        guard musicWasPlaying else { return false }
        switch phase {
        case .quieting, .sounding: return true
        case .resuming, .done: return false
        }
    }
    var resumes: Bool { if case .resuming = phase { return true } else { return false } }
    var isDone: Bool { if case .done = phase { return true } else { return false } }

    /// 지금 예시 소리를 내야 하면 true. length: 예시 소리의 길이.
    mutating func step(musicPaused: Bool, length: TimeInterval, now: Date) -> Bool {
        switch phase {
        case .quieting(let end):
            guard musicPaused || now >= end else { return false }
            phase = .sounding(now.addingTimeInterval(length))
            return true
        case .sounding(let end):
            if now >= end { phase = musicWasPlaying ? .resuming(now.addingTimeInterval(Self.resume)) : .done }
        case .resuming(let end):
            if !musicPaused || now >= end { phase = .done }
        case .done: break
        }
        return false
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 예시 듣기: \(label)")
            if !passed { ok = false }
        }
        func t(_ s: Double) -> Date { Date(timeIntervalSince1970: s) }
        var p = Preview(musicPlaying: true, now: t(0))
        check(!p.step(musicPaused: false, length: 2, now: t(0)) && p.silences, "음악이 멈출 때까지 기다린다")
        check(p.step(musicPaused: true, length: 2, now: t(0.4)) && p.silences, "멈추면 소리를 낸다")
        check(!p.step(musicPaused: true, length: 2, now: t(2)) && p.silences, "소리가 나는 동안 음악을 멈춰 둔다")
        _ = p.step(musicPaused: true, length: 2, now: t(2.5))
        check(p.resumes && !p.silences, "끝나면 음악을 이어 튼다")
        _ = p.step(musicPaused: false, length: 2, now: t(3))
        check(p.isDone, "음악이 나오면 마친다")
        p = Preview(musicPlaying: false, now: t(0))
        check(p.step(musicPaused: true, length: 2, now: t(0)) && !p.silences, "멈춰 있던 음악은 건드리지 않고 바로 소리를 낸다")
        _ = p.step(musicPaused: true, length: 2, now: t(3))
        check(p.isDone && !p.resumes, "멈춰 있던 음악은 틀지 않는다")
        p = Preview(musicPlaying: true, now: t(0))
        check(p.step(musicPaused: false, length: 2, now: t(1.6)), "음악이 멈추지 않아도 오래 기다리지 않는다")

        // 예시를 듣느라 멈춘 것은 확장이 "us"로 알린다.
        var h = Hold()
        _ = h.update(paused: false, stop: .unknown, wanted: true, at: t(0))
        check(h.update(paused: true, stop: .us, wanted: true, at: t(1)) == .go && h.update(paused: true, stop: .us, wanted: true, at: t(4)) == .go
            && h.reason == nil, "예시를 듣느라 멈춘 것은 직접 멈춘 것이 아니다")
        let peaks = [-70.0, -60, -33, -20].map { abs(TestTone.peak(of: TestTone.wav(peak: Sensitivity.peak($0))) / Sensitivity.peak($0) - 1) }
        check(peaks.allSatisfy { $0 < 0.0001 }, "예시 소리의 가장 큰 순간이 기준과 같다")
        return ok
    }
}
