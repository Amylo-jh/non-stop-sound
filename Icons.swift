import AppKit

/// 고를 수 있는 앱 아이콘. 그림을 icons 폴더에 넣고 여기에 한 줄을 더하면 늘어난다. 맨 앞이 기본값이다.
struct AppIcon: Identifiable, Equatable {
    let file: String
    let name: String
    var id: String { file }

    static let all = [
        AppIcon(file: "1-cat.png", name: "헤드폰 낀 고양이"),
        AppIcon(file: "5-puppy.png", name: "헤드폰 낀 강아지"),
        AppIcon(file: "6-hamster.png", name: "헤드폰 낀 햄스터"),
        AppIcon(file: "7-bunny.png", name: "헤드폰 낀 토끼"),
        AppIcon(file: "8-bear.png", name: "헤드폰 낀 곰"),
        AppIcon(file: "9-panda.png", name: "헤드폰 낀 판다"),
        AppIcon(file: "10-fox.png", name: "헤드폰 낀 여우"),
        AppIcon(file: "2-sunset-lp.png", name: "노을 LP"),
        AppIcon(file: "3-infinity.png", name: "네온 무한대"),
        AppIcon(file: "4-moon.png", name: "헤드폰 낀 달"),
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
