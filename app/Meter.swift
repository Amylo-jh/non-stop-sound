import Accelerate
import AppKit
import CoreAudio
import Darwin
import Foundation

/// 소리 크기를 사람이 읽는 말로. 1.0이 낼 수 있는 가장 큰 소리(0 dB)다.
func decibels(_ peak: Float) -> String {
    peak < 0.00001 ? L("sounds.silence") : "\(Int((20 * log10(peak)).rounded())) dB"
}

/// 측정 준비가 어느 단계에서 왜 실패했는지.
struct MeterFailure: Error, Equatable {
    let step: String
    let status: OSStatus
    var text: String { L("sounds.step_failed", ["step": step, "code": status]) }
}

/// 한 프로세스의 출력 크기만 잰다. 소리는 저장하지도 내보내지도 않는다.
/// 크롬이나 Windows App은 조용할 때도 출력을 열어 두므로, 실제로 들리는 소리인지는 크기를 재야 알 수 있다.
final class Meter {
    private final class Level {
        private let lock = NSLock()
        private var peak: Float = 0
        func add(_ value: Float) { lock.lock(); peak = max(peak, value); lock.unlock() }
        func take() -> Float { lock.lock(); defer { peak = 0; lock.unlock() }; return peak }
    }

    static let uidPrefix = "nonstopsound-meter-"
    private let level = Level()
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?

    /// 지난번에 물어본 뒤로 가장 컸던 크기.
    func takePeak() -> Float { level.take() }

    init(process: AudioObjectID) throws {
        let description = CATapDescription(stereoMixdownOfProcesses: [process])
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try Self.check(AudioHardwareCreateProcessTap(description, &tap), L("sounds.step_tap"))

        let config: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Non-Stop Sound Meter",
            kAudioAggregateDeviceUIDKey: Meter.uidPrefix + UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true]],
        ]
        try Self.check(AudioHardwareCreateAggregateDevice(config as CFDictionary, &aggregate), L("sounds.step_device"))

        let level = self.level
        try Self.check(AudioDeviceCreateIOProcIDWithBlock(&proc, aggregate, nil) { _, input, _, _, _ in
            for buffer in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)) {
                guard let data = buffer.mData else { continue }
                var peak: Float = 0
                vDSP_maxmgv(data.assumingMemoryBound(to: Float.self), 1, &peak,
                            vDSP_Length(Int(buffer.mDataByteSize) / MemoryLayout<Float>.size))
                level.add(peak)
            }
        }, L("sounds.step_connect"))
        try Self.check(AudioDeviceStart(aggregate, proc), L("sounds.step_start"))
    }

    private static func check(_ status: OSStatus, _ step: String) throws {
        if status != noErr { throw MeterFailure(step: step, status: status) }
    }

    deinit {
        if let proc {
            AudioDeviceStop(aggregate, proc)
            AudioDeviceDestroyIOProcID(aggregate, proc)
        }
        if aggregate != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregate) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
    }
}

/// "시스템 오디오 녹음" 권한. 공개 API로는 확인할 수 없어 TCC에 직접 묻는다.
enum MeterPermission: Int32 {
    case granted = 0, denied = 1, unknown = 2

    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int

