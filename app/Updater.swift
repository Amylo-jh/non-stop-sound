import AppKit
import SwiftUI

/// 새 버전이 나오면 할 일. 일반 화면에서 고른다.
enum UpdateMode: String, CaseIterable {
    case install, notify, never
    var title: String {
        switch self {
        case .install: return L("update.mode_install")
        case .notify: return L("update.mode_notify")
        case .never: return L("update.mode_never")
        }
    }
}

enum UpdateInterval: String, CaseIterable {
    case day, week
    var title: String { self == .day ? L("update.daily") : L("update.weekly") }
    var seconds: TimeInterval { self == .day ? 86_400 : 7 * 86_400 }
}

/// 언제 다시 확인할지 정하는 규칙. chance는 0에서 1 사이로, 모두가 같은 때에 묻지 않게 조금씩 늦춘다.
enum UpdateSchedule {
    static let first: TimeInterval = 60             // 켜자마자 묻지 않는다
    static let retry: TimeInterval = 3600           // 연결하지 못했으면 한 시간 뒤에 다시 묻는다

    static func next(after now: Date, _ interval: UpdateInterval, answered: Bool, chance: Double) -> Date {
        answered ? now.addingTimeInterval(interval.seconds * (1 + 0.04 * chance)) : now.addingTimeInterval(retry * (1 + 0.5 * chance))
    }

    /// 정보 창을 열 때 새로 물을지. 몇 분 안에 다시 열면 지난 답을 보인다. GitHub은 한 시간에 60번까지만 답한다.
    static func asksOnOpen(_ mode: UpdateMode, askedAt: Date?, now: Date) -> Bool {
        mode != .never && askedAt.map { abs(now.timeIntervalSince($0)) >= 300 } != false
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
        check(asksOnOpen(.notify, askedAt: nil, now: now) && asksOnOpen(.install, askedAt: now, now: now.addingTimeInterval(300))
            && !asksOnOpen(.notify, askedAt: now, now: now.addingTimeInterval(299)) && !asksOnOpen(.never, askedAt: nil, now: now), "정보 창을 열면 확인하되 5분 안에는 다시 묻지 않는다")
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
    @Published var mode: UpdateMode { didSet { defaults.set(mode.rawValue, forKey: "updateMode"); if mode != oldValue { Log.shared.add(L("log.update_mode", ["mode": mode.title])) } } }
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
    /// 정보 창을 열어서 찾은 버전. 정한 때의 확인에서 다시 찾기 전에는 저절로 설치하지 않는다.
    private var looked: String? { didSet { defaults.set(looked, forKey: "updateLooked") } }
    var askedAt: Date?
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
        looked = defaults.string(forKey: "updateLooked")
        found = defaults.string(forKey: "updateFound").flatMap { ReleaseCheck.isNewer($0, than: AppDelegate.version) ? $0 : nil }
    }

    /// 지난번에 바꾸다가 되돌렸으면 알린다.
    func start() {
        guard let version = UpdateFiles.takeFailure() else { return }
        failed = version
        stage = .failed(L("update.rolled_back", ["version": version]))
        Log.shared.add(L("log.update_restored", ["version": version]))
    }

    /// 1초에 한 번쯤 부른다. quiet: 지금 앱을 다시 켜도 방해되지 않는지.
    func tick(quiet: Bool) {
        if let ready, ready.asked || quiet {
            self.ready = nil
            return onReady?(ready.update) ?? ()
        }
        guard mode != .never, let project = AboutInfo.current.project, Date().timeIntervalSince(startedAt) > UpdateSchedule.first else { return }
        if result != .checking, !stage.isWorking, UpdateSchedule.isDue(next, now: Date(), interval) { return ask(project, .schedule) }
        if mode == .install, quiet, let found, found != failed, found != looked, !stage.isWorking, ready == nil, Installer.canReplace { install(asked: false) }
    }

    /// 사용자가 눌러서 확인한다. 건너뛴 버전도 다시 보인다.
    func check() {
        guard result != .checking, let project = AboutInfo.current.project else { return }
        ask(project, .button)
    }

    /// 정보 창을 열 때 부른다. 보이기만 하고 알리거나 설치하지 않으며, 정한 때의 확인도 미루지 않는다.
    func look() {
        guard result != .checking, !stage.isWorking, let project = AboutInfo.current.project, UpdateSchedule.asksOnOpen(mode, askedAt: askedAt, now: Date()) else { return }
        ask(project, .window)
    }

