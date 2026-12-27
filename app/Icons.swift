import AppKit

/// 고를 수 있는 앱 아이콘. 그림을 icons 폴더에 넣고 여기에 한 줄을 더하면 늘어난다. 맨 앞이 기본값이다.
struct AppIcon: Identifiable, Equatable {
    let file: String
    var id: String { file }
    var name: String {
        switch file {
        case "1-cat.png": return L("icon.cat")
        case "5-puppy.png": return L("icon.puppy")
        case "6-hamster.png": return L("icon.hamster")
        case "7-bunny.png": return L("icon.bunny")
        case "8-bear.png": return L("icon.bear")
        case "9-panda.png": return L("icon.panda")
        case "10-fox.png": return L("icon.fox")
        case "2-sunset-lp.png": return L("icon.sunset")
        case "3-infinity.png": return L("icon.infinity")
        case "4-moon.png": return L("icon.moon")
        default: return file
        }
    }

    static let all = [
        AppIcon(file: "1-cat.png"),
        AppIcon(file: "5-puppy.png"),
        AppIcon(file: "6-hamster.png"),
        AppIcon(file: "7-bunny.png"),
        AppIcon(file: "8-bear.png"),
        AppIcon(file: "9-panda.png"),
        AppIcon(file: "10-fox.png"),
        AppIcon(file: "2-sunset-lp.png"),
        AppIcon(file: "3-infinity.png"),
        AppIcon(file: "4-moon.png"),
    ]

    /// 그림이 실제로 들어 있는 아이콘만. 켤 때 한 번 읽는다.
    static let available: [(icon: AppIcon, image: NSImage)] = all.compactMap { icon in
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("icons/\(icon.file)"),
              let image = NSImage(contentsOf: url), image.isValid else { return nil }
        return (icon, image)
    }

    /// 저장된 선택. 그 그림이 없어졌으면 기본값을 쓴다.
    static func chosen(_ file: String?, from files: [String]) -> String? {
        files.first { $0 == file } ?? files.first
    }

    static func image(_ file: String?) -> NSImage? {
        let file = chosen(file, from: available.map(\.icon.file))
        return available.first { $0.icon.file == file }?.image
    }

    /// 실행 중인 앱의 아이콘만 바꾼다. 설치된 앱을 고치면 서명이 깨져 소리 측정 권한이 풀린다.
    static func apply(_ file: String?) {
        NSApp.applicationIconImage = image(file)
    }

    static func selfTest() -> Bool {
        let passed = chosen("b", from: ["a", "b"]) == "b" && chosen("없음", from: ["a", "b"]) == "a"
            && chosen(nil, from: ["a"]) == "a" && chosen("a", from: []) == nil && Set(all.map(\.file)).count == all.count
        print("\(passed ? "ok  " : "FAIL") 아이콘: 고른 그림이 없으면 기본값을 쓴다")
        return passed
    }
}
