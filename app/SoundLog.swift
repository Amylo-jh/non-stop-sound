import Foundation

/// 같은 종류의 줄이 짧은 시간에 쏟아지면 줄여서, 한 앱이 로그를 다 채우지 못하게 한다.
struct LineLimiter {
    static let window: TimeInterval = 60
    static let limit = 10
    private var recent: [String: (since: Date, count: Int)] = [:]

    /// 지금 남겨도 되는 줄이면 true.
    mutating func allow(_ key: String, now: Date) -> Bool {
        var r = recent[key] ?? (now, 0)
        r.count += 1
        recent[key] = r
        return r.count <= Self.limit
    }

    /// 1분이 지난 종류를 정리하고, 줄인 것이 있으면 (종류, 줄 수)로 돌려준다.
    mutating func expired(now: Date) -> [(key: String, skipped: Int)] {
        let old = recent.filter { now.timeIntervalSince($0.value.since) >= Self.window }
        for key in old.keys { recent[key] = nil }
        return old.filter { $0.value.count > Self.limit }.map { ($0.key, $0.value.count - Self.limit) }.sorted { $0.key < $1.key }
    }
}

/// 앱별 소리가 언제 시작하고 그쳤는지, 얼마나 컸는지를 로그 줄로 만든다.
struct SoundLog {
    struct Sound {
        let since: Date
        var last: Date
        var peak: Float?        // 크롬 탭은 크기를 모른다
        var length: TimeInterval { last.timeIntervalSince(since) }
        var peakText: String { peak.map { L("log.peak", ["level": decibels($0)]) } ?? L("log.peak_unknown") }
    }

    private struct Open {
        let name: String
        let since: Date
        var measuredSince: Date
        var peak: Float = 0
        var failure: String?
        var loud = false
        var quietNoted = false
    }

    private var open: [String: Open] = [:]
    private(set) var sounds: [String: Sound] = [:]
    private var names: [String: String] = [:]
    private var limiter = LineLimiter()

    static func seconds(_ t: TimeInterval) -> String { L("common.seconds_exact", ["number": String(format: "%.1f", max(0, t))]) }

    mutating func update(_ readings: [Reading], rule: (String) -> String, now: Date) -> [String] {
        var lines: [(key: String, text: String)] = []
        let current = Dictionary(uniqueKeysWithValues: readings.map { ($0.id, $0) })

        for r in readings {
            names[r.id] = r.name
            let label = "\(r.name) (\(r.id))"
            if r.measure != .tab {
                var o = open[r.id] ?? Open(name: r.name, since: now, measuredSince: now)
                if open[r.id] == nil { lines.append((r.id, L("log.output_open", ["app": label, "rule": rule(r.id)]))) }
                var failure: String?
                if case .failed(let reason) = r.measure { failure = reason }
                if case .peak(let peak) = r.measure { o.peak = max(o.peak, peak) }
                if o.failure != failure {
                    lines.append((r.id, failure.map { L("log.measure_failed", ["app": label, "reason": $0]) } ?? L("log.measure_start", ["app": label])))
                    o.failure = failure
                    o.measuredSince = now
                }
                o.loud = o.loud || r.isLoud
                if case .waiting = r.measure { o.measuredSince = now }
                if !o.loud, !o.quietNoted, failure == nil, now.timeIntervalSince(o.measuredSince) >= 10 {
                    o.quietNoted = true
                    lines.append((r.id, L("log.output_quiet", ["app": label, "level": decibels(o.peak)])))
                }
                open[r.id] = o
            }
            guard r.isLoud else { continue }
            var peak: Float?
            if case .peak(let p) = r.measure { peak = p }
            if var s = sounds[r.id] {
                s.last = now
                if let peak { s.peak = max(s.peak ?? 0, peak) }
                sounds[r.id] = s
            } else {
                sounds[r.id] = Sound(since: now, last: now, peak: peak)
                lines.append((r.id, L("log.sound_start", ["app": label, "level": r.text, "rule": rule(r.id)])))
            }
        }
        for (id, s) in sounds where now.timeIntervalSince(s.last) > Switcher.gap {
            lines.append((id, L("log.sound_end", ["app": names[id] ?? id, "time": Self.seconds(s.length), "peak": s.peakText])))
            sounds[id] = nil
        }
        for (id, o) in open where current[id] == nil {
            let time = Self.seconds(now.timeIntervalSince(o.since))
            lines.append((id, o.failure == nil ? L("log.output_closed", ["app": o.name, "time": time, "level": decibels(o.peak)]) : L("log.output_closed_unmeasured", ["app": o.name, "time": time])))
            open[id] = nil
        }

        var result = limiter.expired(now: now).map { L("log.similar", ["key": names[$0.key] ?? $0.key, "number": $0.skipped]) }
        for line in lines where limiter.allow(line.key, now: now) { result.append(line.text) }
        return result
    }

