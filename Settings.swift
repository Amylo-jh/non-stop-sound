import AppKit

struct DeviceRow: Identifiable, Equatable {
    let id: String
    let name: String
    let label: String        // 이름이 같은 기기는 (1), (2)를 붙인다
    let kind: OutputDevice.Kind
    let connected: Bool
    let current: Bool
}

/// 저장되는 설정과 설정 창에 보이는 현재 상태.
final class Settings: ObservableObject {
    static let ignore = -1.0
    static let delays: [(Double, String)] = [(ignore, "무시"), (1, "1초 이상"), (3, "3초 이상"), (5, "5초 이상"), (10, "10초 이상")]

    static let pauses: [(minutes: Double, title: String, short: String)] = [(30, "30분 동안 끄기", "30분"), (60, "1시간 동안 끄기", "1시간")]

    private let defaults = UserDefaults.standard

    @Published private(set) var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled") } }
    @Published private(set) var pausedUntil: Date? { didSet { defaults.set(pausedUntil, forKey: "pausedUntil") } }
    @Published var setupDone: Bool { didSet { defaults.set(setupDone, forKey: "setupDone") } }
    @Published var allDevices: Bool { didSet { defaults.set(allDevices, forKey: "allDevices") } }
    @Published var devices: [String: String] { didSet { defaults.set(devices, forKey: "devices") } }   // uid -> 이름
    @Published var rules: [String: Double] { didSet { defaults.set(rules, forKey: "rules") } }         // 앱 id -> 초
    @Published var apps: [String: String] { didSet { defaults.set(apps, forKey: "apps") } }            // 소리를 낸 적 있는 앱

    /// 다른 앱 소리가 얼마나 커야 반응할지.
    @Published var sensitivity: Sensitivity {
        didSet { defaults.set(sensitivity.main, forKey: "sensitivity"); defaults.set(sensitivity.apps, forKey: "sensitivities") }
    }

    @Published var noticeColored: Bool { didSet { defaults.set(noticeColored, forKey: "noticeColored"); onNotice?() } }   // 메뉴 막대 알림에 배경 색을 넣을지
    @Published var noticeColor: String { didSet { defaults.set(noticeColor, forKey: "noticeColor"); onNotice?() } }        // "#RRGGBB"
    var onNotice: (() -> Void)?

    @Published var logToFile: Bool { didSet { defaults.set(logToFile, forKey: "logToFile"); applyLog() } }
    @Published var logFolder: String { didSet { defaults.set(logFolder, forKey: "logFolder"); applyLog() } }
    @Published var logLimit: Int { didSet { defaults.set(logLimit, forKey: "logLimit"); applyLog() } }                // MB

    @Published var queueEnd: QueueEnd {               // 플레이리스트가 끝나면 할 일
        didSet { defaults.set(queueEnd.rawValue, forKey: "queueEnd"); if queueEnd != oldValue { onQueueEnd?() } }
    }
    var onQueueEnd: (() -> Void)?

    @Published var page: Page { didSet { defaults.set(page.rawValue, forKey: "page") } }              // 마지막으로 본 화면

    @Published private(set) var icon: String? { didSet { defaults.set(icon, forKey: "icon") } }        // 고른 아이콘 파일

    @Published private(set) var rows: [DeviceRow] = []
    @Published private(set) var chromeConnected = false
    @Published private(set) var meterGranted = false
    @Published var failedTone: String?        // 테스트음을 내지 못한 기기 uid

    init() {
        enabled = defaults.object(forKey: "enabled") as? Bool ?? true
        pausedUntil = defaults.object(forKey: "pausedUntil") as? Date
        setupDone = defaults.bool(forKey: "setupDone")
        allDevices = defaults.bool(forKey: "allDevices")
        devices = defaults.dictionary(forKey: "devices") as? [String: String] ?? [:]
        rules = defaults.dictionary(forKey: "rules") as? [String: Double] ?? [:]
        apps = defaults.dictionary(forKey: "apps") as? [String: String] ?? [Switcher.chrome: "Google Chrome"]
        sensitivity = Sensitivity(main: defaults.object(forKey: "sensitivity") as? Double ?? Sensitivity.base,
                                  apps: defaults.dictionary(forKey: "sensitivities") as? [String: Double] ?? [:])
        noticeColored = defaults.object(forKey: "noticeColored") as? Bool ?? true
        noticeColor = defaults.string(forKey: "noticeColor").flatMap(RGB.init)?.hex ?? RGB.base
        logToFile = defaults.bool(forKey: "logToFile")
        logFolder = defaults.string(forKey: "logFolder") ?? Log.defaultFolder.path
        logLimit = defaults.object(forKey: "logLimit") as? Int ?? 5
        icon = defaults.string(forKey: "icon")
        queueEnd = defaults.string(forKey: "queueEnd").flatMap(QueueEnd.init) ?? .restart
        page = defaults.string(forKey: "page").flatMap(Page.init) ?? .playback
        // 1.0에서 무시하도록 고른 앱을 옮긴다.
        if let old = defaults.dictionary(forKey: "ignored") as? [String: String] {
            for (id, name) in old { rules[id] = Self.ignore; apps[id] = name }
            defaults.set(rules, forKey: "rules")
            defaults.set(apps, forKey: "apps")
            defaults.removeObject(forKey: "ignored")
        }
        if !setupDone, !allDevices, devices.isEmpty, let output = Audio.currentOutput() {
            devices = [output.uid: output.name]
        }
    }

