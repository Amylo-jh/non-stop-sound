import AppKit
import ServiceManagement
import SwiftUI

if Bridge.isRelay { Bridge.relay() }
if CommandLine.arguments.contains("--self-test") {
    let passed = [Switcher.selfTest(), Log.selfTest(), Power.selfTest(), StatusFacts.selfTest(),
                  Reading.selfTest(), SoundLog.selfTest(), Activity.selfTest(), SoundOrder.selfTest(),
                  AppIcon.selfTest(), Hold.selfTest(), Sensitivity.selfTest(), Preview.selfTest(), Notice.selfTest(), ExtensionUpdate.selfTest(),
                  ReleaseCheck.selfTest(), LaunchNotice.selfTest(), Place.selfTest(), UpdateSchedule.selfTest(), Updater.selfTest(), Installer.selfTest(), AboutInfo.selfTest()]
    exit(passed.contains(false) ? 1 : 0)
}
if CommandLine.arguments.contains("--icons") { AppIcon.all.forEach { print($0.file) }; exit(0) }      // build.sh가 쓴다
if let i = CommandLine.arguments.firstIndex(of: "--finish-update") { exit(Installer.finish(Array(CommandLine.arguments[(i + 1)...]))) }
if CommandLine.arguments.contains("--permission") { exit(MeterPermission.ask().rawValue) }
if CommandLine.arguments.contains("--list") {
    for d in Audio.outputDevices() { print("출력 기기:", d.name, d.kind.rawValue, d == Audio.currentOutput() ? "(현재)" : "") }
    for s in Set(Audio.runningSources().values) { print("출력을 열어 둔 앱:", s.name, s.id) }
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private static let musicAppID = "com.google.Chrome.app.cinhimbnkkaeohfgghhklpknlkffjgod"

    let settings = Settings()
    let updater = Updater()
    private let bridge = Bridge()
    private let listener = Listener()
    private var switcher = Switcher()
    private var hold = Hold()
    private var gate = SoundGate()
    private var preview: Preview?
    private var previewLevel = Sensitivity.base
    private var previewID: String?
    private var loggedSensitivity = Sensitivity()
    private var changingSensitivity: (value: Sensitivity, at: Date)?
    private var heldAt = Date.distantPast               // 메뉴 막대에 글자를 보이기 시작한 때
    private var output: String?                         // 마지막으로 본 출력 기기 uid
    private var update = ExtensionUpdate.current
    private var installedExtension: String?
    private var soundLog = SoundLog()
    private var limiter = LineLimiter()
    private var readings: [Reading] = []

    private var window: NSWindow!
    private(set) lazy var guideWindow = TextWindow(title: "사용법", size: NSSize(width: 520, height: 460), font: .systemFont(ofSize: 13))
    private(set) lazy var logWindow = TextWindow(title: "로그", size: NSSize(width: 640, height: 420),
                                                 font: .monospacedSystemFont(ofSize: 11, weight: .regular),
                                                 button: "내보내기…") { [weak self] in self?.exportLog() }
    private(set) lazy var aboutWindow: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: AboutView(settings: settings, updater: updater, app: self)))
        window.title = "Non-Stop Sound 정보"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        return window
    }()
    let model = ViewModel()
    private var item: NSStatusItem!
    private var timer: Timer?
    private var activity: NSObjectProtocol?

    private var wasActive = false
    private var pauseUntil = Date.distantPast
    private var openedMusic = false
    private var refreshedAt = Date.distantPast
    private(set) var stateText = ""
    private(set) var activityNow = Activity.setup
    private var barNow = ""
    private var deaf = false
    private let notice = NoticePlayer()
    private var flash: (icon: String, title: String, since: Date)?      // 멈춰 두기와 상관없이 잠깐 보이는 알림
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    /// 만든 때(UTC+9). "20261228_0204"
    static let build = Bundle.main.object(forInfoDictionaryKey: "NSSBuild") as? String ?? "?"
    /// 지금 소리가 나는 앱들. 소리를 확인하지 않는 동안에는 nil이다.
    private(set) var sounding: [SoundingApp]?
    private var lastLog = ""
    private var noted: [String: String] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard Place.isReady else { return Place.askToMove() }
        let view = NSHostingController(rootView: MainView(settings: settings, updater: updater, model: model, app: self))
        view.sizingOptions = [.minSize]
        window = NSWindow(contentViewController: view)
        window.title = "Non-Stop Sound"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 760, height: 560))
        window.center()
        window.setFrameAutosaveName("main")
        window.isReleasedWhenClosed = false
        window.delegate = self
        let atLogin = LaunchNotice.atLogin
        AppIcon.apply(settings.icon)
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.mainMenu = makeMainMenu()

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = LiveMenu { [weak self] in self?.statusItems() ?? [] }
        Log.shared.onAdd = { [weak self] in self?.logWindow.append($0, dropping: $1) }
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "소리 감지")
        // 확인용: --log-to 경로. 설정을 바꾸지 않고 로그를 다른 파일에도 적는다.
        if let i = CommandLine.arguments.firstIndex(of: "--log-to"), i + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[i + 1]
            FileManager.default.createFile(atPath: path, contents: nil)
            Log.shared.copy = FileHandle(forWritingAtPath: path)
        }
        Log.shared.add("앱 시작 \(Self.version)")
        settings.applyLog()
        loggedSensitivity = settings.sensitivity
        settings.onNotice = { [weak self] in self?.showBar() }
        settings.onSwitch = { [weak self] in self?.release("자동 전환을 껐다 켬") }
        settings.onQueueEnd = { [weak self] in self?.queueEndChanged() }
        if ExtensionUpdate.install() { Log.shared.add("크롬 확장 프로그램 폴더를 새로 넣음: \(ExtensionUpdate.installedVersion() ?? "?")") }
        bridge.start()
        updater.onFound = { [weak self] in self?.flash = ("arrow.down.circle.fill", "새 버전 \($0)", Date()); self?.showBar() }
        updater.start()
        updater.onReady = { [weak self] in self?.replaceSelf(with: $0) }
        if let reason = settings.takeHold() { hold.restore(reason); Log.shared.add("음악을 멈춰 둔 채로 이어감: " + reason.why) }
        // 업데이트를 맡은 쪽이 이것을 보고 쓰던 앱을 지운다. 켜지자마자 죽지 않는지 보려고 조금 뒤에 알린다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { try? Self.version.write(to: UpdateFiles.started, atomically: true, encoding: .utf8) }
        let t = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
        if !settings.setupDone { openSettings() }
        else if LaunchNotice.shouldOpen(setupDone: true, granted: MeterPermission.isGranted, atLogin: atLogin) { openSettings(.status) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return true
    }

    // MARK: 자동 전환

    private func tick() {
        defer { refreshModel() }
        if Date().timeIntervalSince(refreshedAt) > 1 {
            refreshedAt = Date()
            settings.refresh(chromeConnected: bridge.music != nil)
            bridge.installHost()
            updater.tick(quiet: canRestartQuietly)
            note("chrome", "크롬 확장 프로그램 " + (settings.chromeConnected ? "연결됨" : "연결 안 됨"))
            note("meter", "소리 측정 권한: " + MeterPermission.current.text)
            for (key, skipped) in limiter.expired(now: Date()) { Log.shared.add("\(key): 1분 동안 비슷한 기록 \(skipped)줄을 줄였습니다") }
            note("output", "출력 기기: " + (Audio.currentOutput()?.name ?? "없음"))
        }
        let output = Audio.currentOutput()
        watchOutput(output)
        checkExtension()
        noteSensitivity()
        stepPreview()
        guard settings.setupDone else { return idle(.setup) }
        switch settings.power(at: Date()) {
        case .on: break
        case .off: return idle(.off)
        case .paused(let end): return idle(.paused(end))
        }
        guard settings.allows(output) else { return idle(.waitingDevice(output?.name)) }
        guard let music = bridge.music else {
            wasActive = false
            sounding = nil
            quiet()
            bridge.send("none")
            return setState(.waitingChrome)
        }
        if !wasActive {
            wasActive = true
            switcher.start(playing: !music.paused)
            Log.shared.add("자동 전환 시작: 음악 \(music.paused ? "멈춰 있음" : "재생 중")")
        }
        note("music", "음악 탭: " + (!music.open ? "열려 있지 않음" : !music.hasSong ? "고른 곡 없음"
            : music.blocked ? "크롬이 자동 재생을 막음" : music.paused ? "멈춤" : "재생 중"), limited: "음악 탭")

        // 예전 확장은 멈춘 까닭을 알려 주지 않으므로 전처럼 계속 틀기만 한다.
        let restarts = hold.restarts
        let step = music.version == nil ? .go : changeHold(leaving: "YouTube Music에서 재생함") {
            $0.update(paused: music.paused, stop: music.why, wanted: switcher.musicShouldPlay, at: bridge.stateAt,
                      atEnd: settings.queueEnd, finished: music.finished ?? false, blocked: music.blocked)
        }
        if hold.restarts > restarts { Log.shared.add("플레이리스트 끝: 다시 재생합니다" + (hold.tried > 1 ? " (잠깐만 나오고 또 끝나 \(hold.tried)번째)" : "")) }
        if let from = music.restarted { note("restart", from == "first" ? "첫 곡부터 다시 재생함" : "첫 곡을 찾지 못했거나 시작되지 않아 마지막 곡을 다시 재생함") }
        else { noted["restart"] = nil }

        // 크롬 소리는 탭을 구분할 수 있는 확장이 알려 준다.
        let running = Audio.runningSources().filter { !Self.isChrome($0.value.id) }
        for s in running.values where settings.apps[s.id] != s.name { settings.apps[s.id] = s.name }
        readings = gate.apply(listener.measure(running), settings.sensitivity, now: Date())
        if music.others { readings.append(Reading(id: Switcher.chrome, name: "Google Chrome", measure: .tab)) }
        let now = Date()
        for line in soundLog.update(readings, rule: rule, now: now) { Log.shared.add(line) }

        let heard = readings.filter(\.isLoud)
        let names = heard.filter { settings.delay($0.id) >= 0 }      // 무시하는 앱은 메뉴에만 보인다
        let audible = Dictionary(uniqueKeysWithValues: names.map { ($0.id, settings.delay($0.id)) })
        let before = switcher
        var play = switcher.update(audible: audible, now: now)
        if step == .hold {
            // 멈춰 둔 음악은 다른 소리와 상관없이 그대로다.
        } else if before.musicShouldPlay && !play {
            decide("음악 멈춤: " + soundLog.reason(switcher.blockers, rule: rule))
        } else if !before.musicShouldPlay && play {
            let who = before.blockers.sorted().map { settings.apps[$0] ?? $0 }.joined(separator: ", ")
            decide("음악 재생: \(who.isEmpty ? "다른 소리가" : "\(who) 소리가 그치고") \(SoundLog.seconds(before.resumeDelay)) 동안 \(who.isEmpty ? "없음" : "조용함")")
        }
        let (order, excused) = switcher.order(paused: music.paused, now: now)
        play = switcher.musicShouldPlay
        if !excused.isEmpty {
            let who = excused.sorted().map { settings.apps[$0] ?? $0 }.joined(separator: ", ")
            decide("직접 재생 감지: \(who) 소리가 나도 음악을 계속 재생합니다. 5초 넘게 조용해지면 평소 규칙으로 돌아갑니다")
        }
        note("order", "음악 탭에 지시: " + (preview?.silences == true && step != .hold ? "멈춤 (예시 듣기)" : step == .hold ? "없음 (멈춰 둠)" : step == .wait ? "없음 (멈춘 까닭을 확인하는 중)" : order == .play ? "재생" : order == .pause ? "멈춤" : "없음 (직접 트는지 지켜봄)"), limited: "음악 탭에 지시")
        sounding = heard.map { SoundingApp(id: $0.id, name: $0.name, blocking: !play && switcher.blockers.contains($0.id)) }
            .sorted { $0.name < $1.name }
        if let reason = hold.reason {
            bridge.send("none")
            return setState(.held(reason), listening: true)
        }
        if preview?.silences == true {
            bridge.send("pause", hurry: true)
            return setState(.playing(music.title), listening: true)
        }
        guard play else {
            bridge.send(order.rawValue)
            let list = names.map(\.name).sorted()
            return setState(list.isEmpty ? .resuming : .holding(list), listening: true)
        }
        if step == .wait { bridge.send("none", hurry: hold.checking) }
        else { bridge.send("play", start: music.paused) }
        if !music.open {
            if !openedMusic { openedMusic = true; openMusic() }
            setState(.openMusic, listening: true)
        } else if !music.hasSong {
            setState(.pickSong, listening: true)
        } else if music.blocked {
            setState(.blocked, listening: true)
        } else {
            setState(.playing(music.title), listening: true)
        }
    }

    // MARK: 예시 듣기

    /// 재생하지 못했을 때 settings.failedTone에 적는 이름. 앱의 예시에는 뒤에 앱 id를 붙인다.
    static let previewTone = "preview:"

    /// 지금 기준과 같은 크기의 소리를 들려준다. 음악이 나오고 있으면 잠깐 멈춘다.
    func playPreview(_ id: String?) {
        previewID = id
        previewLevel = id.map(settings.sensitivity.level) ?? settings.sensitivity.main
        let playing = bridge.music.map { !$0.paused } ?? false
        preview = Preview(musicPlaying: playing || preview?.musicWasPlaying == true, now: Date())
        tick()
    }

    private func stepPreview() {
        guard var p = preview else { return }
        if p.step(musicPaused: bridge.music?.paused ?? true, length: TestTone.length + 0.3, now: Date()) {
            let output = Audio.currentOutput()
            let ok = output.map { TestTone.play(on: $0.uid, peak: Sensitivity.peak(previewLevel)) } ?? false
            settings.failedTone = ok ? nil : Self.previewTone + (previewID ?? "")
            Log.shared.add("예시 듣기: \(Sensitivity.text(previewLevel))" + (ok ? "" : ", 재생하지 못함") + (p.musicWasPlaying ? " (음악을 잠깐 멈춤)" : ""))
        }
        preview = p.isDone ? nil : p
    }

    /// 슬라이더를 움직이는 동안에는 적지 않고, 1초 동안 그대로면 한 번 적는다.
    private func noteSensitivity() {
        let now = settings.sensitivity
        guard now != loggedSensitivity else { changingSensitivity = nil; return }
        guard let changing = changingSensitivity, changing.value == now else { changingSensitivity = (now, Date()); return }
        guard Date().timeIntervalSince(changing.at) >= 1 else { return }
        now.changes(from: loggedSensitivity, names: settings.apps).forEach(Log.shared.add)
        loggedSensitivity = now
        changingSensitivity = nil
    }

    // MARK: 멈춰 두기

    /// 멈춰 두기가 시작되거나 끝나면 기록하고, 시작할 때 메뉴 막대에 잠깐 알린다.
    @discardableResult
    private func changeHold<T>(leaving why: String, _ change: (inout Hold) -> T) -> T {
        let before = hold.reason
        let result = change(&hold)
        if let reason = hold.reason, reason != before {
            heldAt = Date()
            flash = nil
            Log.shared.add("음악을 멈춰 둠: " + reason.why)
        } else if before != nil, hold.reason == nil {
            Log.shared.add("음악 멈춰 두기 끝: " + why)
        }
        return result
    }

    private func release(_ why: String) { changeHold(leaving: why) { $0.release() } }

    /// 메뉴나 재생 화면에서 음악을 다시 튼다.
    func replay() {
        release("음악 다시 재생을 고름")
        _ = switcher.takeOver(now: Date())
        if bridge.music?.open == false { openMusic() }
        tick()
    }

    /// 끝나서 멈춰 둔 동안 다시 재생하기로 바꾸면 바로 적용한다. 다른 소리가 나고 있으면 그친 뒤에 튼다.
    private func queueEndChanged() {
        Log.shared.add("\(QueueEnd.label): \(settings.queueEnd.title)")
        if settings.queueEnd == .restart, hold.reason == .ended { release("플레이리스트가 끝나면 다시 재생하기로 바꿈") }
    }

    private func watchOutput(_ now: OutputDevice?) {
        defer { output = now?.uid }
        guard output != nil, output != now?.uid else { return }
        changeHold(leaving: "출력 기기가 바뀌면서 멈춘 것이었음") { $0.outputChanged(at: Date()) }
    }

    /// 설치된 폴더의 확장이 더 새것이면 다시 읽게 한다. 같은 버전으로는 한 번만 지시한다.
    private func checkExtension() {
        guard let music = bridge.music else { installedExtension = nil; update = .current; return }
        if installedExtension == nil { installedExtension = ExtensionUpdate.installedVersion() ?? "" }
        update = ExtensionUpdate.check(running: music.version, installed: installedExtension, asked: settings.askedExtension)
        note("extension", "크롬 확장 프로그램 버전: " + (music.version ?? "1.5 이하") + (update == .manual ? " (크롬에서 새로고침 필요)" : ""))
        guard update == .ask else { return }
        settings.askedExtension = installedExtension
        Log.shared.add("크롬 확장 프로그램에 새 버전을 다시 읽으라고 함")
        bridge.reloadExtension()
    }

    /// 쉬는 상태로 들어갈 때 한 번 음악을 멈추고, 그 뒤로는 사용자가 직접 틀어도 건드리지 않는다.
    private func idle(_ activity: Activity) {
        if wasActive { pauseUntil = Date().addingTimeInterval(2) }
        wasActive = false
        hold.idle()
        // 쉬는 동안에도 YouTube Music에서 직접 틀면 멈춰 두기가 끝난다.
        if hold.reason != nil, let music = bridge.music, !music.paused { changeHold(leaving: "YouTube Music에서 재생함") { $0.played() } }
        sounding = nil
        quiet()
        if preview?.silences == true { bridge.send("pause", hurry: true) }
        else if preview?.resumes == true { bridge.send("play", start: true) }
        else { bridge.send(Date() < pauseUntil ? "pause" : "none") }
        setState(activity)
    }

    /// 소리 확인을 쉰다. 열어 둔 출력과 나던 소리도 기록에서 마무리한다.
    private func quiet() {
        listener.stop()
        soundLog = SoundLog()
        guard !readings.isEmpty else { return }
        readings = []
        noted["order"] = nil
        noted["music"] = nil
        Log.shared.add("소리 확인을 쉽니다")
    }

    private func rule(_ id: String) -> String {
        let seconds = settings.delay(id)
        let time = Settings.delays.first { $0.0 == seconds }?.1 ?? "\(seconds)초 이상"
        // 크롬 탭과 무시하는 앱에는 크기 기준이 없다.
        return id == Switcher.chrome || seconds < 0 ? time : time + ", \(Sensitivity.text(settings.sensitivity.level(id))) 이상"
    }

    private func decide(_ line: String) {
        if limiter.allow("음악 전환", now: Date()) { Log.shared.add(line) }
    }

    private static func isChrome(_ id: String) -> Bool {
        id == Switcher.chrome || id.hasPrefix("com.google.Chrome.app.") || id.hasPrefix("com.google.Chrome.helper")
    }

    /// listening: 앱 소리를 확인하는 중인지. 그때 권한이 없으면 어떤 상태에서든 함께 알린다.
    private func setState(_ activity: Activity, listening: Bool = false) {
        activityNow = activity
        deaf = listening && !settings.meterGranted
        let text = activity.text + (deaf ? " · 다른 앱 소리는 감지 못 함" : "")
        stateText = text
        showBar()
        // 곡 제목은 기록하지 않는다. 음악을 멈추고 튼 까닭은 decide()가 따로 남긴다.
        let line: String
        switch activity {
        case .playing, .holding, .resuming, .held: line = ""
        default: line = activity.text
        }
        if line != lastLog { lastLog = line; if !line.isEmpty { Log.shared.add(line) } }
    }

    /// 메뉴 막대의 그림과 글자를 지금 상태에 맞춘다. 바뀐 것이 없으면 그대로 둔다.
    private func showBar() {
        guard let button = item?.button else { return }
        if button.toolTip != stateText {
            button.toolTip = stateText
            button.setAccessibilityLabel(stateText)
        }
        var (icon, title) = activityNow.bar(deaf: deaf, heldFor: Date().timeIntervalSince(heldAt))
        var since = heldAt
        if title.isEmpty, let flash, Date().timeIntervalSince(flash.since) < Notice.length { (icon, title, since) = flash }
        let color = title.isEmpty || !settings.noticeColored ? nil : RGB(settings.noticeColor)
        let look = title.isEmpty ? icon : "\(icon) \(title) \(color?.hex ?? "") \(since.timeIntervalSince1970)"
        guard barNow != look else { return }
        barNow = look
        notice.stop()
        if let color {
            let steady = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            notice.show(on: button, icon: icon, title: title, color: color, notice: Notice(since: since, steady: steady)) { [weak self] in self?.showBar() }
            return
        }
        // 시스템이 메뉴 막대에 맞춰 색을 입히는 그림으로 되돌린다.
        let image = NSImage(systemSymbolName: icon, accessibilityDescription: stateText)
        image?.isTemplate = true
        button.image = image
        button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        button.title = title
    }

    /// 음악은 그대로 두고 메뉴 막대 알림만 보여 준다.
    func previewNotice() {
        flash = (Activity.held(.owner).icon, Hold.Reason.owner.title, Date())
        showBar()
    }

    /// 값이 바뀐 때에만 기록한다.
    private func note(_ key: String, _ line: String, limited: String? = nil) {
        guard noted[key] != line else { return }
        noted[key] = line
        if let limited, !limiter.allow(limited, now: Date()) { return }
        Log.shared.add(line)
    }

    // MARK: 창

    /// 설정 창이 열려 있는 동안에만 화면 위쪽에 앱 메뉴를 보인다.
    func openSettings(_ page: Page? = nil) {
        if let page { settings.page = page }
        settings.refresh(chromeConnected: bridge.music != nil)
        model.pointerOverSounds = false
        if !window.isVisible { model.showDetails = false }
        refreshModel(opening: true)
        NSApp.setActivationPolicy(.regular)
        // 정책이 바뀐 다음 차례에 활성화해야 위쪽 메뉴가 비어 보이지 않는다.
        DispatchQueue.main.async { [self] in
            AppIcon.apply(settings.icon)       // Dock에 새로 나타날 때 기본 아이콘으로 돌아가지 않게 한다
            NSApp.activate(ignoringOtherApps: true)
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        }
        // 막 켜졌을 때는 활성화가 무시되기도 한다. 그러면 위쪽 메뉴가 바뀌지 않으므로 한 번만 더 한다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
            guard window.isVisible, NSWorkspace.shared.menuBarOwningApplication != .current else { return }
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        DispatchQueue.main.async { [self] in
            if !window.isVisible && !window.isMiniaturized { NSApp.setActivationPolicy(.accessory) }
        }
    }

    /// 창에 보이는 값을 채운다. 바뀐 것만 바꿔 화면을 괜히 다시 그리지 않는다.
    private func refreshModel(opening: Bool = false) {
        guard opening || window.isVisible else { return }
        func set<T: Equatable>(_ path: ReferenceWritableKeyPath<ViewModel, T>, _ value: T) {
            if model[keyPath: path] != value { model[keyPath: path] = value }
        }
        let output = Audio.currentOutput(), music = bridge.music
        let facts = StatusFacts(connected: music != nil, outdated: update == .manual, open: music?.open ?? false, hasSong: music?.hasSong ?? false,
                                blocked: music?.blocked ?? false, granted: MeterPermission.isGranted, output: output?.name,
                                chosen: settings.allows(output), setupDone: settings.setupDone,
                                power: settings.shownPower, needsRestart: MeterPermission.needsRestart,
                                updated: settings.lostByUpdate, hasChrome: music != nil || Place.hasChrome, readings: readings)
        set(\.lines, facts.lines)
        set(\.needsAttention, facts.needsAttention)
        set(\.activity, activityNow)
        set(\.listening, sounding != nil)
        set(\.deaf, sounding != nil && !settings.meterGranted)
        set(\.login, SMAppService.mainApp.status == .enabled)

        set(\.needsRestart, MeterPermission.needsRestart)
        let measured = Dictionary(uniqueKeysWithValues: readings.map { ($0.id, $0) })
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let blocking = Set((sounding ?? []).filter(\.blocking).map(\.id))
        set(\.rows, Dictionary(uniqueKeysWithValues: settings.apps.map {
            ($0.key, SoundRow(id: $0.key, name: $0.value, reading: measured[$0.key], blocking: blocking.contains($0.key),
                              // 번들이 없는 시스템 프로세스는 켜져 있는지 알 수 없다.
                              running: running.contains($0.key) || !$0.key.contains(".")))
        }))
        // 슬라이더를 끄는 동안에도 줄이 움직이지 않게 한다.
        let frozen = !opening && (model.pointerOverSounds || NSEvent.pressedMouseButtons != 0)
        var order = opening ? SoundOrder() : model.order
        order.update(sounding: Set((sounding ?? []).map(\.id)), names: settings.apps, frozen: frozen)
        set(\.order, order)
        var details = opening ? SoundOrder() : model.details
        details.update(sounding: Set(measured.keys), names: settings.apps, frozen: frozen)
        set(\.details, details)
    }

    // MARK: 메뉴와 화면이 함께 쓰는 동작

    func finishSetup() {
        settings.setupDone = true
        settings.page = .playback
        tick()
    }

    func perform(_ fix: StatusFix) {
        switch fix {
        case .chrome: openLink(Place.chromePage)
        case .privacy: openPrivacy()
        case .restart: restart()
        case .music: openMusic()
        case .devices: settings.page = .devices
        case .playback: settings.page = .playback
        }
    }

    func quit() { NSApp.terminate(nil) }

    /// 앱을 끝내고 다시 켠다. 권한은 새로 켜진 앱에만 적용된다.
    func restart() {
        Log.shared.add("앱 다시 켜기")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        // 완전히 끝난 뒤에 켜야 새로 켜진다. 10초가 지나도 끝나지 않으면 그대로 둔다.
        process.arguments = ["-c", "for i in $(seq 100); do kill -0 \"$1\" 2>/dev/null || exec open \"$2\"; sleep 0.1; done",
                             "sh", String(getpid()), Bundle.main.bundlePath]
        do { try process.run() } catch { return Log.shared.add("다시 켜지 못함. 직접 종료하고 켜 주세요") }
        settings.keepHold(hold.reason)
        quit()
    }

    /// 저절로 업데이트해도 되는 때. 다른 소리를 듣는 중에 다시 켜면 권한이 풀려 음악이 겹쳐 나온다.
    private var canRestartQuietly: Bool {
        guard !window.isVisible, preview == nil else { return false }
        switch activityNow {
        case .setup, .holding, .resuming: return false
        default: return true
        }
    }

    private func replaceSelf(with update: PreparedUpdate) {
        guard Installer.hand(update) else { return updater.fail(update.version, "바꾸는 일을 시작하지 못했습니다.") }
        Log.shared.add("업데이트 설치: \(Self.version)에서 \(update.version)으로 바꾸고 다시 켭니다")
        settings.keepHold(hold.reason)
        quit()
    }

    func revealExtension() {
        NSWorkspace.shared.activateFileViewerSelecting([ExtensionUpdate.folder])
    }

    func openLogFolder() { NSWorkspace.shared.open(URL(fileURLWithPath: settings.logFolder)) }

    func chooseLogFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: settings.logFolder)
        panel.prompt = "선택"
        if panel.runModal() == .OK, let url = panel.url { settings.logFolder = url.path }
    }

    /// 크롬에 설치된 YouTube Music 앱을 열고, 없으면 크롬 탭으로 연다.
    func openMusic() {
        let workspace = NSWorkspace.shared
        if let app = workspace.urlForApplication(withBundleIdentifier: Self.musicAppID) {
            workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else if let chrome = workspace.urlForApplication(withBundleIdentifier: Switcher.chrome) {
            workspace.open([URL(string: "https://music.youtube.com/")!], withApplicationAt: chrome,
                           configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func openLink(_ url: URL) { NSWorkspace.shared.open(url) }

    func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
        refreshModel()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
