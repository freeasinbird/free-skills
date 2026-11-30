# Rename await-pr-review to babysit-pr

`await-pr-review` is now `babysit-pr` (owner decision, 2026-11-30). The old
name described the skill's narrowest case. Under an owner's `none` reviewer
record, as in this repository since 2026-10-21, it waits on CI only. With a
reviewer, it also fixes red checks and findings, folds, pushes, and replies.
"Await" hid that work.

## Decisions

- **Chose `babysit-pr` because other skill packs already use it.** T3's
  tstack ships `babysit-pr`, poteto's pstack routes PR status work to a
  Babysit playbook, and skill directories list `babysit-pr` from the Codex,
  OpenHands, and BuilderIO repositories. Users already say
  "babysit the PR", and this skill's trigger eval already had such a query.
  Rejected: `converge-pr` (the owner disliked it), `finish-pr` (reads as
  merge), `shepherd-pr` (a less familiar metaphor), `watch-pr` (undersells the
  fixing and echoes T3 Code's monitor-only `watch_pull_request`), and
  `pr-handoff` (implies the skill owns every handoff step).
- **Accepted the name collision with other packs over a prefix.** An install
  that mixes free-skills with tstack or the Codex pack has two `babysit-pr`
  directories, and one shadows the other. A prefix such as EveryInc's
  `ce-babysit-pr` would avoid that, but no other free-skills skill carries
  one, and a mixed install already has to choose one PR loop.
- **Kept the rename a separate mechanical commit,** listed in
  `.git-blame-ignore-revs`, with the description, intro, and README row
  rewritten in a later commit. Older notes keep the old name as history.
- **Changed only the example name in the canonical handoff step.** Step 1
  of `docs/agent-workflow.md` §handing-off and its scaffold source find "a
  review-watch skill, such as `babysit-pr`" by listing installed skills. A
  downstream project whose synced copy still names `await-pr-review`
  therefore still finds the renamed skill, and its next agent-setup sync
  picks up the new example. The class wording "review-watch skill" stays, as
  the step it names still starts the review watch.

Revisit when an installed pack's `babysit-pr` collides in practice, or when
the skill stops owning the CI wait.
