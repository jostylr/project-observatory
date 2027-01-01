# Project Observatory

A native Mac workspace for people coordinating software projects with agents. Browse ready work, keep an activity log, and review GitHub pull requests. A separate local folder holds your catalog. The Mac app runs independently of hosting and AI subscriptions.

## Optional coordinator and worker

The [setup guide](relay/SETUP.md) walks through a local trial, a small Ubuntu server, a separate Mac worker account and a personal read-only terminal view. This prototype compares Git commits only. The [implementation plan](relay/DEVELOPMENT.md) covers native status, permissions, delegation, T3 Code and Oh My Pi. See the [overall plan](PLAN.md) for how they fit together.

## Run

Requires macOS 14 or newer and a Swift 5.10+ toolchain. Use a recent Xcode. Install GitHub CLI in a standard Homebrew or MacPorts location and sign in with `gh auth login` for GitHub features. The local catalog works offline.

```sh
swift test
bash smoke.sh
bash build.sh
open "build/Project Observatory.app" --args --catalog /absolute/path/to/catalog
```

The build produces an ad hoc signed app for this Mac and a sibling CLI inside Contents/MacOS. You can also open Package.swift in Xcode. Choose a trusted private Git checkout or an empty folder. A first launch from build/ recognizes an adjacent my-observatory checkout containing records/observatory.json. Switch with **Workspace settings → Open catalog**. Never select a public code checkout for private notes.

## A first session

1. Use the arrow beside **+** to create a project. Add repositories in owner/name form. To discover a tree of projects, choose **Discover PROJECT.md files** and inspect each result. The small manifest parser accepts the literal id, name and repo lines shown in [PROJECT.md](PROJECT.md). Use comma-separated repo values. Discovery runs on demand.
2. Create a to-do. Leave Project blank for an independent task. Use Requires for work that must finish first and Related for nonblocking links. A ready to-do with unfinished prerequisites waits outside Next steps. Click the circle to toggle completion.
3. Open a project to follow its records, add a task or log activity. Activity is append-only through the app. Link a correction to the earlier report. Record evidence, next action, actor, conversation link or distinctive search terms. Start Codex chat opens an editable prompt. The new chat needs its own access to the catalog.
4. Use **Today** for due dates and decisions needing attention. Revisit dates are local calendar days. Reminders show inside the app. Change the date or mark the item done to clear it. Search with Command-F.
5. Use **Sky map** to pan, pinch or use +/−. Zoom out below 48% for owner galaxies. Click a star to zoom, a repository name for its project, a planet for its direction, or a white moon for a PR. Dotted lines group systems. Purple curves show shared work. Direction records may specify a subset of project repos. A shared repo is placed under its first matching project in this prototype.
6. Review your catalog diff in Git. Commit and open a PR when ready. No catalog write automatically commits, pushes, pulls or changes branches. Keep concurrent branches in separate worktrees. Point the app at the checkout you intend to edit.

## Reviews

The app asks gh for up to 100 open PRs per project repository at launch, roughly every five minutes and on Command-R. It displays the current listing, body, checks, review decision, commits, files and text diff. Failed fetches are listed explicitly. The review window links to GitHub for discussion, large diffs, binary files, drafts and other merge strategies.

**Merge** asks for confirmation, refreshes the PR, checks its head SHA, base branch name, review decision, checks and CLEAN state, then requests an ordinary merge commit with a head SHA condition. No admin override, branch deletion or automatic merge. GitHub enforces repository policy. No checks reported is distinct from tests passing. A successful receipt adds a local activity record. If the connection drops during a merge, verify GitHub before retrying. A remote merge never updates the local checkout.

Git Inbox is read-only. The app checks the legacy ~/ai-repos/tmp/git-inbox and per-user shared /private/tmp queue for .inbox files without .result receipts. Add an additional queue from Workspace settings. Open Git Inbox for local approvals.

## Agents

Use the bundled observe executable or .build/debug/observe after swift build.

```sh
CAT=/absolute/path/to/private-catalog
CLI=.build/debug/observe
"$CLI" "$CAT" list
"$CLI" "$CAT" add project Example --id example --repos owner/example
"$CLI" "$CAT" add todo 'Check the build' --id check --project example
"$CLI" "$CAT" next example
"$CLI" "$CAT" claim check 1 --actor Codex
"$CLI" "$CAT" log 'Ran the build' --project example --related check --actor Codex --detail 'Record real evidence here' --next 'Review results'
"$CLI" "$CAT" complete check 2
"$CLI" "$CAT" search build
```

Revision numbers come from get or list. The example assumes no intervening edits. For stdio MCP configure your client with an absolute path to observe and two arguments, the catalog directory and mcp. For example in Codex configuration:

```toml
[mcp_servers.observatory]
command = "/absolute/path/to/Project Observatory.app/Contents/MacOS/observe"
args = ["/absolute/path/to/private-catalog", "mcp"]
```

The query and record tools accept an args array such as `{"args":["next","example"]}`. Query is read-only. Record can modify the selected catalog, with no GitHub operations. Only grant trusted agents access. There is no per-project access control within a catalog. Use separate folders across trust boundaries. No hooks are installed. Ask agents to report explicitly, especially when a task spans multiple turns.

## Data contract and limits

One complete JSON object per records/ID.json. Create via the CLI for defaults. Stable IDs use letters, digits, underscores and hyphens. Each object includes id, kind, title, detail, project (parent ID or empty), repos, requires and related (arrays), stage, next, actor, link, keywords, due (YYYY-MM-DD or empty), updated (ISO 8601 UTC), revision (positive integer). Kinds are project, todo, direction, activity, tool, idea, decision, workflow. Stages are proposed, ready, active, blocked, review, deferred, done.

Cooperating writers lock the catalog, compare revisions, validate links and cycles and atomically replace a single file. A branch or external editor can bypass these checks. Increment revision on manual edits, preserve unknown work, and run observe CATALOG list before submitting. Resolve conflicts in Git. The app rereads local records and queues about every five seconds. SQLite FTS5 is built in memory for searches with a substring fallback. Large catalog performance, background notifications and history are future work. See [PLAN.md](PLAN.md).
