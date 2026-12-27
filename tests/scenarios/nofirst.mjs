// 재생 목록에서 첫 곡을 찾지 못하는 경우.
export default async (t) => {
  const music = await t.playing();
  await music.run('document.querySelector("ytmusic-player-queue").remove()');
  await music.finishList();
  t.ok(await t.until(music.paused, 3000), "마지막 곡이 끝난다");
  t.ok(await t.until(() => music.plays("c"), 9000), "첫 곡을 찾지 못하면 마지막 곡을 다시 튼다");
  t.ok(await t.until(() => t.count("마지막 곡을 다시") === 1, 3000) && !t.held(), "어느 곡부터 틀었는지 기록한다");
};
