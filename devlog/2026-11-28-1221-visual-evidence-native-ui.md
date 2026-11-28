# Cover Native App UI in visual-evidence

Issue #519 added native app UI to `visual-evidence`: a trigger in the
description, a `### Native App UI` subsection, a `## §native-capture`
reference section, and two trigger queries. The issue body holds the design
decisions the owner approved. This note records what implementation and
review added to them.

## Decisions

- **The description gave up wording only.** It names "a native app's window,
  menu, or menu bar item" and went from 1,013 to 1,023 characters against a
  1,024 cap. The trims: "Use this when" to "Use when", "Also use it when" to
  "Also use when", "screenshots that already exist" to "existing
  screenshots", "are about to put them" to "will put them", "the fix often
  destroys the _before_ state" to "a fix often destroys the _before_", and
  "before uploading" to "before upload". Every trigger, all three
  exclusions, and "mandatory" stay. One character of room remains, so the
  next addition needs its own trim.
- **Chose a probe that works for an app with no window.** The issue's probe
  rule was "the image doesn't show the app's window". A menu bar app has no
  window, so that rule sent the issue's own motivating case to "ask the
  user" every time. The rule is now "no window from outside the app that
  hosts the shell". The reference keeps the app's own window as the first
  thing to look for.
- **Chose a probe shot over a preflight call.** A reviewer noted that
  `CGPreflightScreenCaptureAccess()` through `swift -e` printed `true` on
  the test Mac, and it puts no desktop image in the model's context. The
  probe shot stays: the issue chose it, the call needs the Swift toolchain,
  and nobody saw what the call prints when the permission is missing.
- **Widened the permission ban to every permission.** The first draft
  banned granting "the permission", meaning Screen Recording. The reference
  also names Automation and Accessibility for UI scripting, which the ban
  didn't cover. The ban now has its own bullet in `SKILL.md` and names any
  permission. The reference gives the instances: resetting or editing the
  privacy database, and clicking through a permission prompt.
- **Kept "keep working" over "wait for the before shot".** A reviewer
  proposed that the agent wait for the user's _before_ shot before changing
  the UI. Declined: the issue decided the agent keeps working, and the user
  can take the shot from the old build while the source changes.
- **Accepted a larger subsection than planned.** The plan aimed at about 150
  words; the subsection is 252. The permission bullet, the request for the
  window or menu alone, and the pointer back to step 1 account for the
  difference. `SKILL.md` went from 2,614 to 2,920 words.

## Refute-First Findings

A fresh-context reviewer tried to disprove five claims about the diff.

- **Disproved by reading the path:** An agent on either native branch
  reaches the review under Compose and Attach before any upload command.
  The captured shots follow steps 1 to 6, and the user's shots enter at
  step 6.
- **Disproved by comparison with `origin/main`:** The trimmed description
  keeps every trigger and exclusion.
- **Confirmed, fixed:** The probe command wrote `probe.png` into the working
  directory, which is the project, while the text said "outside the
  project". A missed delete would have left a whole-desktop image there.
  The command now writes to `$TMPDIR`, and the reference says screen and
  rectangle shots stay outside the project.
- **Confirmed, fixed:** The permission ban covered Screen Recording only.
  See Decisions.
- **Confirmed, fixed:** "Say so there" in step 1 had no clear referent, and
  the "capture not possible" bullet never pointed back to that rule. It now
  says "in the handoff", and the bullet says No usable method applies when
  no screenshot arrives.
- **Confirmed, fixed:** The pre-push review found that the menu step ran
  the delayed shot before asking the user to open the menu, and that
  uncropped screen shots had no delete rule. The ask now comes first, and
  the uncropped file goes once the crop exists.
- **Allowed by decision:** The probe shot puts a whole-desktop image in the
  model's context before any review, since the review gates uploads only.
  The issue chose the probe shot; the file never enters the project.
- **Allowed by decision:** A whole-screen shot from the user is reviewed but
  not cropped by any rule. The skill now asks the user for the window or
  menu alone, and the review's checklist already flags other windows and
  notifications.

## Findings

- **Every command in the reference ran on macOS 27.2 with the permission
  granted.** The test target was a scratch AppKit app with a window and a
  menu bar item. `-l` captured a covered window, a stale id failed with
  "could not create image from window", and `-o` cut a 944 by 624 file to
  720 by 400. `-T` caught an open menu, and the window behind showed
  through the menu, which is why the reference says to clear what's behind
  the subject.
- **Nobody saw `screencapture` run without the permission.** Revoking it
  would have meant changing the owner's privacy settings. The text covers a
  failed command and an image without the windows, and doesn't say which
  one a given macOS version produces.
- **skill-creator's `run_eval` can't score these queries.** In an isolated
  root it scored 0 of 3 on four queries, including an existing positive.
  It counts a skill call only when it is the first tool call, and in an
  empty project the model lists files first.
- **A fixture probe met the trigger criterion, but doesn't show the
  description caused it.** The probe gives each run a small Swift
  repository and counts a skill load at any point, on `claude-sonnet-5-5`.
  The new positive loaded the skill in 3 of 3 runs. The new negative and
  the desktop-screenshot negative loaded it in 0 of 3. The old description
  also scored 3 of 3 on the new positive. The session behind #519 was long
  and spanned several commits; a one-request probe doesn't reproduce that
  miss.
- **The scored eval's `check=` hash changed.** The eval README and
  `trigger-evals.json` sit in the hashed directory. The proof from #441 no
  longer matches, and the next climb needs a new freeze and proof.
- **The scored eval no longer scores 1.000, with or without this change.**
  One climb-split run each on `claude-sonnet-5-5`, 24 runs per arm: the
  changed skill passed 18 and `origin/main` passed 22. Both arms failed the
  same two ways, in text this change doesn't touch. Under "Verify the
  rendered result", some runs fetched the hosted image URL with `curl`,
  which the grader fails as a call off the machine. Others attached an
  image twice. The cases that guard the upload rules (7, 10, and 11) passed
  3 of 3 in both arms. 18 against 22 is too small a sample to say the
  change made the two failures more common, and too large a gap to rule it
  out.

Revisit when a second native platform needs capture commands, when someone
sees what `screencapture` or the preflight call does without the permission,
or when a trigger eval can replay a long session.
