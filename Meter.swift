import CoreAudio
import Darwin
import Foundation

/// 한 프로세스의 출력 크기만 잰다. 소리는 저장하지도 내보내지도 않는다.
/// 크롬은 영상을 멈춘 뒤에도 10초쯤 출력을 열어 두므로, 실제로 들리는 소리인지는 크기를 재야 알 수 있다.
final class Meter {
    private final class Level {
        private let lock = NSLock()
        private var lastLoud = Date.distantPast
        func mark() { lock.lock(); lastLoud = Date(); lock.unlock() }
        var isLoud: Bool { lock.lock(); defer { lock.unlock() }; return Date().timeIntervalSince(lastLoud) < 0.5 }
    }

    static let uidPrefix = "nonstopsound-meter-"
    private static let threshold: Float = 0.0001   // 약 -80 dB
    private let level = Level()
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?

    var isLoud: Bool { level.isLoud }

    init?(process: AudioObjectID) {
        let description = CATapDescription(stereoMixdownOfProcesses: [process])
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return nil }

        let config: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Non-Stop Sound Meter",
            kAudioAggregateDeviceUIDKey: Meter.uidPrefix + UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true]],
        ]
        guard AudioHardwareCreateAggregateDevice(config as CFDictionary, &aggregate) == noErr else { return nil }

        let level = self.level
        let status = AudioDeviceCreateIOProcIDWithBlock(&proc, aggregate, nil) { _, input, _, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            for buffer in buffers {
                guard let data = buffer.mData else { continue }
                let samples = data.assumingMemoryBound(to: Float.self)
                for i in 0..<Int(buffer.mDataByteSize) / MemoryLayout<Float>.size where abs(samples[i]) > Meter.threshold {
                    level.mark()
                    return
                }
            }
        }
        guard status == noErr, AudioDeviceStart(aggregate, proc) == noErr else { return nil }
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
enum MeterPermission {
    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int

    private static let preflight: Preflight? = {
        guard let tcc = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW),
              let symbol = dlsym(tcc, "TCCAccessPreflight") else { return nil }
        return unsafeBitCast(symbol, to: Preflight.self)
    }()

    static var granted: Bool { preflight?("kTCCServiceAudioCapture" as CFString, nil) == 0 }
}

/// 출력을 열어 둔 앱 가운데 실제로 소리가 들리는 앱을 고른다.
final class Listener {
    private(set) var granted = false
    private var checkedAt = Date.distantPast
    private var meters: [AudioObjectID: Meter] = [:]
    private var failed = Set<AudioObjectID>()

    func audible(_ running: [AudioObjectID: SoundSource]) -> Set<SoundSource> {
        if Date().timeIntervalSince(checkedAt) > 2 {
            checkedAt = Date()
            let now = MeterPermission.granted
            // 권한이 없을 때 만든 측정기는 계속 무음만 주므로 새로 만든다.
            if now != granted { meters = [:]; failed = [] }
            granted = now
        }
        meters = meters.filter { running[$0.key] != nil }
        failed.formIntersection(running.keys)
        // 권한이 없어도 하나를 만들어 보아야 macOS가 허용 여부를 묻는다.
        for id in running.keys where meters[id] == nil && !failed.contains(id) {
            if let meter = Meter(process: id) { meters[id] = meter } else { failed.insert(id) }
        }
        // 잴 수 없으면 출력을 열어 둔 것만으로 소리가 난다고 본다.
        return Set(running.filter { !granted || (meters[$0.key]?.isLoud ?? true) }.values)
    }

    func stop() { meters = [:]; failed = [] }
}
