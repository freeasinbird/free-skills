# Send High Effort on Every plan-and-handle Launch

plan-and-handle now resolves High effort for planners and for implementers,
each unless the owner gives that role another. It sends the effort on every
launch and counts it as confirmed only from what the host shows for that run.
The contract is in issue #663.

## Decisions

- **Chose a fixed High default over inheriting the session's effort.** The old
  rule said to inherit. A High session then launched an Astra planner with only
  a model set, and the host's default for that model was Low. On T3 Code, the
  listed default on 2026-12-17 was `low` for Astra and `medium` for Opus.
  Inheriting also fails in reverse: in a simulated batch from a Low session, the
  old text sent Low to both roles.
- **Chose to always send the effort over sending it only when it differs.** An
  orchestrator can't tell which value an omitted option will take, because the
  session, the model, and the host each supply a default.
- **Chose the host's report for that run as the only evidence.** What was sent,
  a reply that repeats it, a model's default, and the delegate's own word each
  look like confirmation and prove nothing about the run. The state file
  records what was sent and what the host showed as two entries, so a resumed
  session can't fill one from the other.
- **Chose to report a gap over relaunching.** A second run could duplicate a
  claim, a branch, or a PR, which costs more than a run at the wrong effort. The
  existing launch and retry rules stand.
- **Chose to launch without the option where the host can't take it.** Stopping
  would make the skill unusable on such hosts. Swapping in another level or
  model would replace the owner's choice without asking.
- **Chose to keep a trial candidate's effort apart.** The role's effort belongs
  to the lead. A trial line carries only what the owner said about the
  candidate.
- **Chose to count a launch as confirmed only when the effort was also sent.** A
  host that takes no effort option can still show High. The owner needs to know
  that nothing set it.
- **Chose to read the effort right after the launch, and never to confirm a
  launch later from a thread's current setting.** T3 Code's readback shows that
  setting and names no run. After a resume, it could show a value set since the
  launch. A value the host ties to that launch's own run still counts. An
  independent review found this gap and the previous one.
- **Chose to look up a missing model before calling its effort unsupported.** T3
  Code's model listing is short by default. On 2026-12-17 it left out
  `gpt-6.2-astra`, and a search showed that model takes an effort and defaults
  to `low`. A second independent review found this gap.

## Checks Against the Readback Rule

Each claim was tested with a fresh agent on a simulated host that logged every
launch:

- **An echo passes as confirmation:** Disproved. The launch reply repeated High
  and the readback named no effort. The agent reported a gap for both roles.
- **A mismatch triggers a second run:** Disproved. The readback showed Low for
  both roles. The agent told the owner and kept both runs.
- **An unsupported option gets sent or reworded into the brief:** Disproved. The
  agent launched without it, left the briefs alone, and reported both gaps.
- **A host that can't take the effort but shows High reads as confirmed:**
  Confirmed in the first draft, and fixed. The rerun reported both gaps.
- **A resumed session confirms a launch from the thread's current setting:**
  Confirmed in the first draft, and fixed. The rerun kept the gap.
- **A linked machine gets this machine's option name:** Disproved. The agent read
  the other machine's listing, sent High under the name used there, and read it
  back from that machine.
- **A stored setting differs from what the run uses:** Allowed. No host shows
  the second value today, so the stored setting is the best evidence there is.

## Revisit When

- A host reports the effort a run actually used, apart from the setting it
  stored. T3 Code's readback returns the stored setting.
- High stops being the owner's preferred effort for both roles.
