// 릴리스 서명. 비밀 키는 저장소 밖에 두고 화면에 보이지 않는다.
//   swift tools/signing.swift new 키파일          새 키를 만들고 공개 키를 보인다. 이미 있으면 그만둔다
//   swift tools/signing.swift public 키파일       공개 키를 보인다
//   swift tools/signing.swift sign 키파일 파일     파일.sig를 만든다
//   swift tools/signing.swift verify 공개키 파일   파일.sig가 맞는지 본다
import CryptoKit
import Foundation

func stop(_ text: String) -> Never { FileHandle.standardError.write(Data((text + "\n").utf8)); exit(1) }
let mark = "NSS-ED25519-" + "PRIVATE:"
let a = CommandLine.arguments

func key(_ path: String) -> Curve25519.Signing.PrivateKey {
    let mode = (try? FileManager.default.attributesOfItem(atPath: path)[.posixPermissions]) as? Int
    guard let mode else { stop("서명 키가 없습니다: \(path)") }
    guard mode & 0o077 == 0 else { stop("서명 키를 다른 사용자가 읽을 수 있습니다. 권한을 600으로 바꿔 주세요: \(path)") }
    guard let text = try? String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines), text.hasPrefix(mark),
          let raw = Data(base64Encoded: String(text.dropFirst(mark.count))), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw)
    else { stop("서명 키를 읽지 못했습니다: \(path)") }
    return key
}
func read(_ path: String) -> Data { (try? Data(contentsOf: URL(fileURLWithPath: path))) ?? { stop("파일이 없습니다: \(path)") }() }

switch (a.dropFirst().first, a.count) {
case ("new", 3):
    let new = Curve25519.Signing.PrivateKey(), folder = (a[2] as NSString).deletingLastPathComponent
    try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    // 있는 파일을 덮어쓰지 않고, 처음부터 본인만 읽을 수 있게 만든다.
    let file = open(a[2], O_WRONLY | O_CREAT | O_EXCL, 0o600)
    guard file >= 0 else { stop("키를 만들지 못했습니다. 이미 있으면 그대로 두세요: \(a[2])") }
    FileHandle(fileDescriptor: file, closeOnDealloc: true).write(Data((mark + new.rawRepresentation.base64EncodedString() + "\n").utf8))
    print(new.publicKey.rawRepresentation.base64EncodedString())
case ("public", 3): print(key(a[2]).publicKey.rawRepresentation.base64EncodedString())
case ("sign", 4):
    let signature = try key(a[2]).signature(for: read(a[3]))
    try Data((signature.base64EncodedString() + "\n").utf8).write(to: URL(fileURLWithPath: a[3] + ".sig"))
case ("verify", 4):
    guard let raw = Data(base64Encoded: a[2]), let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
          let signature = Data(base64Encoded: String(decoding: read(a[3] + ".sig"), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)),
          key.isValidSignature(signature, for: read(a[3])) else { stop("서명이 맞지 않습니다: \(a[3])") }
    print("서명 확인됨")
default: stop("쓰는 법은 이 파일의 맨 위에 있습니다")
}
