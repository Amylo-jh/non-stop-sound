// 기본값인 "처음부터 다시 재생".
export default async (t) => {
  const music = await t.playing();
  await music.finishList();
  await t.sleep(3000);
  t.ok(await music.paused(), "다음 곡이 이어지는지 먼저 기다린다");
  t.ok(await t.until(() => music.plays("a"), 5000), "끝나면 첫 곡부터 다시 튼다");
  await t.sleep(1500);
  t.ok(t.count("첫 곡부터 다시 재생함") === 1 && !t.log().includes("멈춰 둠"), "첫 곡부터 튼 것을 기록하고 멈춰 두지 않는다");

  await music.finishList();
  await t.sleep(800);
  const other = await t.openOther();
  await t.sleep(13000);
  t.ok(await music.paused() && !t.held(), "다른 탭 소리가 나는 동안에는 다시 틀지 않고, 실패로 세지도 않는다");
  await other.close();
  t.ok(await t.until(() => music.plays("a"), 9000), "소리가 그치면 처음부터 다시 튼다");
  await t.sleep(1500);
  await music.press();
  t.ok(await t.until(t.held, 4000) && t.log().includes("직접 멈췄습니다"), "그 뒤에도 직접 멈추면 멈춰 둔다");
};
