// 폴더에 더 새로운 확장이 설치되면 스스로 다시 읽는다.
export default async (t) => {
  const live = `${t.base}/live`;
  t.copyExtension(`${t.base}/ext`, { version: "999.0" });
  t.copyExtension(live, { version: "999.0" });
  await t.load(live);
  const music = await t.openMusic();
  t.ok(await t.until(() => t.log().includes("버전: 999.0"), 6000), "예전 버전으로 연결된다");
  // 앱은 확장을 새로 연결할 때만 폴더의 버전을 읽는다. 크롬이 읽을 폴더를 먼저 바꾸고 연결을 끊는다.
  t.copyExtension(live, { version: "999.1" });
  t.copyExtension(`${t.base}/ext`, { version: "999.1" });
  t.cutConnection();
  t.ok(await t.until(() => t.log().includes("버전: 999.1"), 45000), "스스로 다시 읽어 새 버전이 된다");
  t.ok(t.count("새 버전을 다시 읽으라고 함") === 1, "한 번만 지시한다");
  t.ok(await t.until(music.playing, 9000), "다시 읽은 뒤에도 음악을 튼다");
};
