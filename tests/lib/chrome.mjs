// 버릴 프로필로 크롬을 화면 없이 띄우고 파이프로 조종한다. 개발자가 쓰는 크롬과 프로필은 건드리지 않는다.
import { spawn } from "node:child_process";
import { existsSync, mkdirSync } from "node:fs";
import { homedir } from "node:os";

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export function findChrome() {
  const name = "Google Chrome.app/Contents/MacOS/Google Chrome";
  const places = process.env.CHROME ? [process.env.CHROME] : [`/Applications/${name}`, `${homedir()}/Applications/${name}`];
  const found = places.find((p) => existsSync(p));
  if (!found) throw new Error("Google Chrome을 찾지 못했습니다. CHROME 환경 변수에 실행 파일 경로를 적어 주세요.");
  return found;
}

export async function launchChrome(profile) {
  mkdirSync(profile, { recursive: true });
  // 음소거(--mute-audio)를 하면 크롬이 탭에서 소리가 난다고 알리지 않는다. 대신 시험 소리를 거의 들리지 않게 만든다.
  const child = spawn(findChrome(), ["--headless=new", `--user-data-dir=${profile}`, "--remote-debugging-pipe",
    "--enable-unsafe-extension-debugging", "--no-first-run", "--no-default-browser-check", "--use-mock-keychain",
    "--autoplay-policy=no-user-gesture-required", "--disable-background-timer-throttling", "--window-size=1280,900", "about:blank"],
    { stdio: ["ignore", "ignore", "ignore", "pipe", "pipe"] });
  const exited = new Promise((resolve) => child.once("exit", resolve));
  let last = 0, buffer = Buffer.alloc(0);
  const waiting = new Map();
  child.stdio[3].on("error", () => {});
  child.stdio[4].on("data", (data) => {
    buffer = Buffer.concat([buffer, data]);
    for (let end; (end = buffer.indexOf(0)) >= 0;) {
      const message = JSON.parse(buffer.subarray(0, end));
      buffer = buffer.subarray(end + 1);
      const wait = waiting.get(message.id);
      if (!wait) continue;
      waiting.delete(message.id);
      if (message.error) wait.reject(new Error(message.error.message)); else wait.resolve(message.result);
    }
  });
  const send = (method, params = {}, sessionId) => new Promise((resolve, reject) => {
    const id = ++last;
    waiting.set(id, { resolve, reject });
    setTimeout(() => { if (waiting.delete(id)) reject(new Error(`크롬이 답하지 않음: ${method}`)); }, 8000).unref();
    child.stdio[3].write(JSON.stringify({ id, method, params, sessionId }) + "\0");
  });

  const open = async (url) => {
    const { targetId } = await send("Target.createTarget", { url });
    const { sessionId } = await send("Target.attachToTarget", { targetId, flatten: true });
    return {
      /** gesture: 사용자가 누른 것처럼 실행한다. */
      eval: async (expression, gesture = false) => {
        const { result, exceptionDetails } = await send("Runtime.evaluate",
          { expression, awaitPromise: true, returnByValue: true, userGesture: gesture }, sessionId);
        if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
        return result.value;
      },
      close: () => send("Target.closeTarget", { targetId }),
    };
  };

  // 개발자 모드가 꺼져 있으면 chrome.runtime.reload() 뒤에 확장이 꺼진다. 끌어다 놓은 확장을 쓰는 크롬은 늘 켜져 있다.
  const settings = await open("chrome://extensions");
  await sleep(700);
  await settings.eval("chrome.developerPrivate.updateProfileConfiguration({ inDeveloperMode: true }).then(() => 1)");
  await settings.close();

  return {
    open,
    loadExtension: (path) => send("Extensions.loadUnpacked", { path }),
    close: async () => {
      send("Browser.close").catch(() => {});
      await Promise.race([exited, sleep(3000)]);
      child.kill("SIGKILL");
      await exited;
    },
  };
}
