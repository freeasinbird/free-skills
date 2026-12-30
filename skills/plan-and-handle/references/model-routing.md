# Models for Batch Roles

## §preview

A proposing skill can call this section directly. Take its listed units
(proposal IDs work before filing), requested roles, task and exit checks,
known classification, overrides, and available host facts. A planner alone
is enough. Use §decisions for just those roles and return the decisions,
including conflicts and unknowns, to the caller.

Stop there. Preview grants no authority. Skip the batch procedure, including
authorization, filing, claims, wake tests, state writes, and launches.

## §decisions

Use the same steps for preview and an assigned batch. For each role include
only the work and checks it performs. Writing a plan for live verification
needs app control only if the planner must operate its interface too.

1. **Match only listed work.** For either role, accept model, provider, and
   effort rules by role, exact issue label, or issue number. Check named
   labels against the repository and read each issue's labels once when
   needed. Match selectors only against actual labels. A tracker's contract
   flag can guide a preference but can't supply a label.
   A selector never adds work. A specific exception can override
   a role default, such as “implementers on A except B for #9”.
   After explicit exceptions, keep each unit's applicable provider
   restriction on every fallback.
2. **Check the whole set.** Ask before launch about nonexistent labels or
   incompatible explicit rules, including two different pins matching the
   same role through a label and a number. In preview flag any checks that
   lack facts. Resolve effort independently as `SKILL.md`, Effort for Each
   Role, says. Never treat a trial as a lead assignment.
3. **Carry agreed decisions forward.** Match the approved proposal to its
   issue, even if the batch request lists only numbers. Keep its task, exit
   checks, classification (including a tracker's contract flag), constraints,
   and choices. After filing, match selectors against the new issue.
   Apply every matching model, provider, and effort rule over automatic
   choices. Check for conflicts again. Fill missing decisions and verify
   conditional ones. Approval never turns a preference into a pin.
4. **Choose per role.** Read `route-model` and its preference table when
   listed or installed beside this skill as `../route-model/SKILL.md`.
   Give it that role's task and checks, classification, assignments, and
   host options checked under §launch. Use task planning for planners and
   implementation for implementers. Follow its exclusions, preference order,
   and fallback rules. Mark unsettled requirements. A UI path alone doesn't
   imply design, and a mockup alone doesn't settle engineering.
5. **Without that skill,** disclose its absence. Honor explicit choices.
   For other roles use the eligible session default and identify it as
   such. Under a provider restriction use only eligible models from that
   provider, in host order if the session model doesn't qualify. Leave
   other gaps unresolved.

**Mid-run changes** apply to future runs, including permitted replans and
relaunches. A running or reentered delegate keeps its settings. A routing
rule alone never adds, requeues, or restarts work.

- **Additions.** New rules in a message adding units cover just those
  additions unless the owner explicitly includes existing units or changes
  the batch rule.
- **Revisions.** Replace only the settings the owner revises, even in a
  message adding other units. Apply a new batch default to pending runs
  and later additions alike. Keep label and issue exceptions unless the
  owner replaces them or explicitly includes every unit.
- **Record and announce** changed choices and retained exceptions before
  launch.
- **Resolve conflicts before starting the affected work.** Record the
  question and ask. For conflicting model, provider, or effort assignments
  mid-run, mark units with conflicting future runs waiting on owner.
  For an unknown label, apply that hold to every unit in the rule's scope
  with a future run in that role, before filtering by label. An additions-only
  rule can hold only those additions.
- **Continue unrelated work.** An answer clears only the routing question.
  Run the usual checks before any permitted start.

For each unit and role give the task, provider and exact model ID, winning
rule and source, reason, explicit pin and provider constraints if any,
requested effort and its source (High by default), and any fallback or
blocker. A pin stays explicit even if the same model would win automatically.
List unknowns and what the target can set separately from any run evidence.
Mark a skipped planner as already planned.

## §launch

Check eligibility when choosing and again just before each launch. In
preview use available facts only, mark unknown capabilities conditional,
and report any missing launch prerequisite separately.

- **Verify the role's work.** Recheck its own exit checks and all
  `route-model` task exclusions when available. Include new requirements
  from the verified plan. A newly excluded model is ineligible even when
  pinned, such as Neon when the plan calls for trimming tests.
- **Retest a computer use choice.** When an automatic choice rests on
  computer use, reread `route-model`'s current test before each launch, even
  on resume. Apply it to this role's own work and checks, including the
  verified plan for an implementer. Never reuse another unit's answer. Record
  the interface action this role must perform itself, and announce it if no
  earlier message named it. If there is none, repeat §decisions, then record
  and announce the change.
- **Verify the target.** Require host and project permission, all required tools,
  and the provider and model on the same route. Use the target's actual
  inventory and option names. Look up a model missing from a partial list
  before deciding it's absent or lacks effort support. A fixed route offers
  only its known model. Say which controls are missing.
- **Keep the choice where possible.** Check planners only on the planner
  tool's default machine. For implementers, look across the recorded
  qualifying machines before changing models. A missing model rules out
  that pairing only. Apply Place Each Launch, including project checks,
  pressure, guide, caps, and shares. A temporary limit calls for waiting or
  trying another eligible unit under those rules. It never justifies a
  model change or relaxing a limit.
- **Keep a trial's lead distinct.** Exclude a unit's candidate from
  automatic lead choices for that unit and stage only. Ask before launch if an explicit
  lead pin matches it. Never choose, substitute, or test the candidate.
- **Defer known quota exhaustion** on any otherwise chosen account unless
  the owner directs otherwise. Never probe quota or switch to evade it.
- **Change only when necessary.** Keep an eligible saved choice on resume
  or relaunch, unless it failed the computer use retest. If it no longer
  qualifies anywhere, leave a pin unresolved. For an automatic choice repeat
  §decisions with current facts and all constraints, excluding any pairing
  that couldn't qualify or launch. A failed computer use retest alone excludes
  no model. Record and announce any change and its reason before launch.
- **Stop that assignment** if eligibility can't be verified, no choice
  qualifies, or quota defers it. Record and report it as not dispatched,
  with the reason. Continue with other units. Never implement without a
  required planner's startable report.