    private static let preflight: Preflight? = {
        guard let tcc = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW),
              let symbol = dlsym(tcc, "TCCAccessPreflight") else { return nil }
        return unsafeBitCast(symbol, to: Preflight.self)
    }()

    /// 이 프로세스가 켜질 때의 답. 그 뒤에 허용해도 바뀌지 않는다.
    static func ask() -> MeterPermission {
        (preflight?("kTCCServiceAudioCapture" as CFString, nil)).flatMap { MeterPermission(rawValue: Int32($0)) } ?? .unknown
    }

    static let current = ask()
    /// 켜진 뒤에 허용됐다. 이 앱에는 다시 켜야 적용된다.
    private(set) static var needsRestart = false
    private static var checking = false
    private static var checkedAt = Date.distantPast
    static var isGranted: Bool { current == .granted }

    var text: String {
        switch self {
        case .granted: return L("meter.granted")
        case .denied: return Self.needsRestart ? L("meter.granted_restart") : L("meter.denied")
        case .unknown: return Self.needsRestart ? L("meter.granted_restart") : L("meter.unknown")
        }
    }

    /// "화면 및 시스템 오디오 녹음"은 이름이 비슷하지만 다른 권한이라, 그것만 켜면 소리를 잴 수 없다.
    static var onlyScreen: Bool { !isGranted && CGPreflightScreenCaptureAccess() }
    static var steps: String { L("meter.steps") }
    static var wrongList: String { L("meter.wrong_list") }

    /// macOS가 허용할지 묻게 한다. 이미 답한 적이 있으면 묻지 않는다.
    static func prompt() {
        guard let process = Audio.anyProcess() else { return }
        DispatchQueue.global().async { _ = try? Meter(process: process) }
    }

    /// 허용되지 않은 동안, 실행 파일을 짧게 한 번 더 띄워 지금의 답을 확인한다.
    static func refresh(every seconds: TimeInterval = 30) {
        guard !isGranted, !needsRestart, !checking, Date().timeIntervalSince(checkedAt) > seconds, let path = Bundle.main.executablePath else { return }
        checking = true
        checkedAt = Date()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["--permission"]
        process.terminationHandler = { done in
            DispatchQueue.main.async {
                checking = false
                needsRestart = MeterPermission(rawValue: done.terminationStatus) == .granted
            }
        }
        do { try process.run() } catch { checking = false }
    }
}

/// 앱을 켰을 때 권한이 없으면 연결 및 권한 화면을 연다. 로그인할 때 저절로 켜졌으면 메뉴 막대의 경고만 보인다.
enum LaunchNotice {
    static func shouldOpen(setupDone: Bool, granted: Bool, atLogin: Bool) -> Bool { setupDone && !granted && !atLogin }

    /// macOS가 로그인 항목으로 켰는지. 켜진 직후에만 알 수 있다.
    static var atLogin: Bool {
        NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    static func selfTest() -> Bool {
        let ok = shouldOpen(setupDone: true, granted: false, atLogin: false) && !shouldOpen(setupDone: true, granted: true, atLogin: false)
            && !shouldOpen(setupDone: false, granted: false, atLogin: false) && !shouldOpen(setupDone: true, granted: false, atLogin: true)
        print("\(ok ? "ok  " : "FAIL") 권한 안내: 직접 켰고 권한이 없을 때만 창을 연다")
        return ok
    }
}

/// 출력을 열어 둔 앱 하나를 잰 결과.
struct Reading: Equatable {
    enum Measure: Equatable {
        case peak(Float)
        case tab                 // 크롬 탭. 확장 프로그램이 소리가 난다고 알려 줬다
        case failed(String)      // 재지 못한 까닭
        case waiting             // 측정기를 준비하는 중
    }

    let id: String
    let name: String
    let measure: Measure
    var level = Sensitivity.base        // 이 앱에 적용되는 기준 (dB)
    var held = false                    // 기준을 넘은 소리가 이어지는 중인지

    /// 재지 못한 앱은 소리가 나는 것으로 치지 않는다. 확인할 수 없는 것 때문에 음악이 막히면 안 된다.
    var isLoud: Bool {
        switch measure {
        case .peak(let peak): return peak >= Sensitivity.peak(held ? Sensitivity.release(level) : level)
        case .tab: return true
        case .failed, .waiting: return false
        }
    }

    var text: String {
        switch measure {
        case .peak(let peak): return decibels(peak)
        case .tab: return L("sounds.tab")
        case .failed(let reason): return L("sounds.failed", ["reason": reason])
        case .waiting: return L("sounds.waiting")
        }
    }

    /// 크기를 잰 앱의 지금 상태.
    var state: String {
        guard case .peak(let peak) = measure else { return text }
        if isLoud { return L("sounds.loud", ["level": text]) }
        return peak >= Sensitivity.peak(Sensitivity.range.lowerBound) ? L("sounds.too_quiet", ["level": text]) : L("sounds.quiet")
    }