    /// 음악을 멈춘 까닭. "Windows App, 3.2초 이어짐, 최대 -41 dB, 규칙 3초 이상"
    func reason(_ blockers: Set<String>, rule: (String) -> String) -> String {
        blockers.sorted().map { id in
            let s = sounds[id]
            return [names[id] ?? id, s.map { L("log.lasted", ["time": Self.seconds($0.length)]) }, s?.peakText, L("log.rule_text", ["rule": rule(id)])]
                .compactMap { $0 }.joined(separator: ", ")
        }.joined(separator: " / ")
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 소리 기록: \(label)")
            if !passed { ok = false }
        }
        func at(_ t: Double) -> Date { Date(timeIntervalSince1970: t) }
        func r(_ m: Reading.Measure) -> [Reading] { [Reading(id: "a.b", name: "A", measure: m)] }
        let rule: (String) -> String = { _ in "3초 이상" }
        var log = SoundLog()
        check(log.update(r(.peak(0)), rule: rule, now: at(0)) == ["출력 엶: A (a.b), 규칙 3초 이상"], "조용히 출력을 열면 적는다")
        check(log.update(r(.peak(0.0005)), rule: rule, now: at(5)).isEmpty, "바뀐 것이 없으면 적지 않는다")
        check(log.update(r(.peak(0)), rule: rule, now: at(10)).first?.contains("기준보다 큰 소리 없음 (10초 동안 최대 -66 dB)") == true, "조용한 앱의 크기를 한 번 적는다")
        check(log.update(r(.peak(0.01)), rule: rule, now: at(20)) == ["소리 시작: A (a.b), -40 dB, 규칙 3초 이상"], "소리 시작")
        _ = log.update(r(.peak(0.1)), rule: rule, now: at(21))
        _ = log.update(r(.peak(0.01)), rule: rule, now: at(22))
        _ = log.update(r(.peak(0.01)), rule: rule, now: at(23.2))
        check(log.reason(["a.b"], rule: rule) == "A, 3.2초 이어짐, 최대 -20 dB, 규칙 3초 이상", "멈춘 까닭에 길이와 크기를 적는다")
        check(log.update(r(.peak(0)), rule: rule, now: at(25)) == ["소리 끝: A, 3.2초 이어짐, 최대 -20 dB"], "소리 끝")
        check(log.update([], rule: rule, now: at(26)) == ["출력 닫음: A, 26.0초 동안 최대 -20 dB"], "출력을 닫으면 적는다")
        log = SoundLog()
        check(log.update(r(.failed("권한 없음")), rule: rule, now: at(0)).last?.hasPrefix("측정 못 함: A (a.b), 권한 없음") == true, "재지 못한 까닭을 적는다")
        log = SoundLog()
        var count = 0
        for i in 0..<25 { count += log.update(i % 2 == 0 ? r(.peak(0)) : [], rule: rule, now: at(Double(i))).count }
        check(count == LineLimiter.limit, "1분에 \(LineLimiter.limit)줄까지만 남긴다")
        check(log.update([], rule: rule, now: at(61)).first == "A: 1분 동안 비슷한 기록 15줄을 줄였습니다", "줄인 수를 적는다")
        return ok
    }
}
