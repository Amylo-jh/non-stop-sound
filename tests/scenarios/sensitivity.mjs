// 소리 민감도와 앱별 기준. 다른 앱 소리는 흉내 낸 값이다.
export default async (t) => {
  const music = await t.playing();
  t.signal("other", "0.02");
  t.ok(await t.until(music.paused, 5000), "기본값(-60 dB)에서는 -34 dB 소리에 멈춘다");
  t.ok(t.log().includes("규칙 1초 이상, -60 dB 이상"), "멈춘 까닭에 기준을 적는다");
  t.signal("main-30");
  t.ok(await t.until(music.playing, 7000), "기준을 -30 dB로 올리면 같은 소리에 반응하지 않는다");
  await t.sleep(1500);
  t.signal("own-40");
  t.ok(await t.until(music.paused, 5000), "그 앱만 -40 dB로 낮추면 다시 멈춘다");
  await t.sleep(1300);
  t.signal("own-off");
  t.ok(await t.until(music.playing, 7000), "기본값을 따르게 하면 다시 튼다");
  await t.sleep(1500);
  t.ok(["소리 민감도: -60 dB -> -30 dB 이상", "앱별 민감도: 다른 앱 -40 dB 이상", "다른 앱 기본값 따름"].every((l) => t.log().includes(l)), "바뀐 기준을 적는다");
  t.ok(!t.log().includes("멈춰 둠"), "멈춰 두기로 보지 않는다");
};
