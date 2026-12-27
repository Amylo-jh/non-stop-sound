import AppKit
import SwiftUI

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

    private let defaults = UserDefaults.standard

    @Published private(set) var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled") } }
    @Published private(set) var pausedUntil: Date? { didSet { defaults.set(pausedUntil, forKey: "pausedUntil") } }
    @Published var setupDone: Bool { didSet { defaults.set(setupDone, forKey: "setupDone") } }
    @Published var allDevices: Bool { didSet { defaults.set(allDevices, forKey: "allDevices") } }
    @Published var devices: [String: String] { didSet { defaults.set(devices, forKey: "devices") } }   // uid -> 이름
    @Published var rules: [String: Double] { didSet { defaults.set(rules, forKey: "rules") } }         // 앱 id -> 초
    @Published var apps: [String: String] { didSet { defaults.set(apps, forKey: "apps") } }            // 소리를 낸 적 있는 앱

    @Published var logToFile: Bool { didSet { defaults.set(logToFile, forKey: "logToFile"); applyLog() } }
    @Published var logFolder: String { didSet { defaults.set(logFolder, forKey: "logFolder"); applyLog() } }
    @Published var logLimit: Int { didSet { defaults.set(logLimit, forKey: "logLimit"); applyLog() } }                // MB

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
        logToFile = defaults.bool(forKey: "logToFile")
        logFolder = defaults.string(forKey: "logFolder") ?? Log.defaultFolder.path
        logLimit = defaults.object(forKey: "logLimit") as? Int ?? 5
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

    func pause(minutes: Double) {
        guard enabled else { return }
        let end = Date().addingTimeInterval(minutes * 60)
        pausedUntil = end
        Log.shared.add("잠시 끄기 시작 (\(Power.clock(end))까지)")
    }

    /// 직접 켜거나 끄면 잠시 끄기도 끝난다.
    func setEnabled(_ on: Bool) {
        if pausedUntil != nil {
            pausedUntil = nil
            Log.shared.add("잠시 끄기를 직접 끝냄")
        }
        enabled = on
    }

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

/// 맥의 출력 설정은 그대로 두고 고른 기기로만 짧은 소리를 낸다.
enum TestTone {
    private static var playing: NSSound?

    static func play(on uid: String) -> Bool {
        playing?.stop()
        guard let sound = NSSound(data: wav) else { return false }
        sound.playbackDeviceIdentifier = uid
        playing = sound
        return sound.play()
    }

