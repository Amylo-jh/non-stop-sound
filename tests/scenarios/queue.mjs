// 곡이 바뀌는 것과 플레이리스트가 끝난 것을 구분하고, "멈추고 알려 주기"를 따른다.
export default async (t) => {
  t.signal("end-stop");
  const music = await t.playing();
  const untouched = () => !t.log().includes("멈춰 둠");

  await music.run("nearEnd()");
  t.ok(await t.until(() => music.plays("b"), 4000), "곡이 저절로 넘어간다");
  await t.sleep(1500);
  await music.run("load(0, true)");
  await t.sleep(2500);
  t.ok(await music.plays("a") && untouched(), "곡을 바꿔도 멈춰 두지 않는다");
  await music.run("gap = 2500; nearEnd()");
  t.ok(await t.until(() => music.plays("b"), 6000) && untouched(), "다음 곡이 2.5초 늦어도 멈춰 두지 않는다");
  await t.sleep(1300);
  await music.run("ask(true); video.pause()");
  t.ok(await t.until(music.playing, 4000) && !t.held(), "계속 듣는지 묻는 창에는 계속 재생한다");
  await music.run("ask(false)");
  await t.sleep(1300);

  await music.finishList();
  t.ok(await t.until(t.held, 9000) && t.log().includes("멈춰 둠: 플레이리스트를 끝까지"), "플레이리스트 끝에서 멈춰 둔다");
  t.ok(await t.staysPaused(music, 5000), "마지막 곡을 되풀이하지 않는다");
  t.signal("replay");
  t.ok(await t.until(() => music.plays("a"), 4000), "다시 재생하면 첫 곡부터 튼다");
  await t.sleep(1500);
  t.ok(!t.held(), "다시 재생한 뒤 멈춰 두지 않는다");

  await music.finishList();
  t.ok(await t.until(t.held, 9000), "다시 끝나면 또 멈춰 둔다");
  t.signal("end-restart");
  t.ok(await t.until(() => music.plays("a"), 4000) && !t.held(), "멈춰 둔 동안 다시 재생으로 바꾸면 바로 튼다");
};
