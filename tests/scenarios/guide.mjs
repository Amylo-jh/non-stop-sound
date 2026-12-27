// 첫 설정 다시 하기와 설정 초기화. 구경만 하고 닫으면 저장된 설정이 하나도 바뀌지 않아야 한다.
export default async (t) => {
  const state = () => t.read("state.txt"), same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  const without = (all, ...keys) => Object.fromEntries(Object.entries(all).filter(([key]) => !keys.includes(key)));
  /** 저장된 설정이 처음과 똑같아졌는지. 마지막으로 본 화면만 뺀다. */
  const restored = () => t.until(() => same(without(t.settings(), "page"), without(before, "page")), 3000);
  const press = async (label) => { t.signal("click", `${label}|0.5`); await t.sleep(900); };
  /** 물어보는 창을 띄우고 단추를 누른다. 앞의 창이 사라지기 전에 누르면 헛누른다. */
  const answer = async (signal, label, picture) => {
    await t.until(() => state().includes("알림창 false"), 3000);
    t.signal(signal);
    await t.until(() => state().includes("알림창 true"), 3000);
    await t.sleep(700);
    if (picture) await t.shot(picture, "alert");
    await press(label);
    await t.until(() => state().includes("알림창 false"), 3000);
  };
  t.signal("watch-state");
  t.signal("main-30");
  await t.sleep(2500);
  const before = t.settings();

  t.signal("light"); t.signal("size-640x440"); t.signal("page-general");
  await t.sleep(900);
  await answer("ask-guide", "취소", "alert-guide");
  t.ok(state().includes("안내 false"), "취소하면 열지 않는다");
  await answer("ask-guide", "다시 하기");
  t.ok(await t.until(() => state().includes("안내 true 0"), 3000), "언어부터 보인다");
  // 뒤에 있던 창의 첫 클릭은 앞으로 오는 데 쓰일 수 있어, 넘어가지 않으면 한 번 더 누른다.
  for (let step = 1; step < 8; step++) for (let i = 0; i < 2 && !state().includes(`안내 true ${step}`); i++) {
    await press(step === 3 || step === 5 ? "나중에 하기" : "다음");
  }
  t.ok(state().includes("안내 true 7"), "끝까지 넘겨 볼 수 있다");
  await press("이전");
  t.ok(state().includes("안내 true 6"), "이전으로 돌아간다");
  t.signal("close-window");
  await t.until(() => state().includes("안내 false"), 3000);
  t.ok(await restored(), "구경만 하고 창을 닫으면 설정이 똑같다");

  t.signal("guide");
  await t.sleep(600);
  t.signal("language", "es"); t.signal("mic-mode", "any"); t.signal("hotkey-on"); t.signal("own-40"); t.signal("spotify-choose");
  t.ok(await t.until(() => state().includes("제목 Acerca de") && state().includes("음악 앱 spotify"), 3000), "언어를 고르면 바로 바뀐다");
  await press("Cerrar sin cambios");
  t.ok(await t.until(() => state().includes("안내 false") && state().includes("음악 앱 youtube"), 3000) && await restored(), "바꿨어도 끝내지 않고 닫으면 모두 되돌린다");

  // 권한 때문에 다시 켤 때는 같은 단계부터 잇는다.
  t.signal("guide");
  await t.sleep(600);
  t.signal("mic-mode", "any"); t.signal("step", "4");
  await t.sleep(900);
  t.signal("restart");
  t.ok(await t.until(() => t.secondLog().includes("앱 시작"), 12000) && await t.until(() => state().includes("안내 true 4") && t.settings().micMode === "any", 6000), "다시 켜기 뒤에 보던 단계로 돌아온다");
  t.signal("close-window");
  t.ok(await t.until(() => state().includes("안내 false"), 3000) && await restored(), "그 뒤에 닫아도 처음 설정으로 돌아간다");

  // 보던 중에 앱이 갑자기 꺼져도 다음에 켤 때 되돌리고, 다시 보이지 않는다.
  t.signal("guide");
  await t.sleep(600);
  t.signal("mic-mode", "off");
  await t.sleep(900);
  t.crash();
  await t.sleep(1500);
  t.reopen();
  t.ok(await t.until(() => t.secondLog().includes("앱 시작"), 6000) && await t.until(() => state().includes("안내 false"), 4000) && await restored(), "보던 중에 꺼지면 되돌리고 저절로 다시 열리지 않는다");

  t.signal("guide");
  await t.sleep(600);
  t.signal("mic-mode", "any"); t.signal("step", "7");
  await t.sleep(900);
  await press("시작하기");
  t.ok(await t.until(() => state().includes("안내 false"), 3000) && t.settings().micMode === "any" && !("guideBackup" in t.settings()), "끝까지 마치면 고른 값이 남는다");

  t.signal("size-640x1250"); t.signal("page-general");
  await t.sleep(900);
  await answer("ask-reset", "취소", "alert-reset");
  t.ok(t.settings().micMode === "any", "취소하면 그대로다");
  await answer("ask-reset", "초기화");
  await t.sleep(1200);
  const now = t.settings();
  t.ok(now.micMode !== "any" && now.sensitivity !== -30 && now.setupDone && !now.language && state().includes("안내 false"), "초기화하면 처음 값으로 돌아가고 첫 설정은 다시 하지 않는다");
};
