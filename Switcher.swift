import Foundation

/// 언제 음악을 틀고 멈출지 정하는 규칙. 화면이나 오디오와 무관해서 따로 시험할 수 있다.
struct Switcher {
    static let chrome = "com.google.Chrome"
    /// 이보다 짧게 끊긴 소리는 이어진 소리로 센다.
    static let gap: TimeInterval = 1.5

    private(set) var musicShouldPlay = false
    private var heard: [String: (since: Date, last: Date)] = [:]
    private var chromeSounding = false
    private(set) var blockers = Set<String>()      // 지금 음악을 멈추게 한 앱들
    private var quietSince: Date?
    private var pausedSince: Date?            // 우리가 멈춘 음악이 정말 멈췄다고 확인된 때
    /// 사용자가 음악을 직접 틀어서 잠시 봐주는 앱 -> 마지막으로 소리가 난 때
    private(set) var excused: [String: Date] = [:]
    /// 봐주는 앱도 이만큼 조용했으면 다시 평소 규칙을 따른다.
    static let forgive: TimeInterval = 5

    /// 영상 속 잠깐의 정적에는 음악을 틀지 않는다. 크롬은 소리가 그친 뒤 2초쯤 지나야 알려 주므로 덜 기다린다.
    var resumeDelay: TimeInterval { blockers == [Self.chrome] ? 1.0 : 2.5 }

    mutating func start(playing: Bool) {
        self = Switcher()
        musicShouldPlay = playing
    }

    /// audible: 지금 소리가 나는 앱 id -> 몇 초 이상 이어지면 음악을 멈출지
    mutating func update(audible: [String: TimeInterval], now: Date) -> Bool {
        for id in excused.keys where audible[id] != nil { excused[id] = now }
        excused = excused.filter { now.timeIntervalSince($0.value) < Self.forgive }
        let audible = audible.filter { excused[$0.key] == nil }
        chromeSounding = audible[Self.chrome] != nil
        for id in audible.keys {
            if let h = heard[id], now.timeIntervalSince(h.last) <= Self.gap {
                heard[id] = (h.since, now)
            } else {
                heard[id] = (now, now)
            }
        }
        heard = heard.filter { now.timeIntervalSince($0.value.last) <= Self.gap }
        let lasting = Set(audible.filter { now.timeIntervalSince(heard[$0.key]!.since) >= $0.value }.keys)

        if musicShouldPlay {
            if !lasting.isEmpty {
                musicShouldPlay = false
                blockers = lasting
                quietSince = nil
                pausedSince = nil
            }
        } else {
            blockers.formUnion(lasting)
            if blockers.isDisjoint(with: audible.keys) {
                let since = quietSince ?? now
                quietSince = since
                if now.timeIntervalSince(since) >= resumeDelay {
                    musicShouldPlay = true
                    blockers = []
                    quietSince = nil
                }
            } else {
                quietSince = nil
            }
        }
        return musicShouldPlay
    }

    enum Order: String { case play, pause, none }

    /// 음악 탭에 보낼 지시. paused는 확장이 방금 알려 준 실제 상태다.
    /// 다른 앱 때문에 멈춘 뒤 사용자가 음악을 직접 틀면 그 뜻을 따르고, 봐주기로 한 앱들을 돌려준다.
    mutating func order(paused: Bool, now: Date) -> (order: Order, excused: Set<String>) {
        if musicShouldPlay { return (.play, []) }
        // 크롬 탭 소리에는 계속 멈춰 둔다. 아직 시작하기 전에도 그렇다.
        if chromeSounding || blockers.subtracting([Self.chrome]).isEmpty {
            pausedSince = nil
            return (.pause, [])
        }
        if paused {
            let since = pausedSince ?? now
            pausedSince = since
            // 확실히 멈춘 뒤에는 손을 떼야 사용자가 트는 것을 알 수 있다.
            return (now.timeIntervalSince(since) < 2 ? .pause : .none, [])
        }
        // 멈춘 것을 확인하기 전이거나 막 멈춘 참이면, 우리 지시가 늦게 반영된 것일 수 있다.
        guard let since = pausedSince, now.timeIntervalSince(since) >= 2 else {
            pausedSince = nil
            return (.pause, [])
        }
        return (.play, takeOver(now: now))
    }

    /// 사용자가 음악을 직접 틀었다. 지금 소리 나는 앱들을 봐준다. 크롬의 다른 탭은 봐주지 않으므로 그 소리가 그친 뒤에 튼다.
    mutating func takeOver(now: Date) -> Set<String> {
        if chromeSounding { return [] }
        let forgiven = blockers.union(heard.keys).subtracting([Self.chrome])
        for id in forgiven { excused[id] = now; heard[id] = nil }
        musicShouldPlay = true
        blockers = []
        quietSince = nil
        pausedSince = nil
        return forgiven
    }

