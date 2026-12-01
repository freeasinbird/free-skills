# Let Trackers Close Once Owner-Run Units Are Resolved

The tracker format's template close sentence now reads "closes when every
owner-run unit above is resolved, every other unit is merged, and the owner
ticks these", and §units defines resolved. Contract: #272. This is on the
mandatory-note list, since agent-setup copies `tracker-format.md` whole into
downstream projects as `docs/tracker-format.md`.

## Decisions

- **Chose "resolved" for owner-run units and "merged" for the rest.** An
  owner-run unit is resolved when its issue is closed, as completed or as not
  planned. An owner decision or a manual step can settle it with no pull
  request, so a merge requirement could block the tracker forever.
- **Rejected the report's "every lane unit above is merged".** A project
  without lanes keeps owner-run units in its one flat list, so "lane unit"
  names nothing there. "Every other unit" works with or without lanes, and
  the definition names owner-run units, not the `### Owner-run` subhead.
- **Rejected keeping the sentence and leaning on §refresh's merged rule.**
  That rule already counts a writer's close as completed as merged, so the
  common case passed. A close as not planned never counts as merged, though,
  and the sentence also read as "every unit merged a pull request" to anyone
  who didn't cross-check §refresh.
- **Left merge cleanup's tick rule alone.** A unit closed as not planned stays
  unticked under §refresh, and standup still asks the owner about a unit that
  closed unmerged. That costs one extra question at close and keeps the
  ticked box meaning "merged".

## Context

Freeside hit this on freeside-ai/freeside#1549, where a Codex review flagged
its verbatim copy. It added a local rule to its `docs/coordination.md`
(Tracking Issues, **Exit**), which it can drop after its next agent-setup
sync.

Revisit when §refresh changes what counts as merged, or when a tracker needs
an owner-run unit that only a merge can settle.
