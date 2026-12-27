# Keep Model Choices With the Work

For [#709](https://github.com/freeasinbird/free-skills/issues/709), we
chose to keep each role's decision beside the proposed action. Putting
every recommended model in the launch request would make an automatic
choice look like an owner instruction. If that model disappears, only
the automatic choice can change. An explicit pin still binds even when
the two IDs matched at preview.

An issue number in a model preference identifies whose settings change.
Reading it as a request to start the issue could add work the owner
never selected. Resolve the selection separately and carry decisions
by issue and role. That keeps a fixit reorder from moving a pin to
another issue and lets a waiting sprint unit retain its exception when
the batch default changes.
