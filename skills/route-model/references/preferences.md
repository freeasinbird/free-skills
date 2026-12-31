# Model Preferences

## §preferences

You can change these defaults, including the next choices. They describe
preferences without claiming measured rankings. Match the names to these
IDs in the host inventory. Council family seats follow the version rule below.

- **Astra** (Codex) `gpt-6.3-astra`
- **Fable** (Claude) `claude-fable-5-2`
- **Opus** (Claude) `claude-opus-5-6`
- **Neon** (Gemini) `gemini-4-neon`

| Role           | Assignment                                                       | Preferred                                    | Next choice                                                                |
| -------------- | ---------------------------------------------------------------- | -------------------------------------------- | -------------------------------------------------------------------------- |
| Any            | Operating an app's interface, including to verify a change       | Astra                                        | Eligible model with the required tools                                     |
| Any            | UI design or unresolved visual decisions                         | Astra or Fable                               | Opus                                                                       |
| Goal planning  | Architecture or large features                                   | Fable or Astra                               | Opus                                                                       |
| Goal planning  | Empirical, CI, performance, or operational goals                 | Neon                                         | Opus                                                                       |
| Task planning  | Contracts, Tier A, or complex invariants                         | Fable                                        | Astra                                                                      |
| Task planning  | Large cross-subsystem features                                   | Astra                                        | Fable                                                                      |
| Task planning  | Ordinary tasks                                                   | Opus                                         | Astra                                                                      |
| Implementation | General work, including settled designs                          | Opus                                         | Astra                                                                      |
| Implementation | Bounded work under a settled plan, especially CI and performance | Neon                                         | Opus                                                                       |
| Implementation | Removing checks or tests, trimming gates, or condensing prose    | Opus                                         | Astra                                                                      |
| Review         | One independent reviewer in a fresh context                      | Strong model from another permitted provider | Different model on the same provider, then fresh session on the same model |
| Council        | Requested panel                                                  | Three of Opus, Fable, Neon, and Astra        | Leave missing default seats empty                                          |

### Overlapping Tasks

- **Apply review and seat constraints first.** Within the remaining choices,
  prefer Astra for computer use, including design checked in the running
  app. Driving the interface through a CLI, such as a browser or simulator
  tool, counts as computer use when the role issues each step. Work whose
  live checks only start services, run existing tests, call an API, or run a
  ready-made capture script keeps its ordinary row, even if the role reviews
  the screenshots. So does work that hands its interface check to another
  session.
  If Astra is ineligible, use the other applicable rows to rank capable
  alternatives. Prefer the design row over ordinary role defaults when
  visual decisions remain.
- **Keep Neon out** of safeguard removal, test trimming, prose condensation,
  and unsupervised sensitive or complex planning. Apply this exclusion even
  to bounded work and fallback choices. Report any conflicting pin.
- **Use the bounded row** only when the plan also settles the engineering.
  A complete mockup alone still leaves ordinary implementation work.

### Independent Review

Choose one fresh context. Compare providers against the change's author.
Use the review row's order, respecting caller requirements and reviewer
orders within each tier. A fresh session on the author's model is the last
resort. If a fresh context is unavailable, say so. If the author's model
or provider is unknown and affects the choice, give conditional advice
or ask for the missing information.

### Council Seats

- **Default panel.** Choose the three families other than the lead's from
  Opus, Fable, Neon, and Astra. For other known leads choose Opus, Neon,
  and Astra. If the lead is unknown, ask for confirmation before seating.
- **Vacancies.** Keep unavailable default seats empty. Two remaining members
  can still review or score. One remaining default member gives a single
  review, with no Council. In scoring mode it gives no review or scores.
  With none, report no panel.
- **Named panel.** Named members replace the defaults. Keep the lead out.
  Never pad a named panel to three. Leave unreachable named seats vacant and
  never substitute for a named model. With fewer than two named members,
  ask whether to add one or report no Council.
- **Provider only.** Prefer Opus for Claude, Astra for Codex, and Neon for
  Gemini. For other providers, or if no version of the preferred family
  qualifies, choose another strong eligible model from that provider and
  explain the choice. Leave the seat vacant if none qualify.
- **Versions.** For default, provider-only, and named family seats, use
  the highest listed eligible version of the selected family. Exact IDs
  stay pinned.

### Worked Examples

Assume permission for all four models, no overrides, and a host that
offers model selection and High effort for future work. It confirms
neither setting for a run. These are recommendations only.

- **Implement a specified toolbar.** Choose Claude `claude-opus-5-6` at
  High under the bundled general implementation rule. The layout is
  settled, but state management still needs design. No live check is due.
- **Build device enrollment and check it against running services.** Choose
  Claude `claude-opus-5-6` at High under the bundled general implementation
  rule. The checks start a server and a database from a shell, so none
  needs app control.
- **Change a menu's status text and compare screenshots.** Choose Claude
  `claude-opus-5-6` at High under the bundled general implementation rule.
  The project's capture script opens the menu and saves the pictures, so the
  implementer operates nothing.
- **Trim redundant CI tests from an exact list.** Choose Claude
  `claude-opus-5-6` at High under the bundled test removal rule. Test
  trimming excludes Neon even with every edit spelled out.
- **Design a settings view and verify it in the app.** Choose Codex
  `gpt-6.3-astra` at High under the bundled computer use rule if its
  route has app control. If only Fable can drive the app, choose Claude
  `claude-fable-5-2` at High for the design and live check.