    private static let wav: Data = {
        // 작은 종을 두 번 친 소리. 배음이 정수배가 아니고 높은 배음일수록 빨리 사라져야 종처럼 들린다.
        let rate = 44100.0, length = 1.8
        let strikes: [(at: Double, pitch: Double)] = [(0, 1046.5), (0.18, 1568.0)]
        let partials: [(ratio: Double, level: Double, decay: Double)] = [
            (1, 1, 0.5), (2.76, 0.35, 0.22), (5.4, 0.15, 0.1), (8.93, 0.06, 0.05),
        ]
        var samples = Data()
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
            let sample = Int16(value * fade * 0.14 * 32767)
            withUnsafeBytes(of: sample.littleEndian) { samples.append(contentsOf: $0) }
        }
        func number<T: FixedWidthInteger>(_ n: T) -> Data { withUnsafeBytes(of: n.littleEndian) { Data($0) } }
        var data = Data("RIFF".utf8) + number(UInt32(36 + samples.count)) + Data("WAVEfmt ".utf8)
        data += number(UInt32(16)) + number(UInt16(1)) + number(UInt16(1))
        data += number(UInt32(rate)) + number(UInt32(rate * 2)) + number(UInt16(2)) + number(UInt16(16))
        data += Data("data".utf8) + number(UInt32(samples.count))
        return data + samples
    }()
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var log = Log.shared
    let done: () -> Void

    static let chromeSteps = "1. 크롬 주소창에 chrome://extensions 를 입력하고 오른쪽 위 개발자 모드를 켭니다.\n2. 아래 버튼으로 연 폴더를 그 페이지로 끌어다 놓습니다.\n3. 30초쯤 안에 '연결됨'으로 바뀝니다."

    static func revealExtension() {
        NSWorkspace.shared.activateFileViewerSelecting([FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/NonStopSound-extension")])
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Toggle("모든 기기", isOn: $settings.allDevices)
                    ForEach(settings.rows) { row in device(row) }
                } header: {
                    Text("어떤 기기로 들을 때 음악을 이어 줄까요?")
                } footer: {
                    Text("고른 기기로 소리가 나가고 있을 때만 동작합니다. 블루투스 기기는 연결하면 목록에 나타납니다.")
                }

                Section("크롬 연결") {
                    status(settings.chromeConnected, on: "연결됨", off: "연결 안 됨")
                    if !settings.chromeConnected {
                        Text(Self.chromeSteps)
                            .font(.callout).foregroundStyle(.secondary)
                        Button("확장 프로그램 폴더 보기", action: Self.revealExtension)
                    }
                }

                Section("소리 측정 권한") {
                    status(settings.meterGranted, on: "허용됨", off: "아직 허용되지 않음")
                    if !settings.meterGranted {
                        Text("시작한 뒤 macOS가 물으면 허용해 주세요. 다른 앱에서 실제로 소리가 나는지 크기만 확인하고 저장하지 않습니다. 허용한 뒤에도 그대로면 앱을 다시 켜 주세요.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }

                Section {
                    ForEach(settings.apps.sorted { $0.value < $1.value }, id: \.key) { id, name in
                        Picker(name, selection: Binding(get: { settings.delay(id) }, set: { settings.setRule(id, $0) })) {
                            ForEach(Settings.delays, id: \.0) { Text($0.1).tag($0.0) }
                        }
                    }
                } header: {
                    Text("앱별 소리")
                } footer: {
                    Text("소리가 고른 시간 이상 이어질 때만 음악을 멈춥니다. 소리를 낸 앱은 자동으로 목록에 추가됩니다.")
                }

                Section {
                    Toggle("로그를 파일로 저장", isOn: $settings.logToFile)
                    if settings.logToFile {
                        LabeledContent("폴더") {
                            HStack {
                                Text((settings.logFolder as NSString).abbreviatingWithTildeInPath)
                                    .lineLimit(1).truncationMode(.middle)
                                Button("바꾸기…", action: chooseLogFolder).fixedSize()
                            }
                        }
                        Picker("최대 용량", selection: $settings.logLimit) {
                            ForEach([1, 5, 20], id: \.self) { Text("\($0) MB").tag($0) }
                        }
                        if let problem = log.problem {
                            Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Color.orange)
                        }
                    }
                } header: {
                    Text("로그")
                } footer: {
                    Text("끄면 최근 1 MB까지만 메모리에 두고, 앱을 종료하면 사라집니다. 상태와 앱 이름만 남기며 곡 제목은 남기지 않습니다.")
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(settings.setupDone ? "완료" : "시작하기", action: done)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!settings.allDevices && settings.devices.isEmpty)
            }
            .padding(12)
        }
        .frame(width: 520, height: 640)
    }

    private func chooseLogFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: settings.logFolder)
        panel.prompt = "선택"
        if panel.runModal() == .OK, let url = panel.url { settings.logFolder = url.path }
    }

    private func device(_ row: DeviceRow) -> some View {
        HStack {
            Toggle(isOn: Binding(get: { settings.isChosen(row.id) },
                                 set: { settings.choose(row, $0) })) {
                Label {
                    VStack(alignment: .leading) {
                        Text(row.label)
                        Text(row.connected ? row.kind.rawValue + (row.current ? " · 현재 출력 중" : "") : "연결 안 됨")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: row.kind.icon).frame(width: 22)
                }
            }
            .toggleStyle(.checkbox)
            .disabled(settings.allDevices)
            Spacer()
            if settings.failedTone == row.id { Text("재생 실패").font(.caption).foregroundStyle(.red) }
            Button("테스트음") { settings.playTone(row) }
                .disabled(!row.connected)
        }
    }

    private func status(_ ok: Bool, on: String, off: String) -> some View {
        Label(ok ? on : off, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.circle")
            .foregroundStyle(ok ? Color.green : Color.orange)
    }
}
