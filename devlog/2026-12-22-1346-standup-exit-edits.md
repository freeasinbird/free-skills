# Let Standup Make the Tracker Edits Its Exit Remedies Need

The owner decided in #692 that standup makes the tracker edit for a stranded
Exit item once they agree to the exact lines. This revises one rule in
[the Exit-check note](2026-12-14-1352-standup-exit-checks.md), that the owner
edits Exit wording and tracker links. That rule was a planning default. In
practice a filed issue stayed outside the tracker the owner had filed it for,
until they pasted the lines themselves. Its reason still holds: filing a unit
settles neither the gate nor its scope. The owner now settles both by agreeing
to the printed lines.

- **A script prints the lines the owner agrees to.** Lines an agent composes
  can differ from the ones it later writes. The preview and the write share one
  comparison, so what's shown is what's written, except for the new issue's
  number.
- **The writer is separate from `tracker-write.sh`.** That command writes only
  what the refresh computes, and `tracker-reconcile.sh` depends on it. Passing
  it owner-agreed text would have weakened that guarantee for every merge.
- **The script lists what may change and refuses the rest.** It has no override.
  A refused edit goes to the owner as text to paste. A general tracker editor
  would have let one word cover a whole-body rewrite.
- **It never ticks a box.** A tick needs its own proof at the tip, so it stays
  a separate action.
- **A change by anyone else ends the agreement, even on an unrelated line.**
  Merging the edit into new text would write a body nobody had checked. The
  session's own verified writes don't end it, or a tick and an edit agreed in
  one reply could never both run.
- **A duplicate found after the report is offered, not linked.** Its title,
  number, and edges aren't the ones the owner read.
- **Linking without a demonstrated gap is a question.** The issue covers links
  only for a demonstrated gap, so standup asks before any other one.

- **A box that stays ticked keeps its gate.** The review before the first commit
  reworded a ticked item and left it ticked, which claims an unproven outcome.
  The script now refuses that, and refuses connecting a unit to an item that
  stays ticked. Correcting only the evidence still keeps the box.

GitHub has no conditional update, so an edit that lands between the script's
last read and its write is still lost. The forge's edit history recovers it.

Revisit when GitHub offers a conditional update, or when owners often paste
edits the script refuses, such as items that span several lines.