    /// 원격 데스크톱은 짧은 경고음이 잦아 기본값을 길게 둔다.
    func delay(_ id: String) -> Double { rules[id] ?? (id == "com.microsoft.rdc.macos" ? 3 : 1) }

    /// 지금 자동 전환 상태. 정한 시각이 지났으면 잠시 끄기를 끝낸다.
    func power(at now: Date) -> Power {
        let power = Power(enabled: enabled, pausedUntil: pausedUntil, now: now)
        if pausedUntil != nil, power.isOn {
            pausedUntil = nil
            Log.shared.add("잠시 끄기 끝")
        }
        return power
    }

    /// 화면에 보일 상태. power(at:)과 달리 아무것도 바꾸지 않는다.
    var shownPower: Power { Power(enabled: enabled, pausedUntil: pausedUntil, now: Date()) }

    func pause(minutes: Double) {
        guard enabled else { return }
        let end = Date().addingTimeInterval(minutes * 60)
        pausedUntil = end
        Log.shared.add("잠시 끄기 시작 (\(Power.clock(end))까지)")
    }

    /// 앱이 스스로 다시 켜질 때, 멈춰 둔 까닭을 새로 켜진 앱에 넘긴다. 2분이 지났으면 쓰지 않는다.
    func keepHold(_ reason: Hold.Reason?) {
        defaults.set(reason.map { ["why": $0.rawValue, "at": Date()] as [String: Any] }, forKey: "keptHold")
    }

    func takeHold() -> Hold.Reason? {
        defer { defaults.removeObject(forKey: "keptHold") }
        guard let kept = defaults.dictionary(forKey: "keptHold"), let at = kept["at"] as? Date, abs(at.timeIntervalSinceNow) < 120 else { return nil }
        return (kept["why"] as? String).flatMap(Hold.Reason.init)
    }

    /// 마지막으로 소리 측정이 허용됐던 빌드. 지금 빌드와 다르면 업데이트하면서 권한이 풀린 것이다.
    var grantedBuild: String? {
        get { defaults.string(forKey: "grantedBuild") }
        set { if grantedBuild != newValue { defaults.set(newValue, forKey: "grantedBuild") } }
    }
    var lostByUpdate: Bool { !meterGranted && grantedBuild != nil && grantedBuild != AppDelegate.build }

    /// 직접 켜거나 끈 것을 알린다.
    var onSwitch: (() -> Void)?

    /// 확장에게 이미 다시 읽으라고 한 버전.
    var askedExtension: String? {
        get { defaults.string(forKey: "askedExtension") }
        set { defaults.set(newValue, forKey: "askedExtension") }
    }

    /// 직접 켜거나 끄면 잠시 끄기도 끝난다.
    func setEnabled(_ on: Bool) {
        if pausedUntil != nil {
            pausedUntil = nil
            Log.shared.add("잠시 끄기를 직접 끝냄")
        }
        enabled = on
        onSwitch?()
    }

    func chooseIcon(_ file: String) {
        icon = file
        AppIcon.apply(file)
    }

    var hasDevice: Bool { allDevices || !devices.isEmpty }
    func isChosen(_ uid: String) -> Bool { allDevices || devices[uid] != nil }
    func choose(_ row: DeviceRow, _ on: Bool) { devices[row.id] = on ? row.name : nil }
    func playTone(_ row: DeviceRow) { failedTone = TestTone.play(on: row.id) ? nil : row.id }

    /// 앱의 규칙을 바꾸고 기록한다.
    func setRule(_ id: String, _ seconds: Double) {
        guard delay(id) != seconds else { return }
        rules[id] = seconds
        let label = Self.delays.first { $0.0 == seconds }?.1 ?? "\(seconds)초"
        Log.shared.add("앱별 소리 규칙: \(apps[id] ?? id) \(label)")
    }

    func applyLog() {
        Log.shared.configure(folder: logToFile ? URL(fileURLWithPath: logFolder) : nil, limit: logLimit * 1_000_000)
    }

