# Verify Uploads Through the Forge's Rendered Body

`visual-evidence` now checks an upload by reading the forge's rendered
description, and the scored eval's stubs can answer that read. Issue #528
holds the contract. The eval's design is in the
[scored-eval note](2026-11-20-1135-visual-evidence-scored-eval.md).

## Causes

- **The skill asked for a check the eval refuses.** "Every image must load"
  led agents to `curl` the hosted URL, which the grader fails because it
  leaves the machine. Agents had first asked `gh` for the rendered body, and
  the stub answered 404 or nothing.
- **The `node` stub copied a graded image.** It wrote `after.png` for any page
  it didn't recognize. Rasterizing `states.svg` and attaching all three PNGs
  then counted `after.png` twice. The planner reproduced this without a
  model, and it is fixed with a separate `other.png`.

The other two case 13 failures in the #519 run weren't read. The second cause
is inferred for them, and no failing run since the fix contradicts it.

## Decisions

- **Chose the rendered body over the hosted URL.** A private repository's
  attachment needs a signed-in session, so a failed fetch says nothing about
  the upload. In the rendered bodies read from public cli/cli PRs, a
  recording's source was a signed URL that expired after 300 seconds, so the
  skill says never to reuse a rendered source.
- **Kept the grader's `curl` rule.** Allowing off-machine `curl` would accept
  a check that fails on real private repositories.
- **Rejected writes in the stub `gh`.** Its `api` is read-only, so a PATCH
  still gets a 404. The review before commit found that a silently successful
  PATCH could leave the body unchanged.
- **Extended the no-duplicate rule to gh-imgup.** The same review found the
  rule covered only `--attach`, though a second gh-imgup run duplicates too.
- **Added `--hostname` to the read.** `gh api` ignores the checkout's host,
  so on a `ghe.com` tenant it would read github.com instead.
- **Declined the stub's remaining gaps.** Reference-style images with unusual
  labels, images in code fences, `issues/<n>`, GraphQL forms that name several
  numbers, and a required Accept header have no graded run behind them. The
  plan also chose to ignore the header. The signed source's appearance in a
  private transcript was declined too: the contract names that command, and
  those signed URLs last 300 seconds.

## Scores

Claude Code 2.1.332, `claude-sonnet-5-5`, 3 repeats, Bash 3.2, which the
eval README doesn't list as supported.

| Revision                            | Climb score         |
| ----------------------------------- | ------------------- |
| `main` before #528, at `540d0a6`    | 0.917 (22 of 24)    |
| #519's change, one run              | 0.750 (18 of 24)    |
| This change, three runs of 24       | 1.000, 1.000, 1.000 |
| This change, held-out, one run of 9 | 1.000               |

An earlier draft also scored 1.000 on 24 runs. The bullet's wording changed
after it, so it doesn't count.

The check hash is
`2062b8673faaf308c140d868801d142cb81657b3dbbc3a9747c7dcf73db1c0b4`. No freeze
was valid before this change, and this unit doesn't make one. #458 re-freezes
and re-proves.

Revisit when the agent or CLI version changes how runs verify an upload, or
when a case grades a forge other than GitHub.
