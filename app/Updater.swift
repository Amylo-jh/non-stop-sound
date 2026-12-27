import AppKit
import SwiftUI

/// 새 버전이 나오면 할 일. 일반 화면에서 고른다.
enum UpdateMode: String, CaseIterable {
    case install, notify, never
    var title: String {
        switch self {
        case .install: return "자동으로 설치"
        case .notify: return "새 버전이 있으면 알림"
        case .never: return "확인하지 않음"
        }
    }
}

enum UpdateInterval: String, CaseIterable {
    case day, week
    var title: String { self == .day ? "하루에 한 번" : "일주일에 한 번" }
    var seconds: TimeInterval { self == .day ? 86_400 : 7 * 86_400 }
}

/// 언제 다시 확인할지 정하는 규칙. chance는 0에서 1 사이로, 모두가 같은 때에 묻지 않게 조금씩 늦춘다.
enum UpdateSchedule {
    static let first: TimeInterval = 60             // 켜자마자 묻지 않는다
    static let retry: TimeInterval = 3600           // 연결하지 못했으면 한 시간 뒤에 다시 묻는다

    static func next(after now: Date, _ interval: UpdateInterval, answered: Bool, chance: Double) -> Date {
        answered ? now.addingTimeInterval(interval.seconds * (1 + 0.04 * chance)) : now.addingTimeInterval(retry * (1 + 0.5 * chance))
    }

    static func isDue(_ next: Date, now: Date, _ interval: UpdateInterval) -> Bool {
        // 맥의 시계를 앞으로 돌렸다가 되돌리면 다음 때가 너무 멀리 남는다.
        now >= next || next.timeIntervalSince(now) > interval.seconds * 1.5
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 업데이트 때: \(label)")
            if !passed { ok = false }
        }
        let now = Date(timeIntervalSince1970: 1_000_000)
        let day = next(after: now, .day, answered: true, chance: 1), week = next(after: now, .week, answered: true, chance: 0)
        check(!isDue(day, now: now.addingTimeInterval(86_399), .day) && isDue(day, now: day, .day) && day.timeIntervalSince(now) < 25 * 3600, "하루에 한 번 확인한다")
        check(!isDue(week, now: now.addingTimeInterval(6 * 86_400), .week) && isDue(week, now: week, .week), "일주일에 한 번 확인한다")
        let failed = next(after: now, .week, answered: false, chance: 0)
        check(!isDue(failed, now: now.addingTimeInterval(3599), .week) && isDue(failed, now: now.addingTimeInterval(3600), .week), "연결하지 못하면 한 시간 넘게 쉬고 다시 확인한다")
        check(isDue(now.addingTimeInterval(400 * 86_400), now: now, .week), "시계가 되돌아가도 확인을 멈추지 않는다")
        return ok
    }
}

/// 새 버전을 찾고, 알리고, 설치한다.
final class Updater: ObservableObject {
    enum Stage: Equatable {
        case idle, working(String), failed(String)
        var text: String {
            switch self {
            case .idle: return ""
            case .working(let text), .failed(let text): return text
            }
        }
        var isWorking: Bool { if case .working = self { return true } else { return false } }
    }

    private let defaults = UserDefaults.standard
    @Published var mode: UpdateMode { didSet { defaults.set(mode.rawValue, forKey: "updateMode"); if mode != oldValue { Log.shared.add("업데이트: \(mode.title)") } } }
    @Published var interval: UpdateInterval {
        didSet {
            defaults.set(interval.rawValue, forKey: "updateInterval")
            if interval != oldValue, let checkedAt { next = UpdateSchedule.next(after: checkedAt, interval, answered: true, chance: .random(in: 0...1)) }
        }
    }
    /// 설치하거나 건너뛸 때까지 남는 새 버전.
    @Published private(set) var found: String? { didSet { defaults.set(found, forKey: "updateFound") } }
    @Published private(set) var checkedAt: Date? { didSet { defaults.set(checkedAt, forKey: "updateCheckedAt") } }
    @Published private(set) var result = ReleaseCheck.idle          // 마지막 확인의 결과. 화면에만 쓴다
    @Published private(set) var stage = Stage.idle
    var next: Date { didSet { defaults.set(next, forKey: "updateNext") } }
    private var skipped: String? { didSet { defaults.set(skipped, forKey: "updateSkipped") } }
    private var noticed: String? { didSet { defaults.set(noticed, forKey: "updateNoticed") } }
    private var failed: String? { didSet { defaults.set(failed, forKey: "updateFailedVersion") } }      // 저절로 다시 설치하지 않을 버전
    private var ready: (update: PreparedUpdate, asked: Bool)?
    private let startedAt = Date()

