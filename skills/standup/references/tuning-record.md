# Tuning Record

Read this before a batch's first launch, since each launch's machine load goes in
the record.

## §tuning-record

Each batch, added units included, records how the limit worked. Show the numbers in
the final report: the peak concurrency, the machine load at each launch where
the host reports it, and the review wait (from the `at` time in a PR's handoff
marker to its merge, or still waiting).

Then append one JSON line to `~/.standup/<owner>-<repo>/runs.jsonl` on the
machine that runs the standup, creating the directory if needed:

```json
{
  "date": "2026-11-28",
  "repo": "owner/name",
  "machines": ["studio", "laptop"],
  "window": 6,
  "cap": 3,
  "brake": 12,
  "peak": 5,
  "launches": [
    { "at": "2026-11-28T14:02Z", "machine": "studio", "load": "cpu 41%" },
    { "at": "2026-11-28T14:03Z", "machine": "laptop", "load": null }
  ],
  "prs": [{ "pr": 310, "handed_off": "2026-11-28T16:40Z", "merged": null }],
  "brake_counts": [
    { "at": "2026-11-28T14:02Z", "waiting": 4, "oldest_hours": 20.5 }
  ]
}
```

- **One line.** The example is spread out to read. Write it on one line, with a
  JSON encoder, and only these fields. No titles and no issue text.
- **Cap:** One number when every machine had the same cap. Otherwise an
  object from each machine to its cap, such as `{"studio": 2, "laptop": 3}`.
  Read older lines' single number the same way; never rewrite them.
- **Load:** The reading the host reported at that launch, as a short string
  that names any severe pressure, or `null` when it reports none. With one
  machine, read it at each launch too where the host reports it.
- **Sources:** The batch's state file, the `at` time in the handoff marker in
  the PR's body, and the PR's merge time, `null` until merged. When the marker
  has no usable `at` or is gone, use the state file's handoff time, or your own
  record's. When the owner ran it with no brake, keep the launch and handoff
  facts in the session's workspace yourself, and write `"brake": null` with no
  brake counts.
- **Append only.** Never edit, reorder, or remove a line. A batch the owner
  resumes after its end appends a second line for what it launched since.
- **Where it can't be written,** the final report alone carries the numbers.
  Say so in one line, and don't write them elsewhere.
