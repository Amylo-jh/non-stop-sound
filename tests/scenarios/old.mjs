// 앱만 올리고 크롬에서 새로고침하지 않아 예전 확장이 도는 경우. fixtures의 확장은 앱 1.5까지 쓰던 1.0이다.
export default async (t) => {
  t.copyExtension(`${t.base}/old`, { from: `${t.root}/tests/fixtures/extension-1.0` });
  await t.load(`${t.base}/old`);
  const music = await t.openMusic();
  t.ok(await t.until(music.playing, 12000), "예전 확장도 음악을 튼다");
  t.ok(t.log().includes("1.5 이하 (크롬에서 새로고침 필요)"), "예전 확장을 알아본다");
  await t.sleep(1300);
  await music.press();
  t.ok(await t.until(music.playing, 4000) && !t.held(), "예전처럼 바로 다시 튼다");
  await music.finishList();
  await t.sleep(2500);
  const now = await music.look();
  t.ok(now.song === "c" && !now.paused && now.time < 5, "예전처럼 마지막 곡을 되풀이한다");
  t.ok(!t.log().includes("다시 읽으라고 함"), "예전 확장에는 다시 읽으라고 하지 않는다");
};
