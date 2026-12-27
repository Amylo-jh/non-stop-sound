import Foundation

/// 가장 최근 줄만 정해진 크기까지 담는다.
struct LogBuffer {
    let limit: Int
    private(set) var lines: [String] = []
    private(set) var bytes = 0
    private(set) var total = 0          // 지금까지 들어온 줄 수. 버린 줄도 센다.

    init(limit: Int) { self.limit = limit }

    /// 자리가 모자라 버린 줄 수를 돌려준다.
    @discardableResult
    mutating func add(_ line: String) -> Int {
        lines.append(line)
        bytes += line.utf8.count + 1
        total += 1
        var dropped = 0
        while bytes > limit, dropped < lines.count - 1 {
            bytes -= lines[dropped].utf8.count + 1
            dropped += 1
        }
        lines.removeFirst(dropped)
        return dropped
    }

    func recent(_ count: Int) -> [String] { lines.suffix(count) }

    /// 지금까지 count줄을 이미 썼을 때, 아직 쓰지 않은 줄들.
    func lines(after count: Int) -> ArraySlice<String> {
        lines.suffix(max(0, min(lines.count, total - count)))
    }
}

/// 상태 변화를 메모리에 남기고, 설정에서 켜면 파일로도 저장한다. 곡 제목이나 탭 정보는 남기지 않는다.
final class Log: ObservableObject {
    static let shared = Log()
    static let defaultFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/NonStopSound")
    static let fileName = "NonStopSound.log"

    @Published private(set) var problem: String?
    /// 새 줄과, 그 때문에 앞에서 버린 줄 수를 알린다.
    var onAdd: ((String, Int) -> Void)?
    /// 화면의 최근 기록. 보이는 동안에만 들어 있다.
    var watchers: [ObjectIdentifier: (String) -> Void] = [:]

    private var buffer: LogBuffer
    /// 확인용으로 실행할 때만 쓴다. 설정과 상관없이 같은 줄을 이 파일에도 적는다.
    var copy: FileHandle?
    private var folder: URL?                    // nil이면 파일로 저장하지 않는다
    private var limit = 0
    private var saved: [String: Int] = [:]      // 파일 경로 -> 이미 쓴 줄 수
    private var failedAt = Date.distantPast
    private let clock: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.timeZone = .current
        return f
    }()

    init(memory: Int = 1_000_000) { buffer = LogBuffer(limit: memory) }

    var text: String { buffer.lines.map { $0 + "\n" }.joined() }

    func recent(_ count: Int) -> [String] { buffer.recent(count) }

    func add(_ text: String) {
        let line = "\(clock.string(from: Date())) \(text)"
        let dropped = buffer.add(line)
        onAdd?(line, dropped)
        watchers.values.forEach { $0(line) }
        copy?.write(Data((line + "\n").utf8))
        // 저장하지 못하는 동안에는 1분에 한 번만 다시 해 본다.
        if problem == nil || Date().timeIntervalSince(failedAt) > 60 { save() }
    }

    func configure(folder: URL?, limit: Int) {
        self.folder = folder
        self.limit = limit
        problem = nil
        save()
    }

    private func save() {
        guard let folder else { return }
        let file = folder.appendingPathComponent(Self.fileName)
        do {
            // 직접 고른 폴더가 없으면 분리된 디스크일 수 있으니 새로 만들지 않는다.
            if folder.standardizedFileURL == Self.defaultFolder.standardizedFileURL {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            if !FileManager.default.fileExists(atPath: file.path) {
                try Data().write(to: file, options: .withoutOverwriting)
            }
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            var size = try handle.seekToEnd()
            let new = Data(buffer.lines(after: saved[file.path] ?? 0).map { $0 + "\n" }.joined().utf8)
            if !new.isEmpty {
                try handle.write(contentsOf: new)
                size += UInt64(new.count)
            }
            saved[file.path] = buffer.total
            if size > limit {
                try Self.trimmed(Data(contentsOf: file), to: limit * 8 / 10).write(to: file, options: .atomic)
            }
            if problem != nil { problem = nil }
        } catch {
            failedAt = Date()
            problem = "이 폴더에 저장할 수 없습니다. 로그는 메모리에만 남습니다."
        }
    }

    /// 앞쪽 줄부터 통째로 버려 size 이하로 줄인다.
    static func trimmed(_ data: Data, to size: Int) -> Data {
        guard data.count > size else { return data }
        let cut = data.endIndex - size
        if cut > data.startIndex, data[cut - 1] == 0x0A { return Data(data[cut...]) }
        guard let newline = data[cut...].firstIndex(of: 0x0A) else { return Data() }
        return Data(data[(newline + 1)...])
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 로그: \(label)")
            if !passed { ok = false }
        }
        var b = LogBuffer(limit: 10)
        b.add("aaaa")
        check(b.add("bbbb") == 0 && b.bytes == 10, "한도까지는 버리지 않는다")
        check(b.add("cc") == 1 && b.lines == ["bbbb", "cc"], "넘치면 오래된 줄부터 버린다")
        check(b.recent(1) == ["cc"] && b.recent(9) == ["bbbb", "cc"], "최근 줄만 고른다")
        check(Array(b.lines(after: 2)) == ["cc"], "아직 쓰지 않은 줄만 고른다")
        check(b.lines(after: 3).isEmpty && b.lines(after: 0).count == 2, "버린 줄은 다시 쓰지 않는다")
        let data = Data("one\ntwo\nthree\n".utf8)
        check(trimmed(data, to: 14) == data, "작은 파일은 그대로 둔다")
        check(trimmed(data, to: 9) == Data("three\n".utf8), "줄 중간에서 자르지 않는다")
        check(trimmed(data, to: 10) == Data("two\nthree\n".utf8), "줄 경계에서는 그 줄을 남긴다")
        check(trimmed(data, to: 3).isEmpty, "한 줄도 들어가지 않으면 비운다")

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nonstopsound-test-\(UUID().uuidString)")
        let file = folder.appendingPathComponent(fileName)
        func content() -> [Substring] { ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n") }
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = Log(memory: 2000)
        log.add("1")
        log.configure(folder: folder, limit: 1000)
        check(log.problem != nil, "없는 폴더는 문제로 알린다")
        log.add("2")
        check(log.text.split(separator: "\n").count == 2, "저장하지 못해도 메모리에는 남는다")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        log.configure(folder: folder, limit: 1000)
        check(log.problem == nil && content().count == 2, "켜면 메모리에 있던 줄부터 쓴다")
        log.configure(folder: nil, limit: 1000)
        log.add("3")
        check(content().count == 2, "끄면 쓰지 않는다")
        log.configure(folder: folder, limit: 1000)
        check(content().map { $0.suffix(1) } == ["1", "2", "3"], "다시 켜도 겹치지 않는다")
        for i in 0..<100 { log.add("줄 \(i)") }
        let size = (try? Data(contentsOf: file).count) ?? 0
        check(size > 0 && size <= 1000 && content().last?.hasSuffix("줄 99") == true, "파일은 정한 용량을 넘지 않는다")
        return ok
    }
}
