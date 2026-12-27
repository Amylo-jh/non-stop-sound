import Foundation

/// 자동 전환이 켜져 있는지, 꺼져 있는지, 정한 시각까지 잠시 꺼져 있는지.
enum Power: Equatable {
    case on, off, paused(Date)

    init(enabled: Bool, pausedUntil: Date?, now: Date) {
        if !enabled { self = .off }
        else if let end = pausedUntil, end > now { self = .paused(end) }
        else { self = .on }
    }

    var isOn: Bool { self == .on }
    /// 꺼 둔 상태에서 시간을 정하면 나중에 저절로 켜지므로 막는다.
    var canPause: Bool { self != .off }
    var end: Date? { if case .paused(let end) = self { return end } else { return nil } }

    static func clock(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 잠시 끄기: \(label)")
            if !passed { ok = false }
        }
        let now = Date(timeIntervalSince1970: 1000), end = now.addingTimeInterval(1800)
        let on = Power(enabled: true, pausedUntil: nil, now: now)
        let off = Power(enabled: false, pausedUntil: end, now: now)
        let paused = Power(enabled: true, pausedUntil: end, now: now)
        check(on.isOn && on.canPause && on.end == nil, "켜져 있으면 체크되고 시간을 정할 수 있다")
        check(!off.isOn && !off.canPause && off.end == nil, "꺼져 있으면 시간을 정할 수 없다")
        check(!paused.isOn && paused.canPause && paused.end == end, "잠시 끈 동안에는 다시 켜기를 보인다")
        check(Power(enabled: true, pausedUntil: end, now: end.addingTimeInterval(-1)) == paused, "끝나기 직전까지 꺼져 있다")
        check(Power(enabled: true, pausedUntil: end, now: end) == .on, "정한 시각이 되면 켜진다")
        check(Power(enabled: false, pausedUntil: end, now: end) == .off, "직접 껐다면 시각이 지나도 켜지지 않는다")
        return ok
    }
}
