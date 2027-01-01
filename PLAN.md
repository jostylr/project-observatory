# Project Observatory

A Mac workspace for a person directing several agents across many repositories.
It should take seconds to answer what changed, what needs me, and what can start next.
An agent joining tomorrow should recover the rationale, evidence and next action without reading every conversation.

## Boundaries

The public application repository owns the software and format. A separate private Git repository owns the user's project records. GitHub PRs provide a reviewable envelope for several related commits. Agents working elsewhere can propose record changes there using ordinary branches. Local changes stay local until reviewed and committed. The core works offline without a hosted service or agent runtime. No automatic publishing or background merges. The optional relay schedules read-only commit comparisons. General remote execution remains future work.

A project can have zero or several repositories. A repository can serve several projects. The first projects are this app and Git Inbox, which remains responsible for local approvals. The private management repository belongs to the first project. Track work that is unrelated to any repository as well.

## Prototype milestones

1. Local foundation. Choose a records directory. Show project overviews, recent events, linked or independent to-dos and search. Discover PROJECT.md files under a chosen root. Keep one readable JSON document per record, a rebuildable SQLite search index, and local-only machine settings.
2. Agent participation. Provide the same queries and validated edits via CLI and stdio MCP. Record what changed, evidence, actor, next step and optional original chat or search terms. A turn ending alone never closes a task. Preserve prior reports. Make handoffs easy.
3. Review. Monitor GitHub PRs, commits, changed files, check and review summaries. Require explicit confirmation on a specific reviewed head. Never force or bypass rules. Show pending local Git Inbox requests alongside remote work. Keep local merge, GitHub merge and deployment distinct.
4. Navigation. Compute ready and blocked work from prerequisites. Offer a conventional dependency view and an optional zoomable sky. Group by GitHub owner, draw constellations of related repositories, planets for editable directions, moons for PRs and curved routes for shared work. Keep the list usable without the graph.
5. Memory. Capture tools, ideas, decisions and agent practices, with links and dates to resurface them. Be able to resume a conversation or start a new one with context.

## Observatory agent and delegation

This is a roadmap. The prototype already has `observe`, stdio MCP and a Git-backed catalog. It does not yet enforce per-project MCP access or dispatch AI work.

The Observatory agent helps the owner decide what to do next and delegates bounded work to other agents. The catalog holds the rationale, dependencies, decisions and evidence across providers. A thread link is useful for resuming work, but the next agent should be able to proceed without it.

### First use case

Ask “What could I unblock this week?” Compute ready tasks from the dependency graph, count downstream work and surface overdue decisions. Explain each suggestion with record IDs and distinguish direct blockers from tasks that still have other prerequisites. Also look for stale projects, superseded decisions and opportunities to reuse work across projects. Suggest new links for review.

For example, a Git Inbox receipt change may affect Observatory. Have one worker inspect the receipt format and another inspect Observatory's reader. Reconcile their reports before assigning a change. Ask an independent reviewer to check the resulting diff against the agreed examples. Return one summary with evidence, open questions and the next decision. Keep separate PRs for changes in separate repositories.

### Delegation contract

1. **Propose.** Show the objective, child tasks, prerequisites, acceptance checks, target repositories and revisions, worker, host, model, allowed actions and limits. Explain which tasks can run independently. Default to advice only.
2. **Authorize.** Start with one explicitly approved assignment. Later allow standing rules per project for named actions, with expiry, concurrency, time and spending limits. Require a fresh decision when scope expands or a required limit cannot be enforced. Workers cannot delegate further by default.
3. **Dispatch.** Recheck prerequisites and claim the task against its current revision. Persist a run ID before launching. Give each writer a separate branch and worktree based on the recorded commit. Pass only the relevant records, instructions and evidence. Keep the private catalog and production credentials outside the worker's accessible files.
4. **Observe.** Track the parent task, child run IDs, external thread identifiers, last update, state and remaining budget. Distinguish queued, running, waiting for input, failed, cancelled, unknown and reported. Pause or cancel from the app. On restart reconcile outstanding IDs before retrying. If launch succeeded but the acknowledgement was lost, flag uncertainty and avoid duplicate work.
5. **Review.** Collect changed commits, PRs, checks actually run, failures, unresolved questions and next actions. Treat worker output as a report. Verify evidence against the relevant revision, preserve disagreement and send the task to review. A finished thread never completes a task by itself. Keep human confirmation for merges and separate authorization for deployment.

