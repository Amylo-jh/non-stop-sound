// 예시 듣기. 지금 출력 기기로 -60 dB의 아주 작은 소리를 실제로 낸다.
export default async (t) => {
  const music = await t.playing();
  t.signal("watch-tone");
  t.signal("preview");
  t.ok(await t.until(music.paused, 2500), "예시를 듣는 동안 음악을 멈춘다");
  t.ok(await t.until(music.playing, 6000), "끝나면 이어 튼다");
  await t.sleep(1500);
  t.ok(!t.log().includes("멈춰 둠"), "직접 멈춘 것으로 보지 않는다");
  t.ok(t.log().includes("시험 소리: 재생 true"), "예시 소리가 실제로 났다");
  t.ok(!t.log().includes("나를 셈 true") && !t.log().includes("소리 시작"), "우리 소리를 다른 앱 소리로 세지 않는다");

  await music.press();
  await t.until(t.held, 4000);
  t.signal("preview");
  await t.sleep(400);
  t.ok(await t.staysPaused(music, 5000) && t.held(), "멈춰 둔 음악은 예시를 들어도 틀지 않는다");
  t.signal("toggle");
  await t.sleep(3000);
  t.signal("preview");
  t.ok(await t.staysPaused(music, 4500), "자동 전환이 꺼져 있고 멈춘 음악도 틀지 않는다");
  await music.press();
  await t.sleep(1500);
  t.ok(await music.playing(), "꺼진 동안 직접 틀 수 있다");
  t.signal("preview");
  t.ok(await t.until(music.paused, 2500), "꺼진 동안에도 예시를 들을 때 멈춘다");
  t.ok(await t.until(music.playing, 6000), "꺼진 동안에도 이어 튼다");
};
