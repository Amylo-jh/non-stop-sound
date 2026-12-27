// 틀자마자 끝나는 곡 때문에 끝없이 되풀이하지 않는다.
export default async (t) => {
  const music = await t.playing();
  await music.run("broken = true");
  await music.finishList();
  t.ok(await t.until(t.held, 45000) && t.log().includes("다시 재생하지 못했습니다"), "틀자마자 끝나는 일이 되풀이되면 멈춰 두고 알린다");
  t.ok(t.count("플레이리스트 끝: 다시 재생합니다") === 3, "세 번까지만 다시 튼다");
  t.ok(await t.staysPaused(music, 4000), "더는 틀지 않는다");
};
