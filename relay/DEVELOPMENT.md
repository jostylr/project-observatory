# Observatory implementation sequence

Use [SETUP.md](SETUP.md) for the runnable build and [PLAN.md](../PLAN.md) for product goals. Each numbered phase below is a proposed reviewable change. Dependencies are sequential unless specified. Keep the Mac app usable offline throughout.

## 0 · Implemented prototype

One Bun service polls the public main commit every five minutes. It persists a single worker heartbeat and comparisons in SQLite. A new target replaces older waiting targets. A claimed target can finish while a newer one waits. A single worker samples the HEAD of a trusted checkout. The viewer polls for the latest snapshot. No server instruction can choose a path, a command or a model.

| Request | Identity | Result |
| --- | --- | --- |
| GET /status | viewer | Repository, branch, head, last successful check, poll error, worker last seen, online flag, latest 20 jobs |
| POST /claim | worker | Heartbeat plus null job or id, target, lease and expiry |
| POST /report | worker | Requires id, lease and observed SHA. Returns 409 for stale leases |

Timestamps are Unix milliseconds on the server. The server retains up to 100 recent completed comparisons after cleanup. Only a new remote head triggers a sample. A match says nothing about local uncommitted files, CI, review or deployment.

Tested on Linux with Bun 1.5.0 and a temporary Git checkout. Validate the real Mac sessions and Droplet separately. Everything below is **not implemented yet**.

## 1 · Prove the deployment and make status reliable

- Run the setup checks across actual accounts. Record RSS, disk growth, idle CPU, reconnect latency and network failures over 24 hours. Verify worker output during Fast User Switching and after logout, sleep and reboot.
- Add schema migrations and a versioned status endpoint. Distinguish failed GitHub polls from stale worker reports. Validate the origin against a local allowlist. Refresh the comparison after a local HEAD change even if main is unchanged. Keep dirty state separate.
- Add backoff with jitter, an explicit paused state and a bounded log policy. Decide whether head-only polling is sufficient before adding webhooks.

**Exit test** — advance local HEAD without changing GitHub. The viewer shows a fresh result. Disconnect, restart and reconnect without creating duplicate reports. Test a 403, a malformed response and an inaccessible checkout.

## 2 · Personal Mac overview

- Add a Codable relay snapshot and fixture tests in Orbit. Add an optional URL and Keychain-backed viewer credential in Observatory settings. Never put tokens or local paths in catalog records.
- Render machine status, last contact, queue, result age and errors in Today and the relevant project. Resolve project associations by repository. Keep existing direct GitHub checks authoritative for merges.
- Cache the last successful snapshot locally, mark stale data visibly and clear it when switching catalogs or disconnecting.

**Exit test** — close the personal app during a run, reopen it and reconstruct the view. An offline relay leaves catalog search, GitHub review and local approvals usable. Viewer requests cannot dispatch work.

## 3 · Reliable assignments and permissions

- Add migrations for machines, token scopes, project bindings, observations, proposals, assignments, attempts and append-only events. Give each machine a separate revocable identity. Add an operator role distinct from viewer and worker.
- Poll only explicitly enrolled repositories and PRs. Record repository, ref, commit SHA and observation time. Use event IDs and reconciliation polling if adding signed webhooks. Keep private catalog text off the server by default.
- Define a brief with task ID and revision, dependencies, target SHA, allowed actions, limits, expiry and acceptance checks. The operator approves that exact revision. Bind approval to the brief and invalidate it when the target changes. Enforce scope at both ends.
- Claim atomically, renew a lease and journal an attempt locally before launch. Accept idempotent reports keyed by attempt. Reject late writes from superseded attempts. A lost lease on work with side effects means unknown until reconciled. Never reuse the probe's automatic retry policy for coding jobs.

**Exit test** — race two workers on one task, lose a launch acknowledgement and restart both processes. Recover the existing run or ask for intervention. Prove cancellation blocks descendants and that one project's worker cannot retrieve another project's brief.

## 4 · Development account supervisor

- Keep trusted worker binaries separate from checkouts. Map approved repository IDs to local paths. Start one isolated worktree at the approved commit. Begin with a fixed test command registered locally and a fake adapter. Reject shell text from the network.
- Introduce start, inspect, follow-up, stop and collect operations. Persist external run IDs. Bound output, redact secrets, apply timeouts and track actual exit codes and evidence. Give code execution a sandbox that cannot read worker credentials. A second login alone does not isolate processes within that login.
- Allow one writer initially. Stop claiming on battery or high memory pressure by default. Preserve in-progress state when power changes. Add explicit pause and drain controls before increasing concurrency.

**Exit test** — run a test fixture, cancel a slow command, simulate sleep and restore the worktree. A hostile checkout cannot read the relay token, personal keychain or private catalog. Reports cannot mark tasks complete.

## 5 · Agent and human direction

- Extend observe MCP with enforced read-only and project-filtered access including linked records. Start an Observatory advisor with one selected project. Have it rank blockers, cite records and propose child tasks. It has no dispatch credential.
- Add manual copyable briefs and [T3 prompt links](https://t3.codes/docs/prompt-links). Keep private prompts out of URLs. Test [T3 host commands](https://t3.codes/docs/outside-agents) against a disposable repo and save the external thread ID. Let the user direct the same thread from T3 on the phone. Detect interventions and changed scope before accepting a report.
- Run a compatibility spike with [T3 custom ACP providers](https://t3.codes/docs/providers-acp) and [Oh My Pi](https://github.com/can1357/oh-my-pi) using its omp acp command. Verify permissions, follow-up, cancellation, usage accounting and recovery. Keep a direct adapter as an alternative. Choose one owner for each run. Do not launch the same task through both paths.
- Compare Pi, Codex and OMP for the advisor. Cloud provider access stays on the Mac. Require a human decision if the chosen provider cannot enforce a required budget.

**Exit test** — a user approves one research assignment. The agent returns evidence and a next step, the personal app shows the result, and removing T3 leaves manual handoffs functional.

## 6 · Delegation and recurring operation

- Implement the Git Inbox example in the overall plan. Dispatch two independent investigations, join their evidence, request approval for implementation and assign a different reviewer. Recheck prerequisite revisions before each transition.
- Offer a redacted activity draft for the private catalog through a separate PR. Preserve disagreements. Keep exact-head merge confirmation, local Git Inbox approvals and deployment independent.
- Add scheduled read-only reviews, quiet hours, daily limits and a mobile status view. A sleeping Mac delays reasoning. Only add a cloud-side reasoning service if that delay proves unacceptable.

**Exit test** — simulate a whole day with the Mac unavailable for half of it. Detect an upstream change while asleep, show pending work, resume without duplicate edits and deliver one decision summary. No automatic merge or deployment.
