import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { after, afterEach, beforeEach, mock, test } from "node:test";
import { createApp, handleErrors } from "./app";

const EMAIL = "demo@example.com";
const PASSWORD = "correct horse battery";
const servers: Server[] = [];
let logs: string[] = [];
const consoleError = mock.method(console, "error", (...args: unknown[]) => {
  logs.push(args.map(String).join(" "));
});

beforeEach(() => {
  logs = [];
  process.env.NODE_ENV = "production";
  process.env.ALLOW_DEMO_AUTH = "true";
  process.env.DEMO_AUTH_EMAIL = EMAIL;
  process.env.DEMO_AUTH_PASSWORD = PASSWORD;
  delete process.env.TRUST_PROXY;
});

afterEach(() => {
  for (const server of servers.splice(0)) server.close();
});

after(() => consoleError.mock.restore());

type Send = (
  path: string,
  options?: { body?: unknown; headers?: Record<string, string> },
) => Promise<Response>;

/** A server with its own rate limits. A `body` makes the request a POST. */
async function start(): Promise<Send> {
  const app = createApp((line) => logs.push(line));
  app.get("/broken", () => {
    throw new Error("database password is hunter2");
  });
  app.use(handleErrors);
  const server = createServer(app).listen(0, "127.0.0.1");
  servers.push(server);
  await new Promise((resolve) => server.once("listening", resolve));
  const { port } = server.address() as AddressInfo;

  return (path, { body, headers } = {}) =>
    fetch(`http://127.0.0.1:${port}${path}`, {
      method: body === undefined ? "GET" : "POST",
      headers: { "Content-Type": "application/json", ...headers },
      body:
        body === undefined || typeof body === "string"
          ? body
          : JSON.stringify(body),
    });
}

function signIn(send: Send, headers?: Record<string, string>, more = {}) {
  return send("/api/auth/login", {
    body: { email: EMAIL, password: PASSWORD, ...more },
    headers,
  });
}

function cookieFrom(response: Response): string {
  return response.headers.getSetCookie()[0].split(";")[0];
}

async function userFor(send: Send, cookie: string) {
  const response = await send("/api/auth/me", { headers: { cookie } });
  assert.equal(response.status, 200);
  return (await response.json()).user;
}

test("signing in gives a protected cookie that identifies the visitor", async () => {
  const send = await start();
  const response = await signIn(send);
  assert.equal(response.status, 200);
  const cookie = response.headers.getSetCookie()[0];
  assert.match(cookie, /^__Host-displini_session=/);
  for (const flag of ["HttpOnly", "Secure", "SameSite=Strict", "Path=/"]) {
    assert.ok(cookie.includes(flag), flag);
  }
  assert.deepEqual(await userFor(send, cookieFrom(response)), { email: EMAIL });
});

test("nobody is signed in with a missing, made-up or malformed cookie", async () => {
  const send = await start();
  for (const value of ["", "made-up", "%", "a.b", "__proto__"]) {
    assert.equal(await userFor(send, `__Host-displini_session=${value}`), null);
  }
});

test("signing out ends the session, also for a copied cookie", async () => {
  const send = await start();
  const cookie = cookieFrom(await signIn(send));
  await send("/api/auth/logout", { body: {}, headers: { cookie } });
  assert.equal(await userFor(send, cookie), null);
});

test("signing in again replaces the session", async () => {
  const send = await start();
  const first = cookieFrom(await signIn(send));
  const second = cookieFrom(await signIn(send, { cookie: first }));
  assert.notEqual(first, second);
  assert.equal(await userFor(send, first), null);
  assert.deepEqual(await userFor(send, second), { email: EMAIL });
});

test("a session ends after a day, or after 30 when remembered", async (t) => {
  const send = await start();
  const short = cookieFrom(await signIn(send));
  const long = cookieFrom(await signIn(send, {}, { rememberMe: true }));
  const day = 24 * 60 * 60 * 1000;
  t.mock.timers.enable({ apis: ["Date"], now: Date.now() + day + 1000 });
  assert.equal(await userFor(send, short), null);
  assert.deepEqual(await userFor(send, long), { email: EMAIL });
  t.mock.timers.setTime(Date.now() + 29 * day);
  assert.equal(await userFor(send, long), null);
});

test("a wrong address and a wrong password look the same", async () => {
  const send = await start();
  const attempts = [
    { email: "someone@example.com", password: PASSWORD },
    { email: EMAIL, password: "x" },
    // As many characters as the right one, but more bytes.
    { email: EMAIL, password: "é".repeat(PASSWORD.length) },
  ];
  const answers = await Promise.all(
    attempts.map(async (body) => {
      const response = await send("/api/auth/login", { body });
      return [response.status, await response.text()];
    }),
  );
  assert.equal(answers[0][0], 401);
  assert.deepEqual(answers[1], answers[0]);
  assert.deepEqual(answers[2], answers[0]);
});

