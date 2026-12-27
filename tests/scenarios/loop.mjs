// 다시 읽어도 버전이 그대로면 되풀이해서 지시하지 않는다.
export default async (t) => {
  const live = `${t.base}/live`;
  t.copyExtension(live, { version: "1.5.9" });
  await t.load(live);
  await t.openMusic();
  const asked = () => t.count("새 버전을 다시 읽으라고 함");
  t.ok(await t.until(() => asked() === 1, 9000), "버전이 낮으면 다시 읽으라고 한다");
  t.ok(await t.until(() => t.log().includes("버전: 1.5.9 (크롬에서 새로고침 필요)"), 40000), "그래도 그대로면 화면에 알린다");
  await t.sleep(5000);
  t.ok(asked() === 1, "되풀이해서 지시하지 않는다");
};