    /// 메뉴 막대에 한 번 알린다.
    var onFound: ((String) -> Void)?
    /// 앱을 끝내고 새 버전으로 바꿀 준비가 됐다.
    var onReady: ((PreparedUpdate) -> Void)?

    init() {
        mode = defaults.string(forKey: "updateMode").flatMap(UpdateMode.init) ?? .notify
        interval = defaults.string(forKey: "updateInterval").flatMap(UpdateInterval.init) ?? .day
        checkedAt = defaults.object(forKey: "updateCheckedAt") as? Date
        next = defaults.object(forKey: "updateNext") as? Date ?? .distantPast
        skipped = defaults.string(forKey: "updateSkipped")
        noticed = defaults.string(forKey: "updateNoticed")
        failed = defaults.string(forKey: "updateFailedVersion")
        found = defaults.string(forKey: "updateFound").flatMap { ReleaseCheck.isNewer($0, than: AppDelegate.version) ? $0 : nil }
    }

    /// 지난번에 바꾸다가 되돌렸으면 알린다.
    func start() {
        guard let version = UpdateFiles.takeFailure() else { return }
        failed = version
        stage = .failed("새 버전 \(version)으로 바꾸지 못했거나 켜지지 않아 쓰던 버전으로 되돌렸습니다.")
        Log.shared.add("업데이트 되돌림: \(version)")
    }

    /// 1초에 한 번쯤 부른다. quiet: 지금 앱을 다시 켜도 방해되지 않는지.
    func tick(quiet: Bool) {
        if let ready, ready.asked || quiet {
            self.ready = nil
            return onReady?(ready.update) ?? ()
        }
        guard mode != .never, let project = AboutInfo.current.project, Date().timeIntervalSince(startedAt) > UpdateSchedule.first else { return }
        if result != .checking, !stage.isWorking, UpdateSchedule.isDue(next, now: Date(), interval) { return ask(project, asked: false) }
        if mode == .install, quiet, let found, found != failed, !stage.isWorking, ready == nil, Installer.canReplace { install(asked: false) }
    }

    /// 사용자가 눌러서 확인한다. 건너뛴 버전도 다시 보인다.
    func check() {
        guard result != .checking, let project = AboutInfo.current.project else { return }
        ask(project, asked: true)
    }

    private func ask(_ project: String, asked: Bool) {
        result = .checking
        ReleaseCheck.ask(project, current: AppDelegate.version) { [weak self] in self?.answered($0, asked: asked) }
    }

    private func answered(_ answer: ReleaseCheck, asked: Bool) {
        result = answer
        let known = [.latest, .none].contains(answer) || answer.version != nil
        if known { checkedAt = Date() }
        next = UpdateSchedule.next(after: Date(), interval, answered: known, chance: .random(in: 0...1))
        Log.shared.add("\(asked ? "최신 버전 확인" : "업데이트 자동 확인"): \(answer.text)")
        if known, answer.version == nil { found = nil }
        guard let version = answer.version else { return }
        if asked { skipped = nil }
        guard version != skipped else { return }
        found = version
        // 저절로 설치할 것이면 알리지 않는다. 설치할 수 없으면 알린다.
        let installs = mode == .install && version != failed && Installer.canReplace
        if !asked, !installs, noticed != version { noticed = version; onFound?(version) }
    }

    func skip() {
        guard let found else { return }
        Log.shared.add("업데이트 건너뜀: \(found)")
        skipped = found
        self.found = nil
        stage = .idle
        if result.version != nil { result = .idle }
    }

