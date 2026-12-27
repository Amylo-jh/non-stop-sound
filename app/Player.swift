import AppKit

/// 이어서 재생할 음악 앱.
enum MusicApp: String, CaseIterable {
    case youtube, spotify
    var name: String { self == .youtube ? "YouTube Music" : "Spotify" }
    /// 고르는 자리에 보일 이름. Spotify는 진짜 앱으로 시험하지 못했다.
    var title: String { self == .youtube ? name : L("common.testing", ["app": name]) }

    /// 지금 고른 앱. 상태를 알리는 글에 쓴다.
    static var current = MusicApp.youtube
}

/// 음악 앱의 지금 상태를 알려 주고 지시를 받는 쪽. 크롬 확장(Bridge)과 SpotifyPlayer가 있다.
protocol Player: AnyObject {
    /// 연결되어 있을 때만 값이 있다.
    var music: MusicState? { get }
    /// 이 상태를 확인한 때.
    var stateAt: Date { get }
    /// want: play, pause, none. start: 멈춰 있는 음악을 튼다. hurry: 다음 차례를 기다리지 않는다.
    func send(_ want: String, start: Bool, hurry: Bool)
}

extension Bridge: Player {}
