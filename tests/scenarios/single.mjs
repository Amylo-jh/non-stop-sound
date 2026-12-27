// 짧은 한 곡이라도 끝까지 나오면 계속 되풀이한다.
export default async (t) => {
  const music = await t.playing();
  await music.run("short = true; songs.length = 1; load(0, true)");
  t.ok(await t.until(() => t.count("플레이리스트 끝: 다시 재생합니다") >= 5, 60000), "3초짜리 한 곡도 계속 되풀이한다");
  t.ok(!t.log().includes("멈춰 둠") && !t.log().includes("번째)"), "실패로 세지 않는다");
};
