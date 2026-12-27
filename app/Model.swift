import Foundation

/// 창의 왼쪽 목록에 있는 화면들.
enum Page: String, CaseIterable, Identifiable {
    case playback, devices, sounds, calls, status, log, general
    var id: String { rawValue }

    var title: String {
        switch self {
        case .playback: return L("page.playback")
        case .devices: return L("page.devices")
        case .sounds: return L("page.sounds")
        case .calls: return L("page.calls")
        case .status: return L("page.status")
        case .log: return L("page.log")
        case .general: return L("page.general")
        }
    }

    var icon: String {
        switch self {
        case .playback: return "play.circle"
        case .devices: return "headphones"
        case .sounds: return "speaker.wave.2"
        case .calls: return "mic"
        case .status: return "checkmark.shield"
        case .log: return "doc.text"
        case .general: return "gearshape"
        }
    }
}

/// 지금 앱이 무엇을 하고 있는지. 메뉴의 한 줄과 재생 화면의 설명이 모두 여기서 나온다.
enum Activity: Equatable {
    case setup, off, paused(Date), waitingDevice(String?), waitingChrome
    case holding([String]), resuming, openMusic, pickSong, blocked, playing(String)
    case held(Hold.Reason)
    case call([String]), callEnding(Date), waitingSpotify(SpotifyPlayer.Status)

    var text: String {
        switch self {
        case .setup: return L("activity.setup")
        case .off: return L("activity.off")
        case .paused(let end): return L("activity.paused", ["time": Power.clock(end)])
        case .waitingDevice: return L("activity.device")
        case .waitingChrome: return L("activity.chrome")
        case .holding(let names): return L("activity.holding", ["apps": names.joined(separator: ", ")])
        case .resuming: return L("activity.resuming")
        case .openMusic: return L("activity.open_music", ["app": MusicApp.current.name])
        case .pickSong: return L("activity.pick_song", ["app": MusicApp.current.name])
        case .blocked: return L("activity.blocked")
        case .playing(let title): return "♪ " + title
        case .held(let reason): return reason.title
        case .call(let names): return L("activity.call", ["apps": names.joined(separator: ", ")])
        case .callEnding: return L("activity.call_ending")
        case .waitingSpotify(let status): return status.text
        }
    }

    /// 왜 그런지 한 문장으로.
    var detail: String {
        switch self {
        case .setup: return L("activity.setup_detail")
        case .off: return L("activity.off_detail")
        case .paused(let end): return L("activity.paused_detail", ["time": Power.clock(end)])
        case .waitingDevice(let output):
            return output.map { L("activity.device_detail", ["device": $0]) } ?? L("activity.no_device_detail")
        case .waitingChrome: return L("activity.chrome_detail")
        case .holding(let names): return L("activity.holding_detail", ["apps": names.joined(separator: ", ")])
        case .resuming: return L("activity.resuming_detail")
        case .openMusic: return L("activity.open_music_detail", ["app": MusicApp.current.name])
        case .pickSong: return L("activity.pick_song_detail")
        case .blocked: return L("activity.blocked_detail")
        case .playing: return L("activity.playing_detail")
        case .held(let reason): return L("activity.held_detail", ["reason": reason.why, "app": MusicApp.current.name])
        case .call: return L("activity.call_detail")
        case .callEnding(let end): return L("activity.call_ending_detail", ["count": MicHold.left(end, now: Date())])
        case .waitingSpotify(let status): return status.advice
        }
    }

    var icon: String {
        switch self {
        case .setup, .off, .paused, .waitingDevice: return "moon.zzz"
        case .waitingChrome, .blocked: return "exclamationmark.triangle"
        case .holding, .resuming: return "speaker.wave.2"
        case .openMusic, .pickSong, .playing: return "music.note"
        case .held: return "pause.circle.fill"
        case .call, .callEnding: return "mic.fill"
        case .waitingSpotify: return "exclamationmark.triangle"
        }
    }

    var inCall: Bool { switch self { case .call, .callEnding: return true; default: return false } }
    var hold: Hold.Reason? { if case .held(let reason) = self { return reason } else { return nil } }

    static let flash: TimeInterval = 5

    /// 메뉴 막대에 보일 그림과 글자. 글자는 멈춰 둔 직후 잠깐만 보인다.
    func bar(deaf: Bool, heldFor: TimeInterval) -> (icon: String, title: String) {
        guard let hold else { return (deaf ? "exclamationmark.triangle" : icon, "") }
        return (icon, heldFor < Self.flash ? hold.title : "")
    }

    static func selfTest() -> Bool {
        let passed = Activity.waitingDevice("A").detail.contains("(A)") && Activity.holding(["A", "B"]).text == "A, B 소리 재생 중"
        print("\(passed ? "ok  " : "FAIL") 상태 문구: 기다리는 기기와 음악을 멈춘 앱을 알려 준다")
        let held = Activity.held(.owner), ended = Activity.held(.ended)
        let bar = held.bar(deaf: true, heldFor: 4.9) == ("pause.circle.fill", "음악 일시정지됨")
            && ended.bar(deaf: false, heldFor: 0) == ("pause.circle.fill", "플레이리스트 끝")
            && held.bar(deaf: false, heldFor: 5) == ("pause.circle.fill", "")
            && Activity.playing("곡").bar(deaf: false, heldFor: 0) == ("music.note", "")
        print("\(bar ? "ok  " : "FAIL") 상태 문구: 멈춰 두면 메뉴 막대에 5초 동안 글자를, 그 뒤에는 그림만 보인다")
        return passed && bar
    }
}

