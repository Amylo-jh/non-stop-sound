import AppKit

/// 앱이 놓인 자리와 이 맥에 갖춰진 것. 내려받은 앱은 build.sh 없이 스스로 준비해야 한다.
enum Place {
    /// 크롬의 연결 파일은 앱의 위치를 가리킨다. 나중에 옮기거나 지울 곳에서 켜면 연결이 끊어진다.
    static func isInstalled(_ path: String, home: String) -> Bool {
        !path.contains("/AppTranslocation/") && (path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/"))
    }

    static var isReady: Bool { isInstalled(Bundle.main.bundlePath, home: NSHomeDirectory()) }

    static let chromePage = URL(string: "https://www.google.com/chrome/")!
    static var hasChrome: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: Switcher.chrome) != nil }

    /// 응용 프로그램 폴더가 아니면 옮기라고 알리고 끝낸다.
    static func askToMove() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("move.title")
        alert.informativeText = L("move.text")
        alert.addButton(withTitle: L("common.quit"))
        alert.addButton(withTitle: L("move.open_folder"))
        if alert.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications")) }
        NSApp.terminate(nil)
    }

    static func selfTest() -> Bool {
        let home = "/Users/a"
        let ok = ["/Applications/N.app", "/Applications/음악/N.app", "/Users/a/Applications/N.app"].allSatisfy { isInstalled($0, home: home) }
            && ["/Users/a/Downloads/N.app", "/Users/b/Applications/N.app", "/Volumes/N/N.app",
                "/private/var/folders/x/T/AppTranslocation/1/d/N.app"].allSatisfy { !isInstalled($0, home: home) }
        print("\(ok ? "ok  " : "FAIL") 앱 위치: 응용 프로그램 폴더에서만 쓴다")
        return ok
    }
}
