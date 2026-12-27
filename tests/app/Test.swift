import AppKit

// 시험용 앱에만 들어간다. 앱 옆 폴더에 놓인 파일이 시험 신호다.
let testBase = Bundle.main.bundleURL.deletingLastPathComponent()

func testHas(_ name: String) -> Bool {
    FileManager.default.fileExists(atPath: testBase.appendingPathComponent(name).path)
}

/// "other" 파일이 있으면 다른 앱이 소리를 내는 것으로 친다. 내용은 가장 큰 순간의 크기다.
func testOther() -> [Reading] {
    guard testHas("other") else { return [] }
    let text = try? String(contentsOf: testBase.appendingPathComponent("other"), encoding: .utf8)
    return [Reading(id: "other", name: "다른 앱", measure: .peak(text.flatMap(Float.init) ?? 0.5))]
}

/// "device2" 파일이 있으면 출력 기기가 바뀐 것으로 친다.
func testOutput() -> OutputDevice? {
    OutputDevice(uid: testHas("device2") ? "u2" : "u1", name: "시험 기기", kind: .other)
}

/// 메뉴 막대 알림을 밝은 배경과 어두운 배경에 그린다. 색마다 진할 때, 중간, 옅을 때, 사라지는 중.
func testFrames() -> NSImage {
    let sheet = NSImage(size: NSSize(width: 640, height: 260))
    sheet.lockFocus()
    let backgrounds = [NSColor(white: 0.93, alpha: 1), NSColor(srgbRed: 0.13, green: 0.16, blue: 0.21, alpha: 1)]
    let looks = [(1.0, 1.0), (0.5, 1.0), (0.0, 1.0), (1.0, 0.35)]
    for (column, background) in backgrounds.enumerated() {
        background.setFill()
        NSRect(x: column * 320, y: 0, width: 320, height: 260).fill()
        for (row, color) in [RGB.base, "#FFFFE0", "#101018"].enumerated() {
            for (i, look) in looks.enumerated() {
                NoticePlayer.image(icon: "pause.circle.fill", title: row == 1 ? "플레이리스트 끝" : "음악 일시정지됨",
                                   color: RGB(color)!, level: look.0, alpha: look.1)
                    .draw(at: NSPoint(x: column * 320 + 10 + (i % 2) * 150, y: 225 - row * 80 - (i / 2) * 32),
                          from: .zero, operation: .sourceOver, fraction: 1)
            }
        }
    }
    sheet.unlockFocus()
    return sheet
}

func testSave(_ data: Data?, _ name: String) {
    guard let data, let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: testBase.appendingPathComponent(name), options: .atomic)
}