/// 앱 소리 화면의 한 줄.
struct SoundRow: Identifiable, Equatable {
    let id: String
    let name: String
    let reading: Reading?       // 출력을 열지 않았거나 확인하지 않는 동안에는 nil
    let blocking: Bool
    var running = true          // 앱이 켜져 있는지

    var text: String {
        guard let reading else { return running ? L("sounds.no_sound") : L("sounds.not_running") }
        let sound = reading.measure == .tab ? L("sounds.tab_loud") : reading.state
        return blocking ? L("sounds.blocking", ["state": sound]) : sound
    }

    var isLoud: Bool { reading?.isLoud ?? false }

    /// 막대로 보일 크기. 민감도 슬라이더와 같은 눈금이다.
    var level: Double? {
        guard case .peak(let peak) = reading?.measure else { return nil }
        return peak <= 0 ? 0 : Sensitivity.position(20 * log10(Double(peak)))
    }
}

/// 앱 소리 화면의 순서. 소리가 나는 앱을 위에 두되, 크기가 바뀐다고 줄이 움직이지는 않는다.
struct SoundOrder: Equatable {
    var sounding: [String] = []
    var others: [String] = []

    /// frozen: 포인터가 목록 위에 있는 동안. 누르려던 줄이 달아나지 않게 새 앱을 끝에 붙이기만 한다.
    mutating func update(sounding now: Set<String>, names: [String: String], frozen: Bool) {
        let byName: (String, String) -> Bool = { (names[$0] ?? $0, $0) < (names[$1] ?? $1, $1) }
        if frozen {
            let known = Set(sounding + others)
            others += names.keys.filter { !known.contains($0) }.sorted(by: byName)
            return
        }
        let kept = sounding.filter(now.contains)
        sounding = kept + now.subtracting(kept).sorted(by: byName)
        others = names.keys.filter { !now.contains($0) }.sorted(by: byName)
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 앱 순서: \(label)")
            if !passed { ok = false }
        }
        let names = ["a": "가", "b": "나", "c": "다"]
        var o = SoundOrder()
        o.update(sounding: ["c"], names: names, frozen: false)
        check(o == SoundOrder(sounding: ["c"], others: ["a", "b"]), "소리 나는 앱이 먼저다")
        o.update(sounding: ["a", "c"], names: names, frozen: false)
        check(o.sounding == ["c", "a"], "새로 소리 낸 앱은 아래에 붙어 앞줄이 움직이지 않는다")
        o.update(sounding: ["b"], names: names.merging(["d": "라"]) { a, _ in a }, frozen: true)
        check(o == SoundOrder(sounding: ["c", "a"], others: ["b", "d"]), "포인터가 있는 동안에는 줄이 움직이지 않는다")
        o.update(sounding: ["b"], names: names, frozen: false)
        check(o == SoundOrder(sounding: ["b"], others: ["a", "c"]), "포인터가 나가면 다시 맞춘다")
        let loud = SoundRow(id: "a", name: "가", reading: Reading(id: "a", name: "가", measure: .peak(0.1)), blocking: true)
        check(loud.text == "소리 남 (-20 dB) · 음악을 멈추게 함" && abs(loud.level! - 1) < 0.001, "크기와 멈춘 까닭을 보인다")
        let small = SoundRow(id: "a", name: "가", reading: Reading(id: "a", name: "가", measure: .peak(0.01), level: -30), blocking: false)
        check(small.text == "기준보다 작은 소리 (-40 dB)" && SoundRow(id: "a", name: "가", reading: nil, blocking: false, running: false).text == "실행 중 아님",
              "기준보다 작은 소리와 꺼진 앱을 구분해 보인다")
        return ok
    }
}

/// 창에 보이는, 저장하지 않는 현재 값들. 앱이 한 곳에서 채운다.
final class ViewModel: ObservableObject {
    @Published var activity = Activity.setup
    @Published var deaf = false                 // 다른 앱 소리를 잴 수 없는지
    @Published var listening = false            // 앱 소리를 확인하는 중인지
    @Published var lines: [StatusLine] = []
    @Published var needsAttention = false
    @Published var rows: [String: SoundRow] = [:]
    @Published var order = SoundOrder()        // 지금 소리 나는 앱이 먼저
    @Published var details = SoundOrder()      // 출력을 열어 둔 앱이 먼저
    @Published var overDetails = false         // 그 줄 위에 포인터가 있는지
    @Published var showDetails = false         // 앱별 세부 설정을 펼쳤는지
    @Published var overAbout = false           // 왼쪽 아래 정보 줄 위에 포인터가 있는지
    @Published var needsRestart = false
    @Published var spotify: SpotifyPlayer.Status?     // Spotify를 골랐을 때만 값이 있다
    @Published var microphone: [SoundSource] = []      // 음악을 멈추게 한, 마이크를 쓰는 앱
    @Published var login = false
    var pointerOverSounds = false
}
