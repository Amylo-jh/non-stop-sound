// 처음 켠 사람이 보는 첫 설정. 단계마다 그림을 남긴다.
export const fresh = true;
export default async (t) => {
  const state = () => t.read("state.txt"), made = [];
  t.signal("watch-state");
  t.ok(await t.until(() => state().includes("안내 true 0"), 4000), "처음 켜면 언어부터 고른다");
  t.signal("light"); t.signal("size-640x440");
  for (const code of ["ko", "es"]) {
    t.signal("language", code);
    for (let step = 0; step < 8; step++) {
      t.signal("step", String(step));
      await t.sleep(900);
      made.push(await t.shot(`guide-${code}-${step}`));
    }
  }
  t.ok(state().includes("단축키 false"), "단축키는 고르기 전까지 꺼져 있다");
  t.signal("close-window");
  await t.sleep(900);
  t.signal("language", "ko");
  await t.sleep(900);
  t.signal("restart");
  t.ok(await t.until(() => t.secondLog().includes("앱 시작"), 12000) && await t.until(() => state().includes("안내 true 7"), 4000), "마치지 않으면 다음에도 보던 단계부터 잇는다");
  await t.sleep(1500);
  t.signal("click", "시작하기|0.5");
  t.ok(await t.until(() => state().includes("안내 false"), 3000) && t.settings().setupDone && Object.keys(t.settings().devices).length === 1, "시작하면 지금 기기로 동작한다");
  t.ok(made.every(Boolean), `그림 ${made.length}장을 build/screens에 남긴다`);
};
