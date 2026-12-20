# Allow Standard Library Python for Selected Skill Helpers

The owner approved the [runtime assessment](../docs/proposals/skill-helper-runtimes.md).
Keep Bash 3.2 and BWK-compatible `awk` as the default. Allow Python 3.9+
when a helper needs a general JSON decoder, dependent batches with
per-key recovery, or concurrent workers with individual results.

Requiring standalone `jq` would remove the survey's decoder but leave
the shell responsible for worker state and result framing. Requiring
Python everywhere would add startup and installation costs even to a
command lookup. A 3.11 minimum would also exclude both Apple interpreters
in the assessment. The API floor says nothing about security updates.

Use one checked Bash launcher pattern. A missing interpreter cannot
report its own absence. Matching the small launcher lets the checker
verify the prerequisite path without executing code from a skill or
trying to infer control flow from shell fragments.

Check a short list of full standard library module names. A newer
checker's own library would admit `tomllib`, which 3.9 lacks. Require
direct imports so that the probe loads `concurrent.futures` itself.
Importing just `concurrent` can miss a broken or absent submodule.

The [survey](2026-12-19-1923-standup-survey-helper.md) and
[tracker refresh](2026-12-19-1300-batch-tracker-refresh-reads.md)
qualify. The survey also serves sprint and fixit, and refresh runs once
per tracker. Changing either prerequisite affects callers beyond its
own skill. Revisit migration when the parser, worker coordination, or
batch recovery changes, or representative measurements justify it.
