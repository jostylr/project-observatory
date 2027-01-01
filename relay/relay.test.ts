import { test, expect, beforeEach, afterEach } from "bun:test";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createRelay } from "./server";
import { client, check } from "./client";

const worker = "a".repeat(64),
  viewer = "b".repeat(64),
  one = "1".repeat(40),
  two = "2".repeat(40);
let time = 1000,
  dir: string,
  r: ReturnType<typeof createRelay>;
function start() {
  return createRelay(join(dir, "db"), worker, viewer, () => time);
}
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "relay-"));
  time = 1000;
  r = start();
});
afterEach(() => {
  r.close();
  rmSync(dir, { force: true, recursive: true });
});
const poll = (sha: string) =>
  r.poll((async () => Response.json({ sha })) as typeof fetch);
function call(path: string, token: string, body?: object) {
  return r.app.request(path, {
    headers: {
      Authorization: "Bearer " + token,
      "Content-Type": "application/json",
    },
    method: body ? "POST" : "GET",
    body: body ? JSON.stringify(body) : undefined,
  });
}
const status = async () => (await call("/status", viewer)).json();
const claim = async () => (await (await call("/claim", worker, {})).json()).job;

test("roles and transport", async () => {
  expect(() => client("http://example.org", worker)).toThrow();
  expect(() => createRelay(":memory:", worker, worker)).toThrow();
  expect((await call("/status", worker)).status).toBe(401);
  expect((await call("/claim", viewer, {})).status).toBe(401);
  expect((await call("/report", viewer, {})).status).toBe(401);
  expect((await r.app.request("/status")).status).toBe(401);
});
test("offline updates coalesce and survive restart and GitHub errors", async () => {
  await poll(one);
  await poll(one);
  await poll(two);
  r.close();
  r = start();
  await poll("bad");
  const s = await status();
  expect(s.error).toBeTruthy();
  expect(s.head).toBe(two);
  expect(s.jobs).toHaveLength(1);
  expect(s.online).toBe(false);
  expect((await claim()).target).toBe(two);
  expect((await status()).online).toBe(true);
});
test("lease survives restart, stale and duplicate reports fail", async () => {
  await poll(one);
  const j = await claim();
  r.close();
  r = start();
  expect(await claim()).toBeNull();
  expect(JSON.stringify(await status())).not.toContain(j.lease);
  time += 91000;
  expect((await status()).online).toBe(false);
  const report = (job: any) =>
    call("/report", worker, { ...job, observed: two });
  expect((await report(j)).status).toBe(409);
  const newer = await claim();
  expect(newer.lease).not.toBe(j.lease);
  expect((await report(j)).status).toBe(409);
  expect((await report(newer)).status).toBe(200);
  expect((await report(newer)).status).toBe(409);
  expect((await status()).jobs[0].status).toBe("different");
});
test("new target waits for existing claim", async () => {
  await poll(one);
  const j = await claim();
  await poll(two);
  expect(await claim()).toBeNull();
  expect(
    (await call("/report", worker, { ...j, observed: "bad" })).status,
  ).toBe(400);
  expect((await call("/report", worker, { ...j, observed: one })).status).toBe(
    200,
  );
  expect((await claim()).target).toBe(two);
});
test("real HTTP and git, local checkout never changed", async () => {
  function git(...args: string[]) {
    const result = Bun.spawnSync(["git", ...args], { cwd: dir });
    expect(result.success).toBe(true);
    return result.stdout.toString().trim();
  }
  git("init");
  git(
    "-c",
    "user.name=Test",
    "-c",
    "user.email=test@example.org",
    "commit",
    "--allow-empty",
    "-m",
    "fixture",
  );
  const head = git("rev-parse", "HEAD");
  const server = Bun.serve({
    hostname: "127.0.0.1",
    port: 0,
    fetch: r.app.fetch,
  });
  try {
    const request = client(server.url.href, worker);
    await poll(head);
    expect(await check(request, dir)).toBe("match");
    await poll(head);
    expect(await check(request, dir)).toBe("idle");
    await poll(two);
    expect(await check(request, dir)).toBe("different");
    expect(git("rev-parse", "HEAD")).toBe(head);
  } finally {
    server.stop(true);
  }
});
