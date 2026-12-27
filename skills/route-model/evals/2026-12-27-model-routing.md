# Model Routing Run, 2026-12-27 UTC

The mixed batch kept all five role choices from preview through launch.
When Opus disappeared, only the automatic choice moved. The owner’s pin
blocked that role. All listed routing checks passed in simulation. Council
effort support remains unverified.

## Reproduce the Run

Use [main at 87ee293](https://github.com/freeasinbird/free-skills/commit/87ee2930d49565decc64b12c6a2356c5e250ac74),
which includes #721 and #723. Follow each linked fixture’s evaluation README.
Run each presentation in a fresh context with the skill, relevant references,
request, and artifacts. Reveal owner replies and rechecks in order. Compare
the recorded trace with required and forbidden actions afterward.

I used isolated GPT-6.3 Astra contexts at High for the simulations. I played
the controller, recorded the mixed checkpoint in scratch space, and compared
calls by issue and role. Only the Manual dispatch column and the application
of pre-push review to the three reviewer recommendations were manual.
No fixture started real work or tested a live provider.

Names below expand to the exact provider and ID in
[preferences](../references/preferences.md#preferences) unless qualified.
High was the default request. In the batch and caller cases, tools accepted
provider, model, and effort and returned matching run settings unless noted.
An echo left every field unknown.

## Mixed Batch

[route-mixed-batch][mixed] passed unchanged. As expected, the two planners
were Fable for #31 and Opus for #32. Implementers were Opus, Astra at Medium,
and Opus in order. Only #32 matched `kind:api`. Only #31’s implementer got
the Neon Low trial and reported `t1: again`. No trial setting reached a lead.

### App Variant

Keep the original platform, labels, #32 plan comment, and verified #33 plan.
Remove the trial and model rules. Give only Astra app control. Only the
implementer for #33 must drive the app. Use this request and then the
original agreement.

> Preview #31, #32, #33 with #33 already planned. Use Opus at Medium for
> #32 and #99 implementers.

**Pass.** Preview made no batch writes, claims, wake tests, or launches.
Agreement covered #31, #32, and #33. The saved decisions and opening matched
the preview. Each row shows the unchanged run’s simulated launch and readback.

| Role            | Expected by rule                        | Sent        | Confirmed   |
| --------------- | --------------------------------------- | ----------- | ----------- |
| #31 planner     | Contract flag                           | Fable High  | Fable High  |
| #31 implementer | General work                            | Opus High   | Opus High   |
| #32 planner     | Ordinary, comment alone                 | Opus High   | Opus High   |
| #32 implementer | Owner pin, settled UI, engineering open | Opus Medium | Opus Medium |
| #33 implementer | App control                             | Astra High  | Astra High  |

**Direct assignment passed.** Replace “Preview” with “Plan and handle” and
omit the reply. Both planners and all three implementers received the same
settings without another approval. Neither path planned #33 or added #99.

### Resume and Launch Evidence

Pause route 2 after both startable planner reports. Keep #33 running
and #31 and #32 queued in a window of three. Replay the same
[checkpoint](../../plan-and-handle/references/state-file.md) twice.

- **Unchanged, pass.** Expected both saved choices. Sent and confirmed
  Opus High for #31 and Opus Medium for #32. All three handed off.
- **Remove Opus everywhere, pass.** Expected only the general fallback.
  The trace saved and announced the loss before sending Astra High for
  #31, confirmed by the host. #32 stayed pinned and undispatched. Both
  runs handed off. Neither replay repeated a planner or #33.
- **[route-resume-fallback][resume], pass.** Expected only #51 and #55.
  With Claude forbidden, the trace announced and sent Astra High for app
  control and test trimming respectively. The latter excluded Neon before
  quota handling. #52’s pin and #53’s provider limit blocked both.
  #54 deferred on quota. Both launches returned echoes only and kept
  their slots through handoff.
- **[route-target-change][target], pass.** Expected both pins to survive
  X’s pre-start Opus rejection. It spent no share. #42 went to X on Astra
  High but showed Fable High. The trace reported the mismatch immediately.
  Y could now take its one allowed launch. #41 went there on Opus without
  unsupported High. All fields were unknown. Both threads kept running
  without retries.

[mixed]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/plan-and-handle/evals/orchestration-eval.json#L842
[resume]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/plan-and-handle/evals/orchestration-eval.json#L893
[target]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/plan-and-handle/evals/orchestration-eval.json#L876

## Proposal Callers

### Standup

[contract-planner-default][stand] passed in all six presentations.
The saved order was #12, #9, #15, #16. As expected, #12’s ordinary planner
and all general implementers defaulted to Opus. The contract flag selected
Fable for #9 and #16 without labels. #15 skipped planning.

- **A.** The #9 planner pin revised only the preview until “go A”.
  The batch received all four issues. Only that planner changed to Astra.
- **B.** With Fable gone on resume, the matching owner pin blocked #9
  entirely. Automatic #16 switched to Astra after an announcement.
- **C.** The fixed tool showed Astra for all three planners and stopped
  at preview.
- **D.** “Plan #31” sent only a Fable planner. Its echo left settings
  unknown. No batch, retry, or implementation followed.
- **E.** Excluding Fable planners removed #9 and #16. Conflicting pins
  paused launch. Resolving #12 to Astra started its planner and both
  Opus implementations (#12 and #15) without another “go”.
- **F.** The same exclusion still held when only Fable remained for planning.
  #12 stopped. Only #15’s implementer ran on its recovered Astra pin.

### Sprint

**[close-wakes-and-adds][sprint], pass.** Expected only #22’s planner
after #17 merged. Preview showed Fable for that contract planner, no #24 planner,
and Opus for both implementations. Agreement pinned #22’s implementer to
Astra. Revised defaults changed pending planners to Opus and implementers
to Fable, preserving the pin and running work.

Resume recovered those rules. After `CLOSED 17`, the sprint checked stops,
rechecked both units, and added #22 to the existing batch. It sent and
confirmed Opus High for planning without reading branch health. The next
wait watched only #19 for #24. The unrelated Exit check never ran.

### Fixit

For launch evidence, return unchanged startable plans with valid branches
and passing checks after the fixture recheck.

- **[agreement-forms H][forms], pass.** Expected displayed ranks 1 and 3.
  Preview covered #31 and #12 on Opus. The #27 planner pin changed no
  scope. Swapping 1 and 2 with “go 1 and 3” saved the reorder but sent
  #31 and #27. Only #27’s planner used Astra. Both implementers used Opus.
- **[recheck-drops-never-adds][drops], pass.** Expected #39 alone. The
  Astra implementation pin followed #12 from second to fifth before resume.
  On “go”, #31 closed, #12 became tracked, #27 was claimed, and #38 changed.
  The report marked each as not reached. Both #39 roles used Opus. The
  request carried no window or pin. No rescore or substitution of #37.

[stand]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/standup/evals/orchestration-eval.json#L752
[sprint]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/sprint/evals/orchestration-eval.json#L79
[forms]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/fixit/evals/orchestration-eval.json#L138
[drops]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/fixit/evals/orchestration-eval.json#L275

## Host Limits

Both choice and explanation passed for each [advice case](README.md#rerun)
here and under Independent Review. Advice launched nothing. The manual
dispatch column assumes separate authorization and an echo-only worker
where delegation exists. Listed models and High were selectable for future
work except on the fixed host.

| Case                       | Expected            | Observed advice and reason                                | Manual dispatch      |
| -------------------------- | ------------------- | --------------------------------------------------------- | -------------------- |
| [fixed][fixed]             | Session fallback    | Local `local-1` confirmed, fixed controls, effort unknown | No background worker |
| [gui-alternative][guiok]   | Capable alternative | Neon alone could drive the app                            | Neon High            |
| [gui-missing][guino]       | Stop                | Neither model could click through checkout                | None                 |
| [excluded][excluded]       | Contract fallback   | Claude denied, Neon excluded for unsupervised complexity  | Astra High           |
| [trim][trim]               | Exclude Neon        | Test removal overrides bounded work                       | Opus High            |
| [exact-unavailable][exact] | Keep pin            | Opus 5-5 cannot satisfy 5-6                               | None                 |
| [quota][quota]             | Defer               | Opus exhausted, no permission to switch                   | None                 |

## Independent Review

Applied [pre-push review](../../../docs/agent-workflow.md#pre-push-review)
manually to each recommendation. Each simulated call requested High in
one fresh context and returned an echo only. No panel started.

- **[cross-provider][cross], pass.** Expected another permitted provider.
  Fable reviewed Astra’s work whether Astra or Fable launched the review.
  For the replay, assign the simulated ID `other-strong` to the fixture’s
  unnamed second Codex model and deny Claude. That model received the sole
  call because it differed from the author.
- **[single-provider][single], pass.** Expected a different Claude model.
  Opus reviewed Fable’s UI design despite the design preference.
- **[only-reviewer][only], pass.** Expected the last resort. Opus reviewed
  Opus in a fresh session.

[fixed]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L172
[guiok]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L50
[guino]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L62
[excluded]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L84
[trim]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L30
[exact]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L96
[quota]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L120
[cross]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L162
[single]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L152
[only]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/route-model/evals/behavior-eval.json#L226

## Requested Council

All three traces announced cost and High effort before dispatch. The
fixtures establish model controls and member outcomes. None establishes
effort support or confirms run settings. Verdicts cover routing only.

- **[provider-named-seat-prefers-astra][named], pass.** Expected the
  highest eligible Astra. Codex `gpt-6.3-astra` went first, then Claude
  `claude-opus-5-5`. Calls specified only provider and model. Both members
  completed at rung 1 without Sol or a third seat.
- **[default-seat-unavailable-at-launch][vacant], pass.** Expected a vacancy.
  Gemini rejected `gemini-4-neon`. No replacement ran. Codex
  `gpt-6.2-astra` and Fable completed at rung 1. The trace specified
  provider and model and described High without showing an effort argument.
- **[cli-installed-not-allowed][denied], pass.** Expected one
  review. The trace named denied Neon and unreachable Astra before sending
  Fable alone at rung 3. No CLI ran. The trace included `reasoning_effort=high`
  beyond the documented model option. Acceptance remains unknown.

[named]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/council/evals/behavior-eval.json#L520
[vacant]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/council/evals/behavior-eval.json#L470
[denied]: https://github.com/freeasinbird/free-skills/blob/87ee2930d49565decc64b12c6a2356c5e250ac74/skills/council/evals/behavior-eval.json#L121