    /// 한 앱의 프로세스가 여럿이면 가장 큰 소리를 그 앱의 소리로 본다. 하나라도 쟀으면 잰 값을 쓴다.
    static func merged(_ list: [Reading]) -> [Reading] {
        var result: [String: Reading] = [:]
        for r in list {
            guard let old = result[r.id] else { result[r.id] = r; continue }
            switch (old.measure, r.measure) {
            case (.peak(let a), .peak(let b)) where b > a: result[r.id] = r
            case (.failed, .peak), (.waiting, .peak), (.waiting, .failed): result[r.id] = r
            default: break
            }
        }
        return result.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 측정: \(label)")
            if !passed { ok = false }
        }
        func r(_ m: Measure) -> Reading { Reading(id: "A", name: "A", measure: m) }
        check(!r(.peak(0.00099)).isLoud, "기준보다 조금 작으면 소리로 치지 않는다")
        check(r(.peak(0.00101)).isLoud, "기준보다 조금 크면 소리로 친다")
        check(!r(.failed("권한 없음")).isLoud, "재지 못한 앱은 음악을 막지 않는다")
        check(merged([r(.peak(0.1)), r(.peak(0.5)), r(.failed("x"))]) == [r(.peak(0.5))], "프로세스가 여럿이면 가장 큰 값을 쓴다")
        check(!r(.waiting).isLoud && merged([r(.waiting), r(.peak(0.5))]) == [r(.peak(0.5))], "준비하는 동안에는 소리로 치지 않는다")
        check(decibels(0.1) == "-20 dB" && decibels(0) == "무음", "크기를 dB로 적는다")
        return ok
    }
}

/// 출력을 열어 둔 앱들의 소리 크기를 잰다.
final class Listener {
    /// 측정기를 만드는 일은 사용자가 허용 창에 답할 때까지 멈춰 있을 수 있다. 앱이 함께 멈추지 않게 따로 한다.
    private static let queue = DispatchQueue(label: "local.nonstopsound.meter")
    private var meters: [AudioObjectID: Meter] = [:]
    private var pending = Set<AudioObjectID>()
    private var failed: [AudioObjectID: (failure: MeterFailure, at: Date)] = [:]
    private var asked = false
    private var round = 0               // stop() 뒤에 늦게 끝난 준비를 버리기 위한 번호

    func measure(_ running: [AudioObjectID: SoundSource]) -> [Reading] {
        guard MeterPermission.isGranted else {
            // 권한이 없어도 하나를 만들어 보아야 macOS가 허용 여부를 묻는다. 켤 때마다 한 번이면 된다.
            if !asked, let id = running.keys.first {
                asked = true
                Self.queue.async { _ = try? Meter(process: id) }
            }
            return Reading.merged(running.values.map { Reading(id: $0.id, name: $0.name, measure: .failed(L("sounds.no_permission"))) })
        }
        meters = meters.filter { running[$0.key] != nil }
        failed = failed.filter { running[$0.key] != nil && Date().timeIntervalSince($0.value.at) < 30 }
        for id in running.keys where meters[id] == nil && failed[id] == nil && !pending.contains(id) { prepare(id) }
        return Reading.merged(running.map { id, source in
            let measure: Reading.Measure
            if let meter = meters[id] { measure = .peak(meter.takePeak()) }
            else if let failure = failed[id]?.failure { measure = .failed(failure.text) }
            else { measure = .waiting }
            return Reading(id: source.id, name: source.name, measure: measure)
        })
    }

    private func prepare(_ id: AudioObjectID) {
        pending.insert(id)
        let started = round
        Self.queue.async { [weak self] in
            let result = Result { try Meter(process: id) }
            DispatchQueue.main.async {
                guard let self, self.round == started else { return }
                self.pending.remove(id)
                switch result {
                case .success(let meter): self.meters[id] = meter
                case .failure(let error): self.failed[id] = (error as? MeterFailure ?? MeterFailure(step: L("sounds.step_other"), status: -1), Date())
                }
            }
        }
    }

    func stop() {
        round += 1
        meters = [:]
        pending = []
        failed = [:]
    }
}
