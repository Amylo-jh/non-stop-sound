// 출력 기기 변경, 확장 연결 끊김, 자동 전환 껐다 켜기, 자동 재생 막힘.
export default async (t) => {
  const music = await t.playing();
  t.signal("device2");
  await t.sleep(300);
  await music.press();
  t.ok(await t.until(music.playing, 4000) && !t.log().includes("멈춰 둠"), "출력 기기가 바뀔 때 멈추면 이어서 튼다");
  await t.sleep(3500);
  await music.press();
  t.ok(await t.until(t.held, 4000), "한참 뒤 직접 멈추면 멈춰 둔다");
  await t.sleep(3200);

  const last = (text) => t.log().lastIndexOf(text);
  t.cutConnection();
  t.ok(await t.until(() => last("프로그램 연결 안 됨") > last("멈춰 둠"), 8000), "확장 연결이 끊긴다");
  t.ok(await t.until(() => last("프로그램 연결됨") > last("프로그램 연결 안 됨"), 35000), "다시 연결된다");
  t.ok(await t.staysPaused(music, 5000) && t.held(), "연결이 끊겼다 이어져도 멈춰 둔다");

  t.signal("toggle");
  await t.sleep(1500);
  t.signal("toggle");
  t.ok(await t.until(music.playing, 7000) && !t.held(), "자동 전환을 껐다 켜면 풀린다");
  await t.sleep(1500);
  await music.run("blocked = true; load(1, true)");
  t.ok(await t.until(() => t.log().includes("창을 한 번 클릭해"), 9000) && !t.held(), "자동 재생이 막히면 멈춰 두지 않고 안내한다");
};