    static func selfTest() -> Bool {
        var s = Switcher()
        let a = ["A": 1.0], rdp = ["RDP": 3.0], tab = [chrome: 1.0]
        var ok = true
        func check(_ audible: [String: TimeInterval], _ time: Double, _ expected: Bool, _ label: String) {
            let got = s.update(audible: audible, now: Date(timeIntervalSince1970: time))
            print("\(got == expected ? "ok  " : "FAIL") \(label)")
            if got != expected { ok = false }
        }
        check([:], 0, false, "조용해진 직후에는 기다린다")
        check([:], 2.5, true, "계속 조용하면 음악을 튼다")
        check(a, 3, true, "소리가 막 났을 때는 유지")
        check([:], 3.8, true, "짧은 알림음은 무시")
        check(a, 6, true, "새 소리 시작")
        check(a, 7, false, "소리가 이어지면 음악을 멈춘다")
        check([:], 8, false, "영상이 막 멈춤")
        check(a, 10, false, "잠깐의 정적은 무시")
        check([:], 10.4, false, "영상이 끝남")
        check([:], 13, true, "음악이 이어진다")
        check(rdp, 20, true, "3초 규칙 앱: 경고음 시작")
        check(rdp, 21, true, "3초 규칙 앱: 1초째 유지")
        check([:], 22, true, "3초 규칙 앱: 짧은 경고음은 무시")
        check(rdp, 30, true, "3초 규칙 앱: 긴 소리 시작")
        check(rdp, 31, true, "3초 규칙 앱: 1초째")
        check(rdp, 32, true, "3초 규칙 앱: 2초째")
        check(rdp, 33, false, "3초 규칙 앱: 3초 이상이면 멈춘다")
        check([:], 34, false, "3초 규칙 앱: 소리 끝")
        check([:], 36.6, true, "음악이 이어진다")
        check(tab, 40, true, "크롬 탭 소리 시작")
        check(tab, 41, false, "크롬 탭 소리에 멈춘다")
        check([:], 42, false, "크롬 탭 소리 끝")
        check([:], 43.1, true, "크롬 뒤에는 더 빨리 이어진다")

        func expect(_ paused: Bool, _ time: Double, _ expected: Order, _ label: String) {
            let got = s.order(paused: paused, now: Date(timeIntervalSince1970: time)).order
            print("\(got == expected ? "ok  " : "FAIL") \(label)")
            if got != expected { ok = false }
        }
        s = Switcher()
        s.start(playing: true)
        check(a, 100, true, "직접 재생: 다른 앱 소리 시작")
        check(a, 101, false, "직접 재생: 음악을 멈춘다")
        expect(false, 101, .pause, "멈추라는 지시가 아직 반영되지 않아도 직접 튼 것으로 보지 않는다")
        expect(true, 101.4, .pause, "멈춘 것을 확인한다")
        expect(false, 102, .pause, "늦게 반영된 재생은 직접 튼 것으로 보지 않는다")
        expect(true, 102.4, .pause, "다시 멈춘 것을 확인하고 2초를 새로 센다")
        expect(true, 104.5, .none, "확실히 멈춘 뒤에는 손을 뗀다")
        check(a, 105, false, "소리가 이어지는 동안 멈춰 있다")
        expect(false, 105, .play, "사용자가 틀면 따른다")
        check(a, 109, true, "봐주는 앱 소리에는 계속 재생한다")
        check(["A": 1.0, "B": 1.0], 111, true, "다른 앱이 새로 소리를 낸다")
        check(["A": 1.0, "B": 1.0], 112, false, "새로 소리 낸 앱에는 멈춘다")
        s = Switcher()
        s.start(playing: true)
        check(a, 200, true, "다시: 소리 시작")
        check(a, 201, false, "다시: 멈춘다")
        expect(true, 201, .pause, "다시: 멈춘 것을 확인한다")
        expect(false, 203, .play, "다시: 직접 재생")
        check([:], 204, true, "봐주는 앱이 조용해짐")
        check(a, 207, true, "5초가 안 됐으면 계속 봐준다")
        check([:], 212.5, true, "5초 넘게 조용했다")
        check(a, 213, true, "다시 평소 규칙: 소리 시작")
        check(a, 214, false, "다시 평소 규칙: 멈춘다")
        s = Switcher()
        s.start(playing: true)
        check(tab, 300, true, "크롬 탭: 소리 시작")
        check(tab, 301, false, "크롬 탭: 멈춘다")
        expect(true, 301, .pause, "크롬 탭: 멈춘 것을 확인한다")
        expect(false, 305, .pause, "크롬 탭 소리에는 직접 틀어도 다시 멈춘다")
        s = Switcher()
        s.start(playing: true)
        check(a, 400, true, "메뉴에서 다시 재생: 소리 시작")
        check(a, 401, false, "메뉴에서 다시 재생: 멈춰 있음")
        _ = s.takeOver(now: Date(timeIntervalSince1970: 401))
        check(a, 403, true, "메뉴에서 다시 재생하면 지금 소리 나는 앱을 봐준다")
        check(["A": 1.0, chrome: 1.0], 404, true, "메뉴에서 다시 재생: 크롬 탭 소리 시작")
        check(["A": 1.0, chrome: 1.0], 405, false, "메뉴에서 다시 재생: 크롬 탭 소리에 멈춘다")
        _ = s.takeOver(now: Date(timeIntervalSince1970: 405))
        check(["A": 1.0, chrome: 1.0], 406, false, "크롬 탭 소리가 나는 동안에는 다시 재생을 골라도 기다린다")
        return ok
    }
}
