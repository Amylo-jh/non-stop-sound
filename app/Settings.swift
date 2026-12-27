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
    static let delays = [ignore, 1, 3, 5, 10]
    static func delayText(_ seconds: Double) -> String { seconds < 0 ? L("sounds.ignore") : L("sounds.at_least_seconds", ["count": Int(seconds)]) }

    static var pauses: [(minutes: Double, title: String, short: String)] { [(30, L("playback.pause_30"), L("playback.pause_30_short")), (60, L("playback.pause_60"), L("playback.pause_60_short"))] }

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

    /// 고른 언어. nil이면 macOS에서 정한 순서를 따른다.
    @Published var language: String? {
        didSet {
            defaults.set(language, forKey: "language")
            applyLanguage()
        }
    }
    var onLanguage: (() -> Void)?

    @Published var player: MusicApp {                 // 이어서 재생할 앱
        didSet { defaults.set(player.rawValue, forKey: "player"); MusicApp.current = player; if player != oldValue { onPlayer?() } }
    }
    var onPlayer: (() -> Void)?

    @Published var mic: MicRules {                    // 마이크를 쓰는 동안 음악을 멈출 앱
        didSet {
            defaults.set(mic.mode.rawValue, forKey: "micMode")
            defaults.set(mic.off.sorted(), forKey: "micOff")
            defaults.set(mic.added, forKey: "micAdded")
            defaults.set(mic.ignored, forKey: "micIgnored")
        }
    }
    @Published var micEnd: MicEnd { didSet { defaults.set(micEnd.rawValue, forKey: "micEnd") } }
    @Published var micDelay: Int { didSet { defaults.set(micDelay, forKey: "micDelay") } }            // 초
    static let micDelays = 1...60
    @Published var countdown: Bool { didSet { defaults.set(countdown, forKey: "countdown") } }        // 메뉴 막대에서 남은 초를 셀지

    @Published var hotkeyOn: Bool { didSet { defaults.set(hotkeyOn, forKey: "hotkeyOn"); onHotkey?() } }
    @Published var hotkey: Shortcut {
        didSet { defaults.set([Int(hotkey.code), Int(hotkey.modifiers)], forKey: "hotkey"); onHotkey?() }
    }
    var onHotkey: (() -> Void)?

    /// 첫 설정에서 보던 단계. 앱을 다시 켜도 이어진다.
    @Published var guideStep: Int { didSet { defaults.set(guideStep, forKey: "guideStep") } }
    @Published private(set) var guiding: Bool          // 첫 설정을 보이는 중인지

    @Published var page: Page { didSet { defaults.set(page.rawValue, forKey: "page") } }              // 마지막으로 본 화면

    @Published private(set) var icon: String? { didSet { defaults.set(icon, forKey: "icon") } }        // 고른 아이콘 파일

    @Published private(set) var rows: [DeviceRow] = []
    @Published private(set) var chromeConnected = false
    @Published private(set) var meterGranted = false
    @Published var failedTone: String?        // 테스트음을 내지 못한 기기 uid

    init() {
        let resumed = Self.resumeGuide(defaults)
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
        language = defaults.string(forKey: "language")
        player = defaults.string(forKey: "player").flatMap(MusicApp.init) ?? .youtube
        mic = MicRules(mode: defaults.string(forKey: "micMode").flatMap(MicMode.init) ?? .calls, off: Set(defaults.stringArray(forKey: "micOff") ?? []),
                       added: defaults.dictionary(forKey: "micAdded") as? [String: String] ?? [:],
                       ignored: defaults.dictionary(forKey: "micIgnored") as? [String: String] ?? [:])
        micEnd = defaults.string(forKey: "micEnd").flatMap(MicEnd.init) ?? .delay
        micDelay = min(60, max(1, defaults.object(forKey: "micDelay") as? Int ?? 3))
        countdown = defaults.object(forKey: "countdown") as? Bool ?? true
        hotkeyOn = defaults.bool(forKey: "hotkeyOn")
        let keys = defaults.array(forKey: "hotkey") as? [Int] ?? []
        let saved = keys.count == 2 ? Shortcut(code: UInt32(clamping: keys[0]), modifiers: UInt32(clamping: keys[1])) : .base
        hotkey = saved.isAllowed ? saved : .base
        guideStep = defaults.integer(forKey: "guideStep")
        guiding = resumed || !defaults.bool(forKey: "setupDone")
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
        Language.current = language.flatMap(Language.find) ?? .system
        MusicApp.current = player
    }

    private func applyLanguage() {
        Language.current = language.flatMap(Language.find) ?? .system
        // 저장 창처럼 macOS가 그리는 것도 다음에 켤 때 같은 언어로 보이게 한다.
        if let language { defaults.set([language], forKey: "AppleLanguages") } else { defaults.removeObject(forKey: "AppleLanguages") }
        onLanguage?()
    }

    /// 화면에서 고르는 값들. 첫 설정을 마쳤는지, 업데이트 기록, 마지막으로 본 화면은 들지 않는다.
    private static let choices = ["enabled", "pausedUntil", "allDevices", "devices", "rules", "apps", "sensitivity", "sensitivities", "noticeColored", "noticeColor",
                                  "logToFile", "logFolder", "logLimit", "queueEnd", "icon", "language", "AppleLanguages", "player", "micMode", "micOff", "micAdded",
                                  "micIgnored", "micEnd", "micDelay", "countdown", "hotkeyOn", "hotkey"]

    private static func saved(_ defaults: UserDefaults) -> [String: Any] {
        let own = Bundle.main.bundleIdentifier.flatMap(defaults.persistentDomain) ?? [:]
        return own.filter { choices.contains($0.key) }
    }
    private static func put(_ values: [String: Any], in defaults: UserDefaults) {
        for key in choices { defaults.set(values[key], forKey: key) }
    }

    /// 저장된 값을 화면과 앱에 다시 읽어 들인다.
    private func reload() {
        let new = Settings()
        (enabled, pausedUntil, allDevices, devices, rules) = (new.enabled, new.pausedUntil, new.allDevices, new.devices, new.rules)
        (apps, sensitivity) = (new.apps, new.sensitivity)
        (noticeColored, noticeColor, logToFile, logFolder, logLimit) = (new.noticeColored, new.noticeColor, new.logToFile, new.logFolder, new.logLimit)
        (queueEnd, player, mic, micEnd, micDelay) = (new.queueEnd, new.player, new.mic, new.micEnd, new.micDelay)
        (countdown, hotkeyOn, hotkey, icon) = (new.countdown, new.hotkeyOn, new.hotkey, new.icon)
        if language != new.language { language = new.language }
        AppIcon.apply(icon)
    }

    /// 모든 설정을 처음 값으로. 기기는 지금 소리가 나가는 것 하나만 고른다.
    func reset() {
        Self.put([:], in: defaults)
        reload()
        devices = Audio.currentOutput().map { [$0.uid: $0.name] } ?? [:]
        onSwitch?()
    }

    // MARK: 첫 설정

    /// 지금 값을 따로 적어 두고 첫 설정을 처음부터 보인다.
    func beginGuide() {
        defaults.set(Self.saved(defaults), forKey: "guideBackup")
        guideStep = 0
        guiding = true
    }

    /// keep: 끝까지 마쳐 고른 값을 쓴다. 아니면 열기 전의 값으로 되돌린다.
    func endGuide(keep: Bool) {
        let backup = defaults.dictionary(forKey: "guideBackup")
        for key in ["guideBackup", "guideResume", "guideStep"] { defaults.removeObject(forKey: key) }
        if !keep, let old = backup {
            Self.put(old, in: defaults)
            reload()
            Self.put(old, in: defaults)         // 읽어 들이면서 적힌 기본값을 지워 처음과 똑같게 한다
        }
        guiding = false
    }

    /// 첫 설정을 열기 전에 쓰던 단축키.
    var hotkeyBefore: Shortcut? {
        guard let old = defaults.dictionary(forKey: "guideBackup"), old["hotkeyOn"] as? Bool == true else { return nil }
        let keys = old["hotkey"] as? [Int] ?? []
        return keys.count == 2 ? Shortcut(code: UInt32(clamping: keys[0]), modifiers: UInt32(clamping: keys[1])) : .base
    }

    /// 권한 때문에 다시 켤 때, 보던 단계부터 잇게 한다.
    func keepGuide() { if guiding, setupDone { defaults.set(true, forKey: "guideResume") } }
    var resumesGuide: Bool { defaults.bool(forKey: "guideResume") }

    /// 첫 설정을 보다가 그냥 꺼졌으면 열기 전의 값으로 되돌린다. 다시 켜기를 눌러 이어지는 것이면 true.
    private static func resumeGuide(_ defaults: UserDefaults) -> Bool {
        guard let old = defaults.dictionary(forKey: "guideBackup") else { return false }
        let resumes = defaults.bool(forKey: "guideResume")
        defaults.removeObject(forKey: "guideResume")
        if !resumes {
            put(old, in: defaults)
            ["guideBackup", "guideStep"].forEach(defaults.removeObject)
        }
        return resumes
    }

    /// 원격 데스크톱은 짧은 경고음이 잦아 기본값을 길게 둔다.
    func delay(_ id: String) -> Double { rules[id] ?? (id == "com.microsoft.rdc.macos" ? 3 : 1) }

    /// 지금 자동 전환 상태. 정한 시각이 지났으면 잠시 끄기를 끝낸다.
    func power(at now: Date) -> Power {
        let power = Power(enabled: enabled, pausedUntil: pausedUntil, now: now)
        if pausedUntil != nil, power.isOn {
            pausedUntil = nil
            Log.shared.add(L("log.pause_end"))
        }
        return power
    }

    /// 화면에 보일 상태. power(at:)과 달리 아무것도 바꾸지 않는다.
    var shownPower: Power { Power(enabled: enabled, pausedUntil: pausedUntil, now: Date()) }

    func pause(minutes: Double) {
        guard enabled else { return }
        let end = Date().addingTimeInterval(minutes * 60)
        pausedUntil = end
        Log.shared.add(L("log.pause_start", ["time": Power.clock(end)]))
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
            Log.shared.add(L("log.pause_stopped"))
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
        Log.shared.add(L("log.rule", ["app": apps[id] ?? id, "rule": Self.delayText(seconds)]))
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
            found.append(OutputDevice(uid: OutputDevice.wiredUID, name: L("devices.wired"), kind: .wired))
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
