// 직접 멈춘 음악은 멈춰 두고, 우리가 멈춘 음악은 이어 튼다.
export default async (t) => {
  const music = await t.playing();
  t.ok(true, "켜면 음악을 튼다");
  await music.press();
  t.ok(await t.until(t.held, 4000), "직접 멈추면 멈춰 둔다");
  t.ok(await music.paused(), "그사이 다시 틀지 않았다");

  const first = await t.openOther();
  t.ok(await t.until(() => t.log().includes("소리 시작: Google Chrome"), 6000), "앱이 다른 탭 소리를 안다");
  await t.sleep(1500);
  await first.close();
  t.ok(await t.staysPaused(music, 6000), "다른 탭 소리가 났다 그쳐도 멈춰 있다");
  t.signal("other");
  await t.sleep(2000);
  t.clear("other");
  t.ok(await t.staysPaused(music, 4500), "다른 앱 소리가 났다 그쳐도 멈춰 있다");

  await music.press();
  t.ok(await t.until(() => !t.held(), 3000), "페이지에서 틀면 풀린다");
  await t.sleep(1200);
  const second = await t.openOther();
  t.ok(await t.until(music.paused, 5000), "다른 탭 소리에 우리가 멈춘다");
  await t.sleep(1500);
  t.ok(!t.held(), "우리가 멈춘 것은 직접 멈춘 것이 아니다");
  await second.close();
  t.ok(await t.until(music.playing, 8000), "우리가 멈춘 음악은 이어진다");

  await t.sleep(1500);
  await music.press();
  t.ok(await t.until(t.held, 4000), "다시 직접 멈춘다");
  t.signal("replay");
  t.ok(await t.until(music.playing, 3000), "음악 다시 재생으로 튼다");
  t.ok(!t.held(), "멈춰 두기가 끝났다");
};
