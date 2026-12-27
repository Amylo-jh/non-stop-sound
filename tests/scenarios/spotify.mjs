// Spotify를 이어 틀 앱으로 고른 경우. 진짜 Spotify가 아니라 "spotify" 파일로 흉내 낸다.
export default async (t) => {
  const song = { position: 50, duration: 200, id: "spotify:track:1", title: "곡", error: 0 };
  const put = (values) => t.signal("spotify", JSON.stringify({ state: "paused", ...song, ...values }));
  const now = () => JSON.parse(t.read("spotify") || "{}").state;
  const orders = () => t.read("spotify.log").trim().split("\n").filter(Boolean);
  const state = () => t.read("state.txt");
  t.signal("watch-state");
  t.signal("spotify-choose");
  t.ok(await t.until(() => state().includes("상태 Spotify 앱이 없음"), 3000), "설치되지 않은 것을 알려 준다");
  put({ error: -1743 });
  t.ok(await t.until(() => state().includes("상태 Spotify 제어가 허용되지 않음"), 4000) && !orders().length, "권한이 없으면 알려 준다");
  put();
  t.ok(await t.until(() => now() === "playing", 12000), "확장 없이도 조용하면 튼다");
  t.signal("other");
  t.ok(await t.until(() => now() === "paused", 4000), "다른 소리가 나면 멈춘다");
  t.clear("other");
  t.ok(await t.until(() => now() === "playing", 8000), "그치면 이어서 튼다");
  await t.sleep(1500);
  const count = orders().length;
  put({ position: 60 });
  t.ok(await t.until(() => t.log().includes("Spotify에서 직접 멈췄습니다"), 5000), "직접 멈춘 것을 알아본다");
  await t.sleep(4000);
  t.ok(now() === "paused" && orders().length === count, "직접 멈춘 것은 다시 틀지 않는다");
  put({ state: "playing", position: 198.5 });
  await t.until(() => !t.held(), 4000);
  await t.sleep(1500);
  put({ position: 0 });
  t.ok(await t.until(() => t.log().includes("플레이리스트 끝: 다시 재생합니다") && now() === "playing", 8000), "끝나면 다시 튼다");
  t.signal("mic", "us.zoom.xos|Zoom");
  t.ok(await t.until(() => now() === "paused", 5000), "통화하면 멈춘다");
  t.clear("mic");
  t.ok(await t.until(() => now() === "playing", 9000), "끝나면 이어서 튼다");

  // 고르지 않은 YouTube Music은 다른 소리다.
  await t.load();
  const music = await t.openMusic();
  await t.sleep(1500);
  await music.press();
  t.ok(await t.until(() => now() === "paused", 6000) && await music.playing(), "YouTube Music에서 소리가 나면 Spotify를 멈춘다");
  await music.press();
  t.ok(await t.until(() => now() === "playing", 9000) && await music.paused(), "그치면 Spotify만 이어서 튼다");
  t.signal("light"); t.signal("page-status");
  await t.sleep(900);
  t.ok(await t.shot("spotify-status-light"), "연결 및 권한 화면을 그림으로 남긴다");
};
