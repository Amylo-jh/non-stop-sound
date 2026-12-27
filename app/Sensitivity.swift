import Foundation

/// 다른 앱 소리가 얼마나 커야 소리가 난 것으로 볼지. 값은 dB이고 작을수록 민감하다.
struct Sensitivity: Equatable {
    /// 작은 말소리(대개 -50 dB보다 큼)보다 충분히 작고, 귀에 들리지 않는 잡음보다는 크다.
    static let base = -60.0
    static let range = -70.0 ... -20.0
    /// 기준을 한 번 넘은 소리는 이만큼 작아져도 이어진 소리로 센다. 말소리의 작은 부분에서 음악이 켜졌다 꺼지지 않게 한다.
    static let slack = 12.0

    private(set) var main = base
    private(set) var apps: [String: Double] = [:]      // 앱 id -> 따로 정한 기준

    init(main: Double = base, apps: [String: Double] = [:]) {
        self.main = Self.clamp(main)
        self.apps = apps.mapValues(Self.clamp)
    }

    /// 앱에 따로 정한 기준이 없으면 기본 기준을 따른다.
    func level(_ id: String) -> Double { apps[id] ?? main }

    /// id가 없으면 기본 기준을 바꾼다. 앱에 nil을 주면 다시 기본 기준을 따른다.
    mutating func set(_ level: Double?, for id: String? = nil) {
        if let id { apps[id] = level.map(Self.clamp) } else { main = Self.clamp(level ?? Self.base) }
    }

    static func clamp(_ level: Double) -> Double { min(range.upperBound, max(range.lowerBound, level.rounded())) }
    static func peak(_ level: Double) -> Float { Float(pow(10, level / 20)) }
    /// 이어진 소리가 끝났다고 볼 크기. 기본값과 그보다 민감한 설정에서는 기준과 같다.
    static func release(_ level: Double) -> Double { min(level, max(base, level - slack)) }
    /// 크기 막대와 슬라이더에서의 자리. 0이 가장 작은 소리다.
    static func position(_ level: Double) -> Double {
        min(1, max(0, (level - range.lowerBound) / (range.upperBound - range.lowerBound)))
    }
    static func text(_ level: Double) -> String { "\(Int(level)) dB" }

    /// 바뀐 기준을 로그 줄로 만든다.
    func changes(from old: Sensitivity, names: [String: String]) -> [String] {
        var lines: [String] = []
        if main != old.main { lines.append(L("log.sensitivity", ["old": Self.text(old.main), "new": Self.text(main)])) }
        for id in Set(apps.keys).union(old.apps.keys).sorted() where apps[id] != old.apps[id] {
            let name = names[id] ?? id
            lines.append(apps[id].map { L("log.sensitivity_app", ["app": name, "level": Self.text($0)]) } ?? L("log.sensitivity_app_default", ["app": name, "level": Self.text(main)]))
        }
        return lines
    }
}

/// 잰 크기에 앱마다의 기준을 붙이고, 기준을 넘은 소리가 이어지는 중인지 기억한다.
struct SoundGate {
    private var open: [String: (level: Double, last: Date)] = [:]

    mutating func apply(_ readings: [Reading], _ sensitivity: Sensitivity, now: Date) -> [Reading] {
        readings.map { reading in
            var r = reading
            guard case .peak = r.measure else { return r }
            r.level = sensitivity.level(r.id)
            // 기준을 바꿨으면 이어진 소리로 보지 않고 새 기준으로 다시 정한다.
            if let o = open[r.id] { r.held = o.level == r.level && now.timeIntervalSince(o.last) <= Switcher.gap }
            open[r.id] = r.isLoud ? (r.level, now) : r.held ? open[r.id] : nil
            return r
        }
    }
}

extension Sensitivity {
    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 민감도: \(label)")
            if !passed { ok = false }
        }
        var s = Sensitivity()
        check(s.main == -60 && peak(s.main) == 0.001 && release(-60) == -60 && release(-70) == -70, "기본값은 전과 같은 -60 dB다")
        s.set(-40)
        s.set(-30, for: "a")
        check(s.level("a") == -30 && s.level("b") == -40, "따로 정한 앱만 그 기준을 쓰고 나머지는 기본 기준을 따른다")
        let before = s
        s.set(nil, for: "a")
        check(s.level("a") == -40 && s.apps.isEmpty, "앱의 기준을 지우면 기본 기준을 따른다")
        check(s.changes(from: before, names: ["a": "가"]) == ["앱별 민감도: 가 기본값 따름 (-40 dB 이상)"], "바뀐 기준만 적는다")
        s.set(-99); check(s.main == -70, "범위를 벗어나지 않는다")

        func t(_ v: Double) -> Date { Date(timeIntervalSince1970: v) }
        func loud(_ gate: inout SoundGate, _ dB: Double, _ s: Sensitivity, _ time: Double) -> Bool {
            gate.apply([Reading(id: "a", name: "가", measure: .peak(peak(dB)))], s, now: t(time))[0].isLoud
        }
        let forty = Sensitivity(main: -40), own = Sensitivity(main: -40, apps: ["a": -30])
        var g = SoundGate()
        check(!loud(&g, -40.1, forty, 0), "기준보다 조금 작으면 소리로 치지 않는다")
        check(loud(&g, -39.9, forty, 1), "기준보다 조금 크면 소리로 친다")
        g = SoundGate()
        check(!loud(&g, -30.1, own, 0) && loud(&g, -29.9, own, 1), "앱에 따로 정한 기준으로 판단한다")
        g = SoundGate()
        check(loud(&g, -35, forty, 0) && loud(&g, -50, forty, 0.4) && !loud(&g, -53, forty, 0.8) && loud(&g, -50, forty, 1.6), "넘은 소리는 조금 작아져도 이어진 것으로 센다")
        check(!loud(&g, -80, forty, 3) && !loud(&g, -80, forty, 5) && !loud(&g, -50, forty, 5.4), "조용해진 뒤에는 다시 기준을 넘어야 한다")
        g = SoundGate()
        check(loud(&g, -35, forty, 0) && !loud(&g, -35, Sensitivity(main: -30), 0.4), "기준을 올리면 바로 적용된다")
        g = SoundGate()
        check(loud(&g, -59, Sensitivity(), 0) && !loud(&g, -61, Sensitivity(), 0.4), "기본값에서는 전과 똑같이 판단한다")

        // 큰 소리에만 반응할 때, 크기가 오르내리는 말소리에 음악이 켜졌다 꺼지지 않는다.
        var switcher = Switcher(), flips = 0
        switcher.start(playing: true)
        g = SoundGate()
        for i in 0..<100 {
            let time = Double(i) * 0.4, dB = i % 10 == 0 ? -28.0 : i % 10 < 8 ? -36.0 : -65.0
            let on = loud(&g, dB, Sensitivity(main: -30), time)
            let was = switcher.musicShouldPlay
            if switcher.update(audible: on ? ["a": 1] : [:], now: t(time)) != was { flips += 1 }
        }
        check(flips == 1 && !switcher.musicShouldPlay, "크기가 오르내리는 말소리에는 한 번만 멈춘다")
        return ok
    }
}