    private enum Why { case schedule, button, window }

    private func ask(_ project: String, _ why: Why) {
        result = .checking
        askedAt = Date()
        ReleaseCheck.ask(project, current: AppDelegate.version) { [weak self] in self?.answered($0, why) }
    }

    private func answered(_ answer: ReleaseCheck, _ why: Why) {
        let asked = why == .button
        result = answer
        let known = [.latest, .none].contains(answer) || answer.version != nil
        if known { checkedAt = Date() }
        if why != .window { next = UpdateSchedule.next(after: Date(), interval, answered: known, chance: .random(in: 0...1)) }
        Log.shared.add("\(asked ? L("update.check_latest") : why == .window ? L("log.update_look") : L("log.update_check")): \(answer.text)")
        if known, answer.version == nil { found = nil }
        guard let version = answer.version else { return }
        if asked { skipped = nil }
        guard version != skipped else { return }
        if why != .window { looked = nil } else if found != version { looked = version }
        found = version
        guard why != .window else { return }
        // 저절로 설치할 것이면 알리지 않는다. 설치할 수 없으면 알린다.
        let installs = mode == .install && version != failed && Installer.canReplace
        if !asked, !installs, noticed != version { noticed = version; onFound?(version) }
    }

    func skip() {
        guard let found else { return }
        Log.shared.add(L("log.update_skip", ["version": found]))
        skipped = found
        self.found = nil
        stage = .idle
        if result.version != nil { result = .idle }
    }

    func install(asked: Bool = true) {
        guard let version = found, let project = AboutInfo.current.project, !stage.isWorking, ready == nil else { return }
        stage = .working(L("update.downloading", ["version": version]))
        Log.shared.add(asked ? L("log.update_download", ["version": version]) : L("log.update_download_auto", ["version": version]))
        Installer.prepare(project: project, version: version) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let update):
                Log.shared.add(L("log.update_verified"))
                self.stage = .working(asked ? L("update.reopening") : L("update.reopening_later"))
                self.ready = (update, asked)
            case .failure(let error):
                self.fail(version, error.text)
            }
        }
    }

    /// 실패한 버전은 저절로 다시 설치하지 않는다. 사용자가 누르면 다시 해 본다.
    func fail(_ version: String, _ why: String) {
        failed = version
        stage = .failed(L("update.failed", ["reason": why]))
        Log.shared.add(L("log.update_failed", ["version": version, "reason": why]))
        if noticed != version { noticed = version; onFound?(version) }
    }

    /// 고르는 값만 처음으로 되돌린다.
    func reset() { (mode, interval) = (.notify, .day) }

    /// 마지막으로 확인한 때.
    var checkedText: String {
        checkedAt.map { L("update.last", ["time": $0.formatted(.dateTime.locale(Language.current.locale).month().day().hour().minute())]) } ?? L("update.last_never")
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
                Label(L("update.found", ["version": version]), systemImage: "arrow.down.circle.fill").font(.headline)
                HStack {
                    if updater.canInstall {
                        Button(L("update.install")) { updater.install() }.buttonStyle(.borderedProminent).disabled(updater.stage.isWorking)
                    }
                    Button(L("update.changes")) { app.openRelease(version) }
                    Button(L("update.skip")) { updater.skip() }.disabled(updater.stage.isWorking)
                }
                .fixedSize()
                if !updater.canInstall {
                    Text(L("update.by_hand")).font(.callout).foregroundStyle(.secondary)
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
            Picker(L("update.title"), selection: $updater.mode) {
                ForEach(UpdateMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if updater.mode != .never {
                Picker(L("update.interval"), selection: $updater.interval) {
                    ForEach(UpdateInterval.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            LabeledContent {
                Button(L("update.check_now")) { updater.check() }.disabled(updater.result == .checking || updater.stage.isWorking)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(updater.checkedText)
                    if updater.result != .idle, updater.result.version == nil {
                        Text(updater.result.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        } header: {
            Text(L("update.title"))
        } footer: {
            Text(updater.mode == .install
                 ? L("update.install_about")
                 : L("update.notify_about"))
        }
    }
}
