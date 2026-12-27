import AppKit
import CoreAudio
import Darwin

struct SoundSource: Hashable {
    let id: String      // 번들 ID (없으면 프로세스 이름)
    let name: String
}

struct OutputDevice: Hashable {
    enum Kind: String {
        case speaker, wired, bluetooth, display
        case usb, airplay, other
        var title: String {
            switch self {
            case .speaker: return L("devices.speaker")
            case .wired: return L("devices.wired")
            case .bluetooth: return L("devices.bluetooth")
            case .display: return L("devices.display")
            case .usb: return "USB"
            case .airplay: return "AirPlay"
            case .other: return L("devices.other")
            }
        }

        var icon: String {
            switch self {
            case .speaker: return "laptopcomputer"
            case .wired, .bluetooth: return "headphones"
            case .display: return "display"
            case .usb: return "cable.connector"
            case .airplay: return "airplayaudio"
            case .other: return "hifispeaker"
            }
        }
    }

    /// 애플 실리콘 맥의 이어폰 단자. 꽂혀 있을 때만 기기 목록에 나타난다.
    static let wiredUID = "BuiltInHeadphoneOutputDevice"

    let uid: String
    let name: String
    let kind: Kind
}

/// CoreAudio에 "지금 누가 소리를 내고 있는지"를 묻는다. 녹음 권한이 필요 없다.
enum Audio {
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func value<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T) -> T? {
        var addr = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        var result = initial
        let status = withUnsafeMutablePointer(to: &result) {
            AudioObjectGetPropertyData(object, &addr, 0, nil, &size, $0)
        }
        return status == noErr ? result : nil
    }

    private static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var addr = address(selector)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var result: Unmanaged<CFString>?
        let status = withUnsafeMutablePointer(to: &result) {
            AudioObjectGetPropertyData(object, &addr, 0, nil, &size, $0)
        }
        guard status == noErr, let result else { return nil }
        return result.takeRetainedValue() as String
    }

    private static func objects(_ selector: AudioObjectPropertySelector) -> [AudioObjectID] {
        var addr = address(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    // MARK: 출력 기기

    static func outputDevices() -> [OutputDevice] {
        objects(kAudioHardwarePropertyDevices).compactMap { id in
            var addr = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
            var size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr, size > 0 else { return nil }
            guard let found = device(id), !found.uid.hasPrefix(Meter.uidPrefix) else { return nil }
            return found
        }
    }

    static func currentOutput() -> OutputDevice? {
        value(system, kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0)).flatMap(device)
    }

    private static func device(_ id: AudioObjectID) -> OutputDevice? {
        guard let uid = string(id, kAudioDevicePropertyDeviceUID) else { return nil }
        return OutputDevice(uid: uid, name: string(id, kAudioObjectPropertyName) ?? uid, kind: kind(id, uid))
    }

    private static func kind(_ id: AudioObjectID, _ uid: String) -> OutputDevice.Kind {
        if uid == OutputDevice.wiredUID { return .wired }
        switch value(id, kAudioDevicePropertyTransportType, UInt32(0)) {
        case kAudioDeviceTransportTypeBuiltIn: return .speaker
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return .bluetooth
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return .display
        case kAudioDeviceTransportTypeUSB: return .usb
        case kAudioDeviceTransportTypeAirPlay: return .airplay
        default: return .other
        }
    }

    // MARK: 소리 내는 앱

    /// 이 앱(과 이 앱의 웹 플레이어)을 뺀, 지금 출력을 열어 둔 프로세스들. 무음일 수도 있다.
    static func runningSources() -> [AudioObjectID: SoundSource] { using(kAudioProcessPropertyIsRunningOutput) }

    /// 지금 마이크 같은 입력을 열어 둔 앱들. 열었는지만 묻고 소리는 듣지 않으므로 마이크 권한이 필요 없다.
    static func microphoneUsers() -> [SoundSource] { Array(Set(using(kAudioProcessPropertyIsRunningInput).values)) }

    /// 권한을 묻게 할 때 쓸 아무 프로세스.
    static func anyProcess() -> AudioObjectID? {
        objects(kAudioHardwarePropertyProcessObjectList).first { value($0, kAudioProcessPropertyPID, pid_t(0)) != getpid() }
    }

    private static func using(_ running: AudioObjectPropertySelector) -> [AudioObjectID: SoundSource] {
        let me = getpid()
        var result: [AudioObjectID: SoundSource] = [:]
        for object in objects(kAudioHardwarePropertyProcessObjectList) {
            guard value(object, running, UInt32(0)) == 1,
                  let pid = value(object, kAudioProcessPropertyPID, pid_t(0)), pid != me else { continue }
            let bundleID = string(object, kAudioProcessPropertyBundleID) ?? ""
            let owner = responsiblePID(pid)
            if owner == me { continue }
            // 소유자를 알 수 없는 WebKit 오디오는 우리 플레이어일 수 있으니 제외한다.
            if owner == nil, bundleID.hasPrefix("com.apple.WebKit") { continue }
            result[object] = source(pid: pid, owner: owner ?? pid, bundleID: bundleID)
        }
        return result
    }

    private static func source(pid: pid_t, owner: pid_t, bundleID: String) -> SoundSource {
        for candidate in [owner, pid] {
            if let app = NSRunningApplication(processIdentifier: candidate), let id = app.bundleIdentifier {
                return SoundSource(id: id, name: app.localizedName ?? id)
            }
        }
        var buffer = [CChar](repeating: 0, count: 256)
        proc_name(pid, &buffer, UInt32(buffer.count))
        let name = String(cString: buffer)
        let id = bundleID.isEmpty ? (name.isEmpty ? "pid-\(pid)" : name) : bundleID
        return SoundSource(id: id, name: name.isEmpty ? id : name)
    }

    /// Chrome Helper -> Chrome, WebKit GPU -> 그 WebKit을 띄운 앱.
    private static let responsible: (@convention(c) (pid_t) -> pid_t)? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(symbol, to: (@convention(c) (pid_t) -> pid_t).self)
    }()

    private static func responsiblePID(_ pid: pid_t) -> pid_t? {
        guard let owner = responsible?(pid), owner > 0 else { return nil }
        return owner
    }
}