    func install(asked: Bool = true) {
        guard let version = found, let project = AboutInfo.current.project, !stage.isWorking, ready == nil else { return }
        stage = .working("새 버전 \(version)을 내려받는 중…")
        Log.shared.add("업데이트 내려받기: \(version)" + (asked ? "" : " (자동)"))
        Installer.prepare(project: project, version: version) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let update):
                Log.shared.add("업데이트 확인됨: 서명과 버전이 맞음")
                self.stage = .working(asked ? "앱을 다시 켭니다…" : "음악과 소리가 멈추면 앱을 다시 켭니다…")
                self.ready = (update, asked)
            case .failure(let error):
                self.fail(version, error.text)
            }
        }
    }

    /// 실패한 버전은 저절로 다시 설치하지 않는다. 사용자가 누르면 다시 해 본다.
    func fail(_ version: String, _ why: String) {
        failed = version
        stage = .failed("설치하지 못했습니다. \(why)")
        Log.shared.add("업데이트 실패: \(version), \(why)")
        if noticed != version { noticed = version; onFound?(version) }
    }

    var canInstall: Bool { Installer.canReplace }

    static func selfTest() -> Bool {
        let ok = UpdateMode(rawValue: "") == nil && UpdateMode.allCases.count == 3 && UpdateInterval.day.seconds < UpdateInterval.week.seconds
        print("\(ok ? "ok  " : "FAIL") 업데이트: 고를 수 있는 값")
        return ok
    }
}

/// 새 버전이 있을 때 할 수 있는 일. 일반 화면과 정보 창에서 함께 쓴다.
struct UpdateOffer: View {
    @ObservedObject var updater: Updater
    unowned let app: AppDelegate

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let version = updater.found {
                Label("새 버전 \(version)이 있습니다", systemImage: "arrow.down.circle.fill").font(.headline)
                HStack {
                    if updater.canInstall {
                        Button("설치") { updater.install() }.buttonStyle(.borderedProminent).disabled(updater.stage.isWorking)
                    }
                    Button("변경 내용 보기") { app.openRelease(version) }
                    Button("이 버전 건너뛰기") { updater.skip() }.disabled(updater.stage.isWorking)
                }
                .fixedSize()
                if !updater.canInstall {
                    Text("앱이 있는 폴더를 바꿀 수 없어 직접 설치해야 합니다. 변경 내용 페이지에서 내려받아 주세요.").font(.callout).foregroundStyle(.secondary)
                }
            }
            if updater.stage != .idle {
                HStack(spacing: 6) {
                    if updater.stage.isWorking { ProgressView().controlSize(.small) }
                    Text(updater.stage.text).font(.callout).foregroundStyle(updater.stage.isWorking ? Color.secondary : Color.orange)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 일반 화면의 업데이트 부분.
struct UpdateSection: View {
    @ObservedObject var updater: Updater
    unowned let app: AppDelegate

    var body: some View {
        Section {
            if updater.found != nil || updater.stage != .idle { UpdateOffer(updater: updater, app: app) }
            Picker("업데이트", selection: $updater.mode) {
                ForEach(UpdateMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if updater.mode != .never {
                Picker("확인 주기", selection: $updater.interval) {
                    ForEach(UpdateInterval.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            LabeledContent {
                Button("지금 확인") { updater.check() }.disabled(updater.result == .checking || updater.stage.isWorking)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("마지막 확인: " + (updater.checkedAt.map { $0.formatted(.dateTime.locale(Locale(identifier: "ko_KR")).month().day().hour().minute()) } ?? "아직 없음"))
                    if updater.result != .idle, updater.result.version == nil {
                        Text(updater.result.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        } header: {
            Text("업데이트")
        } footer: {
            Text(updater.mode == .install
                 ? "음악과 다른 소리를 방해하지 않을 때 설치하고 앱을 다시 켭니다. 업데이트할 때마다 macOS가 소리 측정 권한을 풀기 때문에, 다시 허용하기 전까지 다른 앱 소리에 음악을 멈추지 못합니다."
                 : "확인할 때 GitHub에 저장소 이름만 보냅니다. 업데이트를 설치하면 소리 측정 권한을 다시 허용해야 합니다.")
        }
    }
}
