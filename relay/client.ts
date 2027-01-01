import { readFileSync } from "node:fs";
export function client(base: string, token: string) {
  const url = new URL(base);
  if (
    url.protocol !== "https:" &&
    !(
      url.protocol === "http:" &&
      ["127.0.0.1", "localhost"].includes(url.hostname)
    )
  )
    throw Error("Use HTTPS or loopback");
  if (!/^[a-f0-9]{64}$/.test(token))
    throw Error("Expected a 32-byte hex token");
  return async (path: string, data?: object) => {
    const res = await fetch(new URL(path, url), {
      method: data ? "POST" : "GET",
      headers: {
        Authorization: "Bearer " + token,
        "Content-Type": "application/json",
      },
      body: data ? JSON.stringify(data) : undefined,
      redirect: "error",
      signal: AbortSignal.timeout(15000),
    });
    if (!res.ok) throw Error(path + " HTTP " + res.status);
    return res.json();
  };
}
export async function check(
  request: ReturnType<typeof client>,
  checkout: string,
) {
  const { job } = await request("/claim", {});
  if (job === null) return "idle";
  if (
    !Number.isSafeInteger(job.id) ||
    typeof job.lease !== "string" ||
    typeof job.target !== "string" ||
    !/^[a-f0-9]{40}$/.test(job.target)
  )
    throw Error("Unexpected job");
  const git = Bun.spawnSync(
    ["git", "-C", checkout, "rev-parse", "--verify", "HEAD^{commit}"],
    { timeout: 10000 },
  );
  if (!git.success) throw Error("Cannot read local HEAD");
  const observed = git.stdout.toString().trim();
  await request("/report", { id: job.id, lease: job.lease, observed });
  return observed === job.target ? "match" : "different";
}
if (import.meta.main) {
  const [mode, base, file, checkout] = Bun.argv.slice(2);
  if (
    !file ||
    !["status", "watch", "once", "worker"].includes(mode) ||
    (!["status", "watch"].includes(mode) && !checkout)
  )
    throw Error(
      "Usage: bun client.ts status|watch|once|worker URL TOKEN_FILE [CHECKOUT]",
    );
  const request = client(base, readFileSync(file, "utf8").trim());
  if (mode === "status")
    console.log(JSON.stringify(await request("/status"), null, 2));
  else if (mode === "watch")
    for (;;) {
      try {
        const s = await request("/status");
        const time = (value: number | null) =>
          value ? new Date(value).toISOString() : "never";
        const job = s.jobs[0];
        console.log(
          new Date().toISOString(),
          s.repository,
          "main",
          s.head || "unknown",
          "checked",
          time(s.checked),
          s.error || "",
          "worker",
          s.online ? "online" : "offline",
          "last seen",
          time(s.seen),
          "latest",
          job?.status || "none",
          "local",
          job?.observed || "unknown",
          "reported",
          time(job?.reported),
        );
      } catch (e) {
        console.error(
          new Date().toISOString(),
          "Status unavailable",
          e instanceof Error ? e.message : "",
        );
      }
      await Bun.sleep(30000);
    }
  else if (mode === "once") console.log(await check(request, checkout));
  else
    for (;;) {
      try {
        const result = await check(request, checkout);
        if (result !== "idle") console.log(new Date().toISOString(), result);
      } catch (e) {
        console.error(
          new Date().toISOString(),
          e instanceof Error ? e.message : "Worker error",
        );
      }
      await Bun.sleep(30000);
    }
}
