Hand back whenever the PR needs a person: the rework rule says stop, a finding
can't be resolved under it, CI stays red, the PR's own worktree holds its
owner's work, or the branch holds commits the owner hasn't approved. Hand back
nothing else. A PR handed back only so the owner can add the label again costs a
round trip and gains nothing.

A stop that a retry would clear isn't the PR's, and neither is one that comes
from the forge, this session, or the checkout it runs in. That includes a
command this session's permissions refused. Leave the labels alone for any of
these.