Use a single dispatcher for each queue initially. A revision check in one checkout cannot lock another Git clone. Keep machine paths, credentials and transient process state local. Link durable, redacted activity to existing task IDs and use separate catalog PRs for remote proposals.

### Implementation order

1. **Read-only advisor.** Start with the existing CLI and a selected set of records. Test ranking and citations against a small fixture catalog. Add enforced read-only and project-scoped tools before exposing the private catalog to workers. Filter searches and linked records too. A prompt alone cannot restrict file access.
2. **Manual handoffs.** Keep the Codex handoff and add [T3 Code prompt links](https://t3.codes/docs/prompt-links) for a repo or PR. Preview the handoff, keep private content out of URLs and save a thread link when available. Always offer a copyable brief.
3. **One supervised worker.** Define a small adapter for capabilities, start, inspect, follow-up, cancellation and result collection. Test with a fake worker first, then [T3 Code's host CLI](https://t3.codes/docs/outside-agents). Surface unsupported operations. Verify the existing Observatory MCP tools work with the chosen provider.
4. **Multiple workers.** Add bounded parallel investigations, dependency ordering and independent review. Evaluate [Pi](https://pi.dev/) for the coordinator and [Oh My Pi](https://github.com/can1357/oh-my-pi) as a worker. Test its ACP command with T3 Code separately from built-in Pi support. Consider direct RPC only if it adds needed capabilities. Keep providers replaceable.
5. **Optional unattended operation.** Start with on-demand runs. Later allow scheduled read-only briefings and approved queues. Use T3 Code for phone access where useful. Retain GitHub-only handoffs when all personal machines are offline. Avoid building a second remote desktop, chat service or scheduler where existing tools suffice.

### Deployment and responsibilities

[Setup and operation](relay/SETUP.md) · [Development sequence and acceptance tests](relay/DEVELOPMENT.md)

Use the existing MacBook Pro as the first worker. Budget $6/month for a separate Ubuntu Droplet (1 vCPU, 1 GiB RAM, 25 GiB disk). Keep builds, source trees, developer credentials and AI sessions on the Mac. No Linux port of the Swift app is required for this split.

| Location | Prototype | Intended role |
| --- | --- | --- |
| Droplet | Bun, Hono and SQLite poll one public branch, queue a comparison and serve status | Monitor authorized changes, enforce queue policy, track leases and summarize events while laptops sleep |
| Standard macOS development account | Outbound worker compares a local commit with the requested SHA | Supervise isolated worktrees, tests and cloud-backed agents within local limits |
| Personal macOS account | Read-only status CLI alongside the existing offline app | Swift overview, proposal review and explicit approvals |
| GitHub | Public main branch as a test signal | Code and catalog PRs, evidence and reviewed changes |

The coordinator makes deterministic decisions. The future Observatory agent runs on the worker initially. It reasons over scoped project context and proposes assignments. A separate policy check determines what may run. T3 Code can provide interactive direction and resume links. Oh My Pi is a candidate for running a model with development tools. Neither is required for synchronization.

The Mac initiates every session. When offline it leaves work pending. On return it reconciles prior runs before accepting more. Keep operational state in SQLite and durable knowledge in the private catalog. The personal app can be closed without stopping coordination. Begin with one worker, measure memory and battery impact and retain the option to add Linux workers later.

## Beyond the prototype

Prioritize feedback from real use. Add selective notifications, durable offline GitHub snapshots, file event observation for very large collections, head-specific check history, richer graph layout and history, and a diff and branch workflow for the private records themselves. Explore opt-in post-turn suggestions with redaction and explicit human review. Keep the relay optional and use Git for durable handoffs even when it is unavailable.

## Acceptance journey

Open the private catalog. See both projects and the next available action. Record a standalone reminder. Have an agent report activity, then find it in the app. Complete a prerequisite and see a dependent task become available. Follow a project to a PR, inspect its commits and diff and cancel safely. A new head must require fresh review. Lose connectivity and continue working locally. Review the resulting data changes in Git.

### Delegation acceptance journey

With no agent installed, browse work and copy a brief. Approve a scoped investigation, reject a stale claim and verify an unrelated private record cannot be retrieved. Restart mid-run and recover the existing thread exactly once. Simulate a worker waiting for input, a failed check and a cancelled sibling. Verify no dependent work starts prematurely. Review a successful report from a different agent using only the catalog and GitHub. Confirm no task was silently closed, merged or deployed.