test("the demo sign-in is off in production unless it is allowed", async () => {
  delete process.env.ALLOW_DEMO_AUTH;
  const send = await start();
  assert.equal((await signIn(send)).status, 503);
});

test("invalid input is refused", async () => {
  const send = await start();
  for (const body of [
    {},
    [],
    { email: { $ne: null }, password: { $ne: null } },
    { email: "no address", password: "x" },
    { email: EMAIL, password: "x".repeat(129) },
  ]) {
    assert.equal((await send("/api/auth/login", { body })).status, 400);
  }
  const big = { email: EMAIL, password: "x".repeat(20_000) };
  assert.equal((await send("/api/auth/login", { body: big })).status, 413);
  const script = { email: "<script>alert(1)</script>@example.com" };
  const path = "/api/newsletter/subscribe";
  assert.equal((await send(path, { body: script })).status, 400);
});

test("guessing passwords is stopped, also with a made-up sender address", async () => {
  const send = await start();
  const statuses: number[] = [];
  for (let i = 0; i < 21; i++) {
    const response = await send("/api/auth/login", {
      body: { email: `user${i}@example.com`, password: "wrong" },
      // The last address is the one that the trusted proxy adds.
      headers: { "X-Forwarded-For": `10.0.0.${i}, 203.0.113.7` },
    });
    statuses.push(response.status);
  }
  assert.equal(statuses[19], 401);
  assert.equal(statuses[20], 429);
});

test("guessing one account's password from many addresses is stopped", async () => {
  const send = await start();
  const attempt = (i: number, password: string) =>
    send("/api/auth/login", {
      body: { email: EMAIL, password },
      headers: { "X-Forwarded-For": `203.0.113.${i}` },
    });
  for (let i = 0; i < 30; i++) {
    assert.equal((await attempt(i, "wrong")).status, 401);
  }
  assert.equal((await attempt(99, PASSWORD)).status, 429);
});

test("addresses in one IPv6 network count as one visitor", async () => {
  const send = await start();
  let status = 0;
  for (let i = 0; i < 11; i++) {
    const response = await send("/api/newsletter/subscribe", {
      body: { email: "reader@example.com" },
      headers: { "X-Forwarded-For": `2001:db8:1:2::${i + 1}` },
    });
    status = response.status;
  }
  assert.equal(status, 429);
});

test("another website can't make changes", async () => {
  const send = await start();
  const refused: Record<string, string>[] = [
    { "Sec-Fetch-Site": "cross-site" },
    { "Sec-Fetch-Site": "same-site" },
    { Origin: "https://evil.example" },
    { Origin: "null" },
  ];
  for (const headers of refused) {
    assert.equal((await signIn(send, headers)).status, 403);
  }
  const form = { "Content-Type": "application/x-www-form-urlencoded" };
  const body = `email=${EMAIL}&password=${PASSWORD}`;
  const response = await send("/api/auth/login", { body, headers: form });
  assert.equal(response.status, 400);
  assert.equal((await signIn(send, { "Sec-Fetch-Site": "same-origin" })).status, 200);
});

test("answers carry security headers", async () => {
  const send = await start();
  const { headers } = await send("/api/auth/me");
  const policy = headers.get("content-security-policy") ?? "";
  assert.match(policy, /script-src 'self' https:\/\/www\.googletagmanager\.com;/);
  assert.match(policy, /frame-ancestors 'none'/);
  assert.match(headers.get("strict-transport-security") ?? "", /max-age=31536000/);
  assert.equal(headers.get("x-content-type-options"), "nosniff");
  assert.equal(headers.get("cache-control"), "no-store");
  assert.equal(headers.get("access-control-allow-origin"), null);
  assert.equal(headers.get("x-powered-by"), null);
});

test("pages on Vercel get the same security headers", async () => {
  const { headers } = await (await start())("/api/auth/me");
  const file = new URL("../vercel.json", import.meta.url);
  const [everywhere] = JSON.parse(readFileSync(file, "utf8")).headers;
  assert.equal(everywhere.headers.length, 9);
  for (const { key, value } of everywhere.headers) {
    assert.equal(headers.get(key), value, key);
  }
});

test("errors and logs reveal nothing private", async () => {
  const send = await start();
  const broken = await send("/broken");
  assert.equal(broken.status, 500);
  assert.doesNotMatch(await broken.text(), /hunter2|at /);

  logs = [];
  const unreadable = await send("/api/auth/login", {
    body: `{"email":"${EMAIL}","password":"${PASSWORD}"`,
  });
  assert.equal(unreadable.status, 400);
  await userFor(send, cookieFrom(await signIn(send)));
  assert.ok(logs.some((line) => line.includes("/api/auth/me 200")));
  assert.doesNotMatch(logs.join("\n"), new RegExp(`${EMAIL}|${PASSWORD}`));
});

test("an unknown API address is an error, not a page", async () => {
  const send = await start();
  const response = await send("/api/admin");
  assert.equal(response.status, 404);
  assert.match(response.headers.get("content-type") ?? "", /json/);
});
