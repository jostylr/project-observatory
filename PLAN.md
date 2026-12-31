# Project Observatory

A Mac workspace for a person directing several agents across many repositories.
It should take seconds to answer what changed, what needs me, and what can start next.
An agent joining tomorrow should recover the rationale, evidence and next action without reading every conversation.

## Boundaries

The public application repository owns the software and format. A separate private Git repository owns the user's project records. GitHub PRs provide a reviewable envelope for several related commits. Agents working elsewhere can propose record changes there using ordinary branches. Local changes stay local until reviewed and committed. No hosted service, automatic publishing, background merges or remote agent scheduling.

A project can have zero or several repositories. A repository can serve several projects. The first projects are this app and Git Inbox, which remains responsible for local approvals. The private management repository belongs to the first project. Track work that is unrelated to any repository as well.

## Prototype milestones

1. Local foundation. Choose a records directory. Show project overviews, recent events, linked or independent to-dos and search. Discover PROJECT.md files under a chosen root. Keep one readable JSON document per record, a rebuildable SQLite search index, and local-only machine settings.
2. Agent participation. Provide the same queries and validated edits via CLI and stdio MCP. Record what changed, evidence, actor, next step and optional original chat or search terms. A turn ending alone never closes a task. Preserve prior reports. Make handoffs easy.
3. Review. Monitor GitHub PRs, commits, changed files, check and review summaries. Require explicit confirmation on a specific reviewed head. Never force or bypass rules. Show pending local Git Inbox requests alongside remote work. Keep local merge, GitHub merge and deployment distinct.
4. Navigation. Compute ready and blocked work from prerequisites. Offer a conventional dependency view and an optional zoomable sky. Group by GitHub owner, draw constellations of related repositories, planets for editable directions, moons for PRs and curved routes for shared work. Keep the list usable without the graph.
5. Memory. Capture tools, ideas, decisions and agent practices, with links and dates to resurface them. Be able to resume a conversation or start a new one with context.

## Beyond the prototype

Prioritize feedback from real use. Add selective notifications, durable offline GitHub snapshots, file event observation for very large collections, head-specific check history, richer graph layout and history, and a diff and branch workflow for the private records themselves. Explore opt-in post-turn suggestions with redaction and explicit human review. Defer a network service until Git-based coordination proves insufficient.

## Acceptance journey

Open the private catalog. See both projects and the next available action. Record a standalone reminder. Have an agent report activity, then find it in the app. Complete a prerequisite and see a dependent task become available. Follow a project to a PR, inspect its commits and diff and cancel safely. A new head must require fresh review. Lose connectivity and continue working locally. Review the resulting data changes in Git.