    func allows(_ output: OutputDevice?) -> Bool {
        allDevices || output.map { devices[$0.uid] != nil } == true
    }

    func refresh(chromeConnected: Bool) {
        if self.chromeConnected != chromeConnected { self.chromeConnected = chromeConnected }
        MeterPermission.refresh()
        let granted = MeterPermission.isGranted
        if meterGranted != granted { meterGranted = granted }
        if granted { grantedBuild = AppDelegate.build }

        let current = Audio.currentOutput()?.uid
        var found = Audio.outputDevices().sorted { ($0.name, $0.uid) < ($1.name, $1.uid) }
        let connected = Set(found.map(\.uid))
        for (uid, name) in devices.sorted(by: { $0.value < $1.value }) where !connected.contains(uid) && uid != OutputDevice.wiredUID {
            found.append(OutputDevice(uid: uid, name: name, kind: .other))
        }
        #if arch(arm64)
        if !connected.contains(OutputDevice.wiredUID) {
            found.append(OutputDevice(uid: OutputDevice.wiredUID, name: "유선 이어폰", kind: .wired))
        }
        #endif
        let counts = Dictionary(grouping: found, by: \.name).mapValues(\.count)
        var index: [String: Int] = [:]
        let rows = found.map { d -> DeviceRow in
            index[d.name, default: 0] += 1
            let label = counts[d.name]! > 1 ? "\(d.name) (\(index[d.name]!))" : d.name
            return DeviceRow(id: d.uid, name: d.name, label: label, kind: d.kind,
                             connected: connected.contains(d.uid), current: d.uid == current)
        }
        if rows != self.rows { self.rows = rows }
    }
}

/// 맥의 출력 설정은 그대로 두고 고른 기기로만 짧은 소리를 낸다. 예시 듣기는 같은 소리를 기준 크기에 맞춰 낸다.
enum TestTone {
    private static var playing: NSSound?

    static let length = 1.8

    static func play(on uid: String, peak: Float? = nil) -> Bool {
        playing?.stop()
        guard let sound = NSSound(data: wav(peak: peak)) else { return false }
        sound.playbackDeviceIdentifier = uid
        playing = sound
        return sound.play()
    }

    /// peak: 가장 큰 순간의 크기. 정하지 않으면 듣기 편한 크기로 만든다.
    static func wav(peak: Float? = nil) -> Data {
        let top = bell.map(abs).max() ?? 1
        let scale = peak.map { $0 / top } ?? 0.14
        // 아주 작은 소리도 정확하도록 실수로 담는다.
        func number<T: FixedWidthInteger>(_ n: T) -> Data { withUnsafeBytes(of: n.littleEndian) { Data($0) } }
        let samples = bell.reduce(into: Data(capacity: bell.count * 4)) { $0 += number(($1 * scale).bitPattern) }
        var data = Data("RIFF".utf8) + number(UInt32(36 + samples.count)) + Data("WAVEfmt ".utf8)
        data += number(UInt32(16)) + number(UInt16(3)) + number(UInt16(1))
        data += number(UInt32(rate)) + number(UInt32(rate * 4)) + number(UInt16(4)) + number(UInt16(32))
        data += Data("data".utf8) + number(UInt32(samples.count))
        return data + samples
    }

    /// 만든 소리에서 가장 큰 값. 시험에 쓴다.
    static func peak(of wav: Data) -> Float {
        let samples = wav.dropFirst(44)
        return stride(from: samples.startIndex, to: samples.endIndex, by: 4).reduce(0) { top, i in
            let bits = samples[i..<i + 4].reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            return max(top, abs(Float(bitPattern: bits)))
        }
    }

    private static let rate = 44100.0
    private static let bell: [Float] = {
        // 작은 종을 두 번 친 소리. 배음이 정수배가 아니고 높은 배음일수록 빨리 사라져야 종처럼 들린다.
        let strikes: [(at: Double, pitch: Double)] = [(0, 1046.5), (0.18, 1568.0)]
        let partials: [(ratio: Double, level: Double, decay: Double)] = [
            (1, 1, 0.5), (2.76, 0.35, 0.22), (5.4, 0.15, 0.1), (8.93, 0.06, 0.05),
        ]
        var samples: [Float] = []
        for i in 0..<Int(rate * length) {
            let t = Double(i) / rate
            var value = 0.0
            for strike in strikes where t >= strike.at {
                let d = t - strike.at
                let attack = min(1, d / 0.002)
                for p in partials {
                    let phase = 2 * Double.pi * strike.pitch * p.ratio * d
                    value += p.level * attack * exp(-d / p.decay) * sin(phase)
                }
            }
            let fade = min(1, (length - t) / 0.05)
            samples.append(Float(value * fade))
        }
        return samples
    }()
}
