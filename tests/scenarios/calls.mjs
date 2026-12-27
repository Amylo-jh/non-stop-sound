// 마이크를 쓰는 동안 음악을 멈추고, 끝나면 고른 대로 이어서 튼다. 진짜 마이크는 쓰지 않는다.
export default async (t) => {
  const music = await t.playing();
  const zoom = "us.zoom.xos|Zoom", notes = "com.example.notes|메모";
  const state = () => t.read("state.txt");
  t.signal("watch-state");

  t.signal("mic", notes);
  await t.sleep(2500);
  t.ok(await music.playing(), "통화 앱이 아니면 마이크를 써도 멈추지 않는다");

  t.signal("mic", zoom);
  t.ok(await t.until(music.paused, 4000), "통화 앱이 마이크를 쓰면 멈춘다");
  t.ok(await t.until(() => state().includes("상태 마이크 사용 중: Zoom"), 2000), "어느 앱 때문인지 알려 준다");
  t.signal("light"); t.signal("page-playback");
  await t.sleep(900);
  t.ok(await t.shot("call-playback-light"), "재생 화면에도 보인다");
  t.signal("close-window");
  t.signal("other");
  await t.sleep(1200);
  t.clear("other");
  t.ok(await t.staysPaused(music, 5000), "통화하는 동안 다른 소리가 그쳐도 틀지 않는다");

  t.clear("mic");
  t.ok(await t.until(() => state().includes("막대 countdown 3") && !state().includes("막대 countdown 1 "), 2000), "끝나면 메뉴 막대에서 3부터 센다");
  const wide = state().match(/너비 (\d+)/)[1];
  t.signal("mic", zoom);
  t.ok(await t.until(() => state().includes("상태 마이크 사용 중"), 1500) && await t.staysPaused(music, 3500), "세는 동안 다시 쓰면 계속 멈춰 둔다");
  t.clear("mic");
  t.ok(await t.until(() => state().includes("countdown 1"), 4000) && state().match(/너비 (\d+)/)[1] === wide, "세는 동안 너비가 그대로다");
  t.ok(await t.until(music.playing, 3000), "3초 뒤에 이어서 튼다");

  t.signal("mic-end", "now");
  t.signal("mic", zoom);
  await t.until(music.paused, 4000);
  t.clear("mic");
  t.ok(await t.until(music.playing, 2000), "바로 이어서 재생");

  t.signal("mic-end", "manual");
  t.signal("mic", zoom);
  await t.until(music.paused, 4000);
  t.clear("mic");
  t.ok(await t.staysPaused(music, 5000) && t.held(), "직접 틀 때까지 멈춤");
  t.signal("replay");
  t.ok(await t.until(music.playing, 3000), "음악 다시 재생을 고르면 이어진다");
  t.signal("mic-end", "delay");

  // 크롬이 마이크를 쓰는 것은 통화 사이트가 열려 있을 때만 통화다.
  t.signal("mic", "com.google.Chrome|Google Chrome");
  await t.sleep(2500);
  t.ok(await music.playing(), "통화 사이트가 없으면 크롬이 마이크를 써도 멈추지 않는다");
  const call = await t.open("call.localhost");
  t.ok(await t.until(music.paused, 5000), "통화 사이트가 열려 있으면 멈춘다");
  await call.eval("location.href = 'about:blank'; 1");
  t.ok(await t.until(music.playing, 9000), "통화 사이트를 떠나면 이어진다");

  // 마이크를 늘 열어 두는 앱은 화면에서 바로 뺄 수 있다.
  t.signal("mic-mode", "any");
  t.signal("mic", "com.apple.finder|Finder");
  t.ok(await t.until(music.paused, 4000), "어떤 앱이든: 통화 앱이 아니어도 멈춘다");
  t.signal("page-calls");
  await t.sleep(900);
  await t.shot("call-any-light");
  t.signal("mic-exclude");
  t.ok(await t.until(music.playing, 9000), "이 앱은 빼기를 누르면 이어진다");
  const before = t.count("마이크 사용");
  t.signal("countdown");
  t.ok(await t.until(() => state().includes("막대 countdown 3"), 2000) && await music.playing() && t.count("마이크 사용") === before, "미리 보기는 음악을 건드리지 않는다");
};
