import { Database } from "bun:sqlite";
import { Hono } from "hono";
import { timingSafeEqual } from "node:crypto";
import { readFileSync } from "node:fs";

export const shaPattern = /^[a-f0-9]{40}$/;
export function createRelay(
  path: string,
  worker: string,
  viewer: string,
  now = Date.now,
) {
  if (
    ![worker, viewer].every((t) => /^[a-f0-9]{64}$/.test(t)) ||
    worker === viewer
  )
    throw Error("Supply two distinct 32-byte hex tokens");
  const db = new Database(path, { create: true });
  db.exec(`PRAGMA journal_mode=WAL;
CREATE TABLE IF NOT EXISTS state(id INTEGER PRIMARY KEY CHECK(id=1),head TEXT,checked INTEGER,error TEXT,seen INTEGER);
INSERT OR IGNORE INTO state(id) VALUES(1);
CREATE TABLE IF NOT EXISTS jobs(id INTEGER PRIMARY KEY AUTOINCREMENT,target TEXT NOT NULL,created INTEGER,lease TEXT,expires INTEGER,observed TEXT,reported INTEGER);`);
  const state = () =>
    db.query("SELECT * FROM state").get() as {
      head: string | null;
      seen: number | null;
    };
  const observe = db.transaction((head: string) => {
    if (!shaPattern.test(head)) throw Error("Invalid GitHub response");
    if (state().head !== head) {
      // Offline machines only need the newest pending comparison.
      db.run("DELETE FROM jobs WHERE reported IS NULL AND lease IS NULL");
      db.run("INSERT INTO jobs(target,created) VALUES(?,?)", [head, now()]);
    }
    db.run("UPDATE state SET head=?,checked=?,error=NULL", [head, now()]);
  });
  async function poll(get: typeof fetch = fetch) {
    try {
      const res = await get(
        "https://api.github.com/repos/jostylr/project-observatory/commits/main",
        {
          headers: { "User-Agent": "project-observatory-relay" },
          signal: AbortSignal.timeout(15000),
        },
      );
      if (!res.ok) throw Error("GitHub HTTP " + res.status);
      observe.immediate((await res.json()).sha);
    } catch (e) {
      db.run("UPDATE state SET error=?", [
        e instanceof Error && /^GitHub HTTP \d+$/.test(e.message)
          ? e.message
          : "GitHub check failed",
      ]);
    }
  }
  const claim = db.transaction(() => {
    const time = now();
    db.run("UPDATE state SET seen=?", [time]);
    // Only read-only probes can be retried after expiry.
    db.run(
      "UPDATE jobs SET lease=NULL,expires=NULL WHERE reported IS NULL AND expires<=?",
      [time],
    );
    db.run(
      "DELETE FROM jobs WHERE reported IS NULL AND lease IS NULL AND id < (SELECT max(id) FROM jobs)",
    );
    if (db.query("SELECT 1 FROM jobs WHERE lease IS NOT NULL").get())
      return null;
    return db
      .query(
        "UPDATE jobs SET lease=?,expires=? WHERE reported IS NULL RETURNING id,target,lease,expires",
      )
      .get(crypto.randomUUID(), time + 90000);
  });
  const app = new Hono();
  app.use("*", async (c, next) => {
    c.header("Cache-Control", "no-store");
    const expected = Buffer.from(
      "Bearer " + (c.req.path === "/status" ? viewer : worker),
    );
    const given = Buffer.from(c.req.header("authorization") || "");
    if (expected.length !== given.length || !timingSafeEqual(expected, given))
      return c.text("Unauthorized", 401);
    await next();
  });
  app.get("/status", (c) => {
    const s = state();
    return c.json({
      repository: "jostylr/project-observatory",
      branch: "main",
      ...s,
      online: s.seen !== null && now() - s.seen < 75000,
      jobs: db
        .query(
          `SELECT id,target,created,expires,observed,reported,CASE WHEN reported IS NOT NULL THEN CASE WHEN observed=target THEN 'match' ELSE 'different' END WHEN expires>? THEN 'leased' ELSE 'queued' END AS status FROM jobs ORDER BY id DESC LIMIT 20`,
        )
        .all(now()),
    });
  });
  app.post("/claim", (c) => c.json({ job: claim.immediate() }));
  app.post("/report", async (c) => {
    const body = await c.req.json().catch(() => null);
    if (
      !Number.isSafeInteger(body?.id) ||
      typeof body.lease !== "string" ||
      typeof body.observed !== "string" ||
      !shaPattern.test(body.observed)
    )
      return c.text("Invalid report", 400);
    const time = now();
    const r = db.run(
      "UPDATE jobs SET observed=?,reported=?,lease=NULL,expires=NULL WHERE id=? AND lease=? AND expires>? AND reported IS NULL",
      [body.observed, time, body.id, body.lease, time],
    );
    if (!r.changes) return c.text("Stale assignment", 409);
    db.run(
      "DELETE FROM jobs WHERE reported IS NOT NULL AND id NOT IN (SELECT id FROM jobs ORDER BY id DESC LIMIT 100)",
    );
    return c.json({ received: true });
  });
  return { app, poll, close: () => db.close() };
}
if (import.meta.main) {
  process.umask(0o077);
  const [db, w, v] = Bun.argv.slice(2);
  if (!db || !w || !v)
    throw Error("Usage: bun server.ts DB WORKER_TOKEN_FILE VIEWER_TOKEN_FILE");
  const relay = createRelay(
    db,
    readFileSync(w, "utf8").trim(),
    readFileSync(v, "utf8").trim(),
  );
  Bun.serve({
    hostname: "127.0.0.1",
    port: 8787,
    maxRequestBodySize: 4096,
    fetch: relay.app.fetch,
  });
  console.log("Listening on 127.0.0.1:8787");
  void relay.poll();
  setInterval(() => void relay.poll(), 300000);
}
