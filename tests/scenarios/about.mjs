// 정보 창과 최신 버전 확인. GitHub 대신 가짜 서버에 묻고, 브라우저는 열지 않는다.
export default async (t) => {
  const made = [];
  const shot = async (name, from) => { await t.sleep(900); made.push(await t.shot(name, from)); };
  const said = (text) => t.log().split("\n").filter((l) => l.includes("최신 버전 확인: ")).at(-1)?.includes(text);
  const count = () => t.count("최신 버전 확인: ");
  const press = async (label) => { t.signal("click", `${label}|0.5`); await t.sleep(700); };
  const ask = async (answer, wanted, label) => {
    t.github(answer);
    const before = count();
    await press("최신 버전 확인");
    t.ok(await t.until(() => count() === before + 1, 4000) && said(wanted), label);
  };
  const introduction = "맥에서 음악이 끊기지 않게 하는 앱을 만듭니다.";
  const full = { introduction, github: "https://github.com/example", repository: "example/app" };

  t.signal("light");
  t.signal("page-playback");
  t.signal("size-640x440");
  await t.sleep(800);
  await shot("sidebar-light-small");
  t.signal("dark");
  await shot("sidebar-dark-small");
  t.signal("light");

  t.about();
  t.signal("open-about");
  await shot("about-empty-light", "about");
  t.signal("click", "최신 버전 확인|0.5");
  t.ok(await t.until(() => t.log().includes("찾지 못함 최신 버전 확인"), 3000), "저장소를 비워 두면 확인 버튼이 없다");

  t.about(full);
  t.signal("update-never");
  await t.sleep(600);
  t.signal("open-about");
  await shot("about-full-light", "about");
  await press("GitHub 저장소");
  t.ok(t.log().includes("링크 열기 https://github.com/example/app\n"), "저장소를 연다");
  await press("개발자의 GitHub 프로필");
  t.ok(t.log().includes("링크 열기 https://github.com/example\n"), "아이콘을 누르면 개발자의 GitHub을 연다");
  await t.sleep(1500);
  t.ok(t.requests().length === 0, "확인하지 않음이면 창을 열어도 묻지 않는다");

  await ask({ body: '{"tag_name":"v0.1"}' }, "최신 버전입니다", "지금 것이 더 새로우면 최신이라고 한다");
  const [{ url, headers }] = t.requests();
  t.ok(url === "/repos/example/app/releases/latest" && headers["user-agent"] === "NonStopSound" && headers["accept-language"] === "en"
    && !headers.cookie && !headers.authorization, "저장소 이름만 보낸다");
  await ask({ status: 404, body: "{}" }, "아직 공개된 버전이 없습니다", "공개된 버전이 없는 것을 알린다");
  await ask({ status: 403, body: "{}" }, "잠시 요청을 받지 않습니다", "요청이 막힌 것을 알린다");
  await ask({ body: "<html>" }, "읽지 못했습니다", "깨진 답을 알린다");
  await ask({ status: 302, location: "http://localhost:9/elsewhere" }, "읽지 못했습니다", "다른 서버로 보내면 따라가지 않는다");
  await ask({ body: '{"tag_name":"v999.10","html_url":"https://example.com/bad"}' }, "새 버전이 있습니다 (999.10)", "새 버전을 알린다");
  await shot("about-newer-light", "about");
  await press("변경 내용 보기");
  t.ok(t.log().includes("링크 열기 https://github.com/example/app/releases/tag/v999.10\n") && !t.log().includes("example.com"), "답에 든 주소가 아니라 우리 저장소를 연다");

  // 창을 열면 스스로 확인한다.
  const looks = () => t.count("정보 창을 열어 새 버전 확인: ");
  const open = async () => { t.signal("close-about"); await t.sleep(500); t.signal("open-about"); await t.sleep(1500); };
  t.github({ body: '{"tag_name":"v0.1"}' });
  t.signal("update-notify");
  await t.sleep(600);
  await open();
  t.ok(looks() === 0, "방금 확인했으면 창을 열어도 다시 묻지 않는다");
  t.github({ body: '{"tag_name":"v0.1"}', delay: 2500 });
  t.signal("look-later");
  await t.sleep(600);
  const sent = t.requests().length;
  await open();
  await shot("about-checking-light", "about");
  await open();
  t.ok(await t.until(() => looks() === 1, 4000) && t.requests().length === sent + 1, "오래됐으면 스스로 확인하고, 확인하는 동안 닫았다 열어도 한 번만 묻는다");
  await shot("about-latest-light", "about");
  await open();
  t.ok(t.requests().length === sent + 1, "몇 분 안에 다시 열면 지난 답을 보인다");
  t.github({ body: '{"tag_name":"v999.11"}' });
  t.signal("update-install"); t.signal("look-later");
  await t.sleep(600);
  await open();
  t.signal("close-about"); t.signal("close-window");
  await t.sleep(4000);
  t.ok(looks() === 2 && t.log().includes("새 버전이 있습니다 (999.11)") && !t.log().includes("업데이트 내려받기"), "자동으로 설치여도 창을 열어 찾은 것은 설치하지 않는다");
  t.signal("update-never");
  await t.sleep(600);
  t.signal("open-about");
  await t.sleep(600);

  t.github({ body: "{}", delay: 14000 });
  const asked = t.requests().length, before = count(), started = Date.now();
  await press("최신 버전 확인");
  await press("최신 버전 확인");
  t.ok(await t.until(() => count() > before, 14000) && said("연결하지 못했습니다") && Date.now() - started < 12500, "10초 안에 답이 없으면 그만둔다");
  t.ok(t.requests().length === asked + 1, "확인하는 동안 다시 눌러도 한 번만 묻는다");
  t.about({ ...full, api: "http://127.0.0.1:1" });
  await ask({}, "연결하지 못했습니다", "연결할 수 없으면 알린다");
  await shot("about-offline-light", "about");

  t.about({ ...full, introduction: `${introduction}\n`.repeat(14).trim() });
  t.signal("dark");
  t.signal("open-about");
  await shot("about-long-dark", "about");
  t.about(full);
  t.signal("open-about");
  await shot("about-full-dark", "about");
  t.ok(made.every(Boolean), `그림 ${made.length}장을 build/screens에 남긴다`);
};
