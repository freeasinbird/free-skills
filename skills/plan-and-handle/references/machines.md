# Machine Placement on One Host

## §host-examples

These sections are examples. The Choose the Machines and Place Each Launch
rules in `SKILL.md` govern on every host, including any host without a section
here. Each
example maps the neutral steps onto one host's tools, as checked against that
host's tool schemas on the date given.

### T3 Code (Example)

Checked against the T3 Code tool schemas on 2026-12-02, the load reading's
output on 2026-12-16, and the effort options and readback on 2026-12-17.

- **List machines.** `t3_environment_links` lists linked environments and
  whether each answers now. A session started through a linked environment
  can get `capability_denied` here. Treat that as a refused listing: run on
  this machine only, unless the guide excludes it, and give the error as the
  reason.
- **Own machine.** `t3_environment_read` with no argument returns this
  machine's `environmentId` and `label`.
- **Read load.** `t3_environment_read` with an `environmentId` returns
  `machine`, with `pressure` levels (`cpu`, `memory`, `io`, `disk`),
  `cpuUsedPercent`, `memoryAvailableGb`, and `cpuCount`. Each pressure level
  is `none`, `elevated`, or `severe`; a machine is severely pressured when any
  level is `severe`. Compare pressure levels first, then `cpuUsedPercent`.
  Don't confuse it with `platform.machine`, which is a hardware name.
- **Missing load.** A reply without `machine`, or with `cpuUsedPercent`
  missing or null, is a missing reading for that part, never zero load. The
  reply carries no sample time, so the time you read it is the reading's
  time.
- **Check the project.** `t3_project_list` with an `environmentId` lists the
  projects on that machine, a page at a time; follow `nextCursor` to the end.
  The machine qualifies only when a project's
  `repositoryIdentity.canonicalKey` matches this repository's (such as
  `github.com/<owner>/<repo>`) and neither `archivedAt` nor `deletedAt` is
  set. Never match by title, which a fork or another repository can share.
  This check decides only whether the machine qualifies.
- **Route 1 launch.** In the same step as the launch, call `t3_project_list`
  with the target `environmentId`, follow `nextCursor` to the end, and take
  the `id` of the project that passes the check above. Record its
  `canonicalKey` beside it. Then call `t3_thread_launch` with that
  `environmentId`, that `projectId`, and a `workspaceStrategy` of
  `{type: "worktree", baseRef: "origin/<default>", branch: <plan branch>, startFromOrigin: true}`.
  Always pass `projectId`; never let the launch inherit the orchestrator's
  project.
- **Effort option.** `orchestrator_capabilities`, with the target machine's
  `environmentId`, lists models with their options, values, and defaults. The
  list is short, and `omittedModels` counts what it leaves out. Find a missing
  model with `search` before you treat its effort as unsupported.
  Codex models such as `gpt-6.3-astra` call it `reasoningEffort` (default
  `low`), and Claude models such as `claude-opus-5-5` call it `effort` (default
  `medium`). Planners take it in `delegate_task`'s `target.options`, and route 1
  implementers in `t3_thread_launch`'s `modelSelection.options`:

  ```text
  delegate_task:    target: {providerInstanceId: "codex", model: "gpt-6.3-astra",
                             options: {reasoningEffort: "high"}}
  t3_thread_launch: modelSelection: {instanceId: "claudeAgent", model: "claude-opus-5-5",
                                     options: {effort: "high"}}
  ```

- **Read the effort back.** `t3_thread_configure` with only the run's `threadId`
  and its `environmentId` returns the `modelSelection` T3 holds for that thread,
  options included. For a delegate, use its `childThreadId`. Never pass
  `modelSelection` in that call, since it changes the thread. A readback with no
  effort option is a gap. Read it right after the launch: it shows the thread's
  current setting and names no run, so a later read confirms nothing about the
  launch. `delegate_task`'s own reply lists `options` while the run is still
  starting, so use the readback instead.
- **Check after launch.** `t3_thread_list` with the same `environmentId` and
  `allProjects: true` lists the launched thread with its `projectId`. Confirm
  it is the ID taken for the launch, or another project there whose
  `canonicalKey` matches. T3 doesn't show another thread's
  worktree remote, so the kickoff's repository line covers the checkout. If
  that machine's listing returns no `projectId`, the repository line covers
  the whole check there.
- **Project not found.** When `t3_thread_launch` fails because its project
  doesn't exist, call `t3_project_list` for that `environmentId` again before
  any drop.
- **Route 1 stopped thread.** The `t3` command reads this machine's threads
  only, so `--thread-state` covers none on another machine. There, read the
  thread with `t3_thread_read`, its `threadId`, and the same `environmentId`
  once each time the wait script exits. Match a finished run by its run ID
  and latest message against the unit's recorded ones. If the loaded schema has no `environmentId`
  field, leave the machine out with that reason. The handoff signal needs
  nothing here, since it comes from the forge.
- **No route 2.** Route 2 doesn't run on T3 Code. Its host instructions
  (read 2026-12-01; the tool schemas don't say it) forbid `delegate_task`
  children to watch a PR or wait on its checks, and a route 2
  implementer must wait on its own checks (`SKILL.md`, Choose the Routes).
- **No retry key.** `t3_thread_launch` and `delegate_task` offer a
  `clientRequestId` for retries. Don't retry with it: an unclear launch is
  never retried.
