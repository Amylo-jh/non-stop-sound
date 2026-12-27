import SwiftUI

/// 정보 창에 보일 개발자 소개와 저장소. 여기 세 줄만 채우면 된다. 비워 둔 것은 창에 보이지 않는다.
struct AboutInfo {
    var introduction = ""       // 개발자 소개. 여러 줄이어도 된다
    var github = "https://github.com/Amylo-jh"              // "https://github.com/이름"
    var repository = "Amylo-jh/non-stop-sound"              // "이름/저장소". 업데이트에도 쓴다

    static let current = AboutInfo()

    /// GitHub 주소가 맞을 때만 값이 있다.
    var link: URL? {
        guard let parts = URLComponents(string: github), parts.scheme == "https", parts.host == "github.com",
              parts.user == nil, parts.password == nil, parts.port == nil, parts.path.count > 1 else { return nil }
        return parts.url
    }

    /// "이름/저장소" 꼴일 때만 값이 있다.
    var project: String? {
        let parts = repository.split(separator: "/", omittingEmptySubsequences: false)
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.")
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && allowed.isSuperset(of: $0) }) else { return nil }
        return repository
    }

    /// GitHub의 답과 상관없이 늘 우리 저장소의 주소다.
    var page: URL? { project.flatMap { URL(string: "https://github.com/\($0)") } }
    func releasePage(_ version: String) -> URL? { page?.appendingPathComponent("releases/tag/v\(version)") }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 정보 창: \(label)")
            if !passed { ok = false }
        }
        func link(_ text: String) -> URL? { AboutInfo(github: text).link }
        func project(_ text: String) -> String? { AboutInfo(repository: text).project }
        check(link("https://github.com/someone")?.absoluteString == "https://github.com/someone", "GitHub 주소를 연다")
        check(["", "github.com/a", "http://github.com/a", "https://github.com", "https://github.com/", "https://github.com.example.com/a",
               "https://github.com@example.com/a", "https://a:b@github.com/a", "https://github.com:8443/a", "file:///etc/hosts"].allSatisfy { link($0) == nil },
              "GitHub이 아닌 주소는 보이지 않는다")
        check(project("some-one/my.app_1") != nil && ["", "a", "a/", "/a", "a/b/c", "a/..", "a b/c", "a/b?x", "a/b#c", "가/나"].allSatisfy { project($0) == nil },
              "이름/저장소 꼴만 저장소로 본다")
        check(AboutInfo(repository: "a/b").releasePage("1.2.0")?.absoluteString == "https://github.com/a/b/releases/tag/v1.2.0" && AboutInfo(repository: "").releasePage("1.2.0") == nil,
              "새 버전 주소는 정한 저장소로만 만든다")
        let now = AboutInfo.current
        check((now.github.isEmpty || now.link != nil) && (now.repository.isEmpty || now.project != nil), "채워 둔 주소와 저장소의 꼴이 맞다")
        return ok
    }
}

/// 정보 창의 내용.
struct AboutView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var updater: Updater
    unowned let app: AppDelegate

    var body: some View {
        let info = AboutInfo.current
        VStack(spacing: 14) {
            Image(nsImage: AppIcon.image(settings.icon) ?? NSApp.applicationIconImage).resizable().interpolation(.high)
                .frame(width: 96, height: 96).accessibilityHidden(true)
            VStack(spacing: 3) {
                Text("Non-Stop Sound").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text(L("about.version_build", ["version": AppDelegate.version, "build": AppDelegate.build])).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if !info.introduction.isEmpty { introduction(info.introduction) }
            HStack(spacing: 10) {
                if let page = info.page, let project = info.project {
                    Button { app.openLink(page) } label: { Text("github.com/\(project)").underline().foregroundStyle(Color.accentColor) }
                        .buttonStyle(.plain).help(L("about.open_repository")).accessibilityLabel(L("about.repository"))
                }
                if let link = info.link {
                    Button { app.openLink(link) } label: { Image(systemName: "person.crop.circle").font(.title3).contentShape(Rectangle()) }
                        .buttonStyle(.plain).help(L("about.developer", ["link": link.absoluteString])).accessibilityLabel(L("about.developer_short"))
                }
            }
            if info.project != nil { release }
            Text(L("about.license")).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 22)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 소개가 길면 창이 화면을 넘지 않게 안에서 넘겨 본다.
    @ViewBuilder private func introduction(_ text: String) -> some View {
        let words = Text(text).multilineTextAlignment(.center).textSelection(.enabled).frame(maxWidth: .infinity)
        if text.count > 200 || text.filter({ $0 == "\n" }).count > 6 {
            ScrollView { words.padding(.trailing, 8) }.frame(height: 150)
        } else {
            words.fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 확인하는 동안과 답이 온 뒤에 창의 크기가 바뀌지 않게 자리를 비워 둔다.
    private var release: some View {
        VStack(spacing: 8) {
            Group {
                if updater.found != nil || updater.stage != .idle { UpdateOffer(updater: updater, app: app) } else { state }
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            Button(L("update.check_latest")) { updater.check() }.controlSize(.small).disabled(updater.result == .checking || updater.stage.isWorking)
        }
    }

    private var state: some View {
        HStack(spacing: 6) {
            switch updater.result {
            case .checking: ProgressView().controlSize(.small)
            case .latest: Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.green).accessibilityHidden(true)
            case .offline, .limited, .unreadable: Image(systemName: "exclamationmark.triangle").foregroundStyle(Color.orange).accessibilityHidden(true)
            default: EmptyView()
            }
            Text(updater.result == .idle ? updater.checkedText : updater.result.text).font(.callout)
                .foregroundStyle(updater.result == .idle ? Color.secondary : Color.primary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 왼쪽 목록 아래의 줄. 정보 창을 연다.
struct AboutRow: View {
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        WideButton(label: L("about.title"), value: L("about.version", ["version": AppDelegate.version]), hovered: $model.overAbout) { app.showAbout() } content: {
            Image(systemName: "info.circle").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(L("about.title")).font(.subheadline).lineLimit(2).multilineTextAlignment(.leading)
                Text(L("about.version", ["version": AppDelegate.version])).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4).padding(.vertical, 6)
    }
}
