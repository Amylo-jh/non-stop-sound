// 사용법: swift tools/extension-icons.swift icons/1-cat.png extension/icons
// 앱 아이콘 둘레의 투명한 여백을 잘라 크롬 확장 아이콘(16, 32, 48, 128)을 만든다. 작은 크기에서도 그림이 보이게 한다.
import AppKit

func fail(_ text: String) -> Never { FileHandle.standardError.write(Data((text + "\n").utf8)); exit(1) }

func canvas(_ size: Int) -> CGContext {
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    return c
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else { fail("사용법: swift tools/extension-icons.swift 그림.png 저장할폴더") }
guard let source = NSImage(contentsOfFile: arguments[1])?.cgImage(forProposedRect: nil, context: nil, hints: nil),
      source.width == source.height else { fail("정사각형 그림을 읽지 못했습니다: \(arguments[1])") }

// 그림자는 여백으로 보고, 반 넘게 불투명한 곳만 그림으로 센다.
let side = source.width
let full = canvas(side)
full.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
let pixels = full.data!.assumingMemoryBound(to: UInt8.self)
var left = side, right = -1, top = side, bottom = -1
for y in 0..<side {
    for x in 0..<side where pixels[(y * side + x) * 4 + 3] > 127 {
        left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
    }
}
guard right >= left else { fail("그림이 비어 있습니다") }
let length = min(side, max(right - left, bottom - top) + 1)
let x = min(max(0, (left + right + 1 - length) / 2), side - length)
let y = min(max(0, (top + bottom + 1 - length) / 2), side - length)
let cut = full.makeImage()!.cropping(to: CGRect(x: x, y: y, width: length, height: length))!

let folder = URL(fileURLWithPath: arguments[2])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 48, 128] {
    // 한 번에 많이 줄이면 거칠어지므로 반씩 줄인다.
    var image = cut
    while image.width > size * 2 {
        let half = canvas(image.width / 2)
        half.draw(image, in: CGRect(x: 0, y: 0, width: half.width, height: half.width))
        image = half.makeImage()!
    }
    let last = canvas(size)
    last.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    try NSBitmapImageRep(cgImage: last.makeImage()!).representation(using: .png, properties: [:])!
        .write(to: folder.appendingPathComponent("\(size).png"))
}
print("확장 아이콘을 만들었습니다: \(arguments[2]) (그림 \(length)/\(side))")
