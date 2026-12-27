import Foundation

/// 창의 왼쪽 목록에 있는 화면들.
enum Page: String, CaseIterable, Identifiable {
    case playback, devices, sounds, status, log, general
    var id: String { rawValue }

    var title: String {
        switch self {
        case .playback: return "재생"
        case .devices: return "기기"
        case .sounds: return "앱 소리"
        case .status: return "연결 및 권한"
        case .log: return "로그"
        case .general: return "일반"
        }
    }

    var icon: String {
        switch self {
        case .playback: return "play.circle"
        case .devices: return "headphones"
        case .sounds: return "speaker.wave.2"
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

    var text: String {
        switch self {
        case .setup: return "설정을 마쳐 주세요"
        case .off: return "자동 전환 꺼짐"
        case .paused(let end): return "\(Power.clock(end))까지 자동 전환 꺼짐"
        case .waitingDevice: return "지정한 기기를 기다리는 중"
        case .waitingChrome: return "크롬 확장 프로그램 연결을 기다리는 중"
        case .holding(let names): return "\(names.joined(separator: ", ")) 소리 재생 중"
        case .resuming: return "곧 음악을 이어서 재생합니다"
        case .openMusic: return "YouTube Music을 열어 주세요"
        case .pickSong: return "YouTube Music에서 첫 곡을 골라 주세요"
        case .blocked: return "YouTube Music 창을 한 번 클릭해 주세요"
        case .playing(let title): return "♪ " + title
        case .held(let reason): return reason.title
        }
    }

    /// 왜 그런지 한 문장으로.
    var detail: String {
        switch self {
        case .setup: return "기기를 고르고 시작하기를 누르면 동작합니다."
        case .off: return "다시 켤 때까지 음악을 멈추거나 틀지 않습니다."
        case .paused(let end): return "\(Power.clock(end))에 저절로 다시 켜집니다."
        case .waitingDevice(let output):
            return output.map { "지금은 고르지 않은 기기(\($0))로 소리가 나갑니다." } ?? "지금 소리가 나가는 기기가 없습니다."
        case .waitingChrome: return "크롬이 켜져 있으면 30초쯤 안에 연결됩니다."
        case .holding(let names): return "\(names.joined(separator: ", ")) 소리가 그치면 음악을 이어서 재생합니다."
        case .resuming: return "다른 소리가 그쳤는지 잠깐 확인하고 있습니다."
        case .openMusic: return "크롬에 YouTube Music이 열려 있지 않습니다."
        case .pickSong: return "한 곡을 재생하면 그다음부터 이어서 재생합니다."
        case .blocked: return "크롬이 자동 재생을 막았습니다. 창을 한 번 클릭하면 풀립니다."
        case .playing: return "음악 재생 중입니다. 다른 소리가 나면 멈춥니다."
        case .held(let reason): return reason.why + ". YouTube Music에서 틀거나 '음악 다시 재생'을 누를 때까지 멈춰 둡니다."
        }
    }

    var icon: String {
        switch self {
        case .setup, .off, .paused, .waitingDevice: return "moon.zzz"
        case .waitingChrome, .blocked: return "exclamationmark.triangle"
        case .holding, .resuming: return "speaker.wave.2"
        case .openMusic, .pickSong, .playing: return "music.note"
        case .held: return "pause.circle.fill"
        }
    }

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
        guard let reading else { return running ? "소리 없음" : "실행 중 아님" }
        let sound = reading.measure == .tab ? "크롬 탭에서 소리 남" : reading.state
        return blocking ? sound + " · 음악을 멈추게 함" : sound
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
    @Published var release = ReleaseCheck.idle
    @Published var needsRestart = false
    @Published var login = false
    var pointerOverSounds = false
}
