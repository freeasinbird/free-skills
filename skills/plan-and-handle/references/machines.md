# Machine Placement on One Host

## §host-examples

These sections are examples. The Choose the Machines and Place Each Launch
rules in `SKILL.md` govern on every host, including any host without a section
here. Each
example maps the neutral steps onto one host's tools, as checked against that
host's tool schemas on the date given.

### T3 Code (Example)

Checked against the T3 Code tool schemas on 2026-11-28.

- **List machines.** `t3_environment_links` lists linked environments and
  whether each answers now. A session started through a linked environment
  can get `capability_denied` here. Treat that as a refused listing: run on
  this machine only, and give the error as the reason.
- **Own machine.** `t3_environment_read` with no argument returns this
  machine's `environmentId` and `label`.
- **Read load.** `t3_environment_read` with an `environmentId` returns
  `machine`, with `pressure` levels (`cpu`, `memory`, `io`, `disk`),
  `cpuUsedPercent`, `memoryAvailableGb`, and `cpuCount`. Compare pressure
  levels first, then `cpuUsedPercent`. Don't confuse it with
  `platform.machine`, which is a hardware name.
- **Check the project.** `t3_project_list` with an `environmentId` lists the
  projects on that machine, a page at a time; follow `nextCursor` to the end.
  The machine qualifies only when a project's
  `repositoryIdentity.canonicalKey` matches this repository's (such as
  `github.com/<owner>/<repo>`) and neither `archivedAt` nor `deletedAt` is
  set. Never match by title, which a fork or another repository can share.
- **Route 1 launch.** `t3_thread_launch` with the machine's `environmentId`,
  its `projectId` for this repository, and a `workspaceStrategy` of
  `{type: "worktree", baseRef: "origin/<default>", branch: <plan branch>, startFromOrigin: true}`.
- **Route 1 stopped thread.** The `t3` command reads this machine's threads
  only, so `--thread-state` covers none on another machine. There, read the
  thread with `t3_thread_read`, its `threadId`, and the same `environmentId`
  once each time the wait script exits. Match a finished run by its run ID
  and latest message against the unit's recorded ones. If the loaded schema has no `environmentId`
  field, leave the machine out with that reason. The handoff signal needs
  nothing here, since it comes from the forge.
- **Route 2 launch.** `delegate_task` with `target.environmentId`,
  `target.projectId`, and `isolation: "worktree"`. That checkout starts from
  the parent's commit, so the implementer brief's branch setup supplies the
  freshly fetched default branch. The schema doesn't say whether a delegate
  there wakes the orchestrator the way a local one does. If the host's
  instructions don't say so either, leave the machine out with that reason.
- **No retry key.** `t3_thread_launch` and `delegate_task` offer a
  `clientRequestId` for retries. Don't retry with it: an unclear launch is
  never retried.
