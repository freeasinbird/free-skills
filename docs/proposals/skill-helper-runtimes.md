# Choosing a Runtime for Skill Helpers

**Adopted after [#689](https://github.com/freeasinbird/free-skills/issues/689).**
See the [decision](../../devlog/2026-12-20-0940-skill-helper-runtimes.md)
and [current checks](../project-checks.md#python-helpers).

Keep Bash 3.2 and BWK-compatible `awk` as the
default. Allow Python 3.9+ with only the standard library for helpers
that would otherwise implement a decoder or coordinate batches of
interdependent records. Budget one prerequisite probe and one Python
process for the whole batch. Require no standalone `jq` alongside Python.

Two helpers met the threshold at assessment time. Adoption leaves both
implementations and their prerequisites unchanged.

## When Python Would Earn Its Cost

Consider Python when at least one of these tasks belongs to the helper:

- **Decode nested JSON** from local files or child processes that would
  otherwise need a hand-written general parser.
- **Join batched results by key** across dependent reads, with separate
  recovery for missing records, or supervise concurrent workers and
  associate each result and exit code with its input.

Also require a documented safe path for users without Python. Keep a
single projection inside `gh` when possible. Line count, emitting JSON,
waiting for one command, and a table of state alone don't qualify.

At `34cd974`, `wc -l skills/*/*.sh` counts 17,198 lines in 21 files.
Two are sourced libraries. A nested comparator brings the total to 20
shell commands, plus one Node command. These are the non-evaluation
helpers under [skills](../../skills/), grouped by that rule.

| Candidate      | Files                                                                                    | Deciding work                                                                             |
| -------------- | ---------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| Yes            | `standup-survey.sh`                                                                      | Parses sibling JSON and collects tracker workers in waves.                                |
| Yes            | `tracker-refresh.sh`                                                                     | Joins batched unit and prerequisite reads, caches close evidence, and falls back per key. |
| No             | `find-guide.sh`, `scripts/compare-managed-blocks.sh`                                     | Resolve one configured command to its guide or compare marked text.                       |
| No             | `watch-review.sh`, `wait-for-handoff.sh`, `default-branch-health.sh`                     | Poll or walk history with command-specific filters.                                       |
| No             | `list-handed-back.sh`, `reapprove.sh`, `list-ready.sh`, `landed-since.sh`, `land.sh`     | Filter forge results, check permissions, or sequence landing steps.                       |
| No             | `base-landing-plan.sh`, `merge-cleanup.sh`, `worktree-inventory.sh`, `worktree-sweep.sh` | Inspect Git state, guard mutations, and report paths.                                     |
| No             | `reconciliation-ledger.sh`, `tracker-reconcile.sh`, `tracker-write.sh`                   | Validate a trace or serialize checked reads and writes.                                   |
| No new runtime | `trial-records.sh`, `capture.mjs`                                                        | Already use specialized tools with alternatives below.                                    |
| Libraries      | `handed-back-lib.sh`, `landing-record.sh`                                                | Sourced by shell callers, with no separate launch.                                        |

Revisit the survey first when a sibling schema changes or another parser
bug appears. Revisit refresh when batch recovery or dependency semantics
change. Its [original design](../../devlog/2026-10-14-1502-tracker-refresh-command.md)
favored the existing Mac tools and flag checks over a Python prototype.
Keep refresh read-only and writes separately verified. Require parity on
existing fixtures, artifacts, and exit codes before replacing either helper.

The [trial ledger](../../skills/trial-model/SKILL.md) uses standalone
`jq`. Without it, the agent still reports the trial in the transcript.
[Visual evidence](../../skills/visual-evidence/SKILL.md) allows another
capture method when Node 22+ or Chrome is unavailable. Python in
[contributor checks](../../scripts/check-skill-structure.sh) and
[planning evaluations](../../skills/plan-and-handle/evals/) says nothing
about a single-skill install.

## What Each Choice Buys

| Choice                   | Work the tools handle                                                                                  | Cost to users and reviewers                                                                                                                                      |
| ------------------------ | ------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Bash 3.2 and `awk`       | Run commands and filter forge responses with `gh --jq`.                                                | No new prerequisite. Users still need a compatible shell and utilities. Reviewers check local JSON grammar, escaping, record boundaries, keyed state, and waits. |
| Add standalone `jq`      | Decode files and pipes, traverse nested objects, and encode JSON strings.                              | Users without the binary lose that helper. Shell still owns process exits, filter failures, framing between commands, and coordination.                          |
| Allow Python selectively | Use `json`, dictionaries, and `subprocess` in one process. Keep nested data intact through validation. | Users without a suitable interpreter lose the fast path. Review shifts to field contracts, byte handling, subprocess arguments, and failure policy.              |

[GitHub CLI](https://cli.github.com/manual/gh_help_formatting) embeds
filtering for its own output. It cannot supply a `jq` executable for a
sibling's stdout. The [survey review](../../devlog/2026-12-19-1923-standup-survey-helper.md)
found that a control-character regex using `\u0000` failed under
`gh`'s gojq engine. Testing a standalone filter alone missed that
difference. Test retained filters under `gh` too.

In [standup-survey.sh](../../skills/standup/standup-survey.sh),
`j_parse` checks syntax and trailing input. Flattening keys once let a
literal `merge.oid` impersonate a field inside `merge`. The parser now
escapes path characters. Both alternatives can keep the keys distinct
by accessing nested objects directly.

**Decoding never establishes trust.** Check these same outcomes with
every implementation:

- **Missing tools.** Missing `gh` or a required refresh exiting 69 stops
  the survey with 69. An optional health helper exiting 69 leaves the
  survey running with health `unavailable`.
- **Malformed input.** A wrong-shaped issues response stops the survey
  with 4. Require exactly one health record, an object for the requested
  repository, and typed fields. Truncated JSON or a repository mismatch
  yields `unreadable` with no branch or tip. With `jq`, check cardinality
  as well as the filter exit code.
- **Unexpected status.** On health exit 0 accept only `red`, `running`,
  `passed`, or `no-checks` with a valid branch and tip. An unexpected
  status yields `unreadable`, clears `failed_commit` and `failed_checks`,
  and can preserve branch, tip, and `failed_read`. The survey never
  requests the parent walk that can produce `no-answer`. Exit 4 with
  `read-failed` also means `unreadable`.

The [offline suite](../../scripts/test-standup-survey.sh) passed all 29
cases on the Mac below, including missing tools, wrong-shaped issues,
and status `no-answer`. A separate run with the same fixture setup and
`{"repo":` followed by a newline confirmed the truncated case. These
exercise today's helper only.

**Keep worker outcomes separate.** Bash 3.2 lacks `wait -n`. The survey
starts up to `--max-jobs` children, saves each PID, waits for each one,
then starts the next wave. Adding `jq` changes none of this. Python can
pair each `Popen` with its input and output files. It still must bound
each wave, reap every child, preserve ordering, and propagate failures.

**Preserve bytes.** Both [land.sh](../../skills/land-approved-prs/land.sh)
and [merge-cleanup.sh](../../skills/merge-cleanup/merge-cleanup.sh)
use `json_escape` to map each path byte to the same numbered code point.
Landing skips a subshell for printable ASCII. A UTF-8 decoder would
change even valid multibyte paths and could lose invalid bytes. Keep a
byte conversion before `jq`, or in Python decode those bytes as Latin-1
before JSON encoding. Keep that convention separate from UTF-8 text.

## Who Has the Tools

Evidence checked 2026-12-19. Image manifests describe particular images.
Only the Mac with developer tools was exercised locally.

| Environment                                                                                                                                 | Availability and consequence                                                                                                                                                                                                                                                                                                                                                                  |
| ------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| macOS without Xcode or Command Line Tools                                                                                                   | [Apple](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools) documents the install prompt for developer tools. [Python's Mac guide](https://docs.python.org/3.14/using/mac.html) identifies `/usr/bin/python3` as a developer-tool link. A path alone proves nothing. Treat Python as unavailable without a working independent install. Probe `jq` separately. |
| macOS 27.2.1 arm64, developer tools installed                                                                                               | System `/bin/bash` 3.2.57, `/usr/bin/awk` 20200816, and `/usr/bin/jq` 1.7.1-apple worked. `/usr/bin/python3` selected Xcode's 3.9.6. The separate Command Line Tools 27.2 installation also ran 3.9.6.                                                                                                                                                                                        |
| [Ubuntu 24.04 amd64 server cloud image](https://cloud-images.ubuntu.com/releases/noble/release/ubuntu-24.04-server-cloudimg-amd64.manifest) | Includes Bash 5.2.21, Python 3.12.3, and `jq` 1.7.1. Other Ubuntu installations can differ.                                                                                                                                                                                                                                                                                                   |
| Debian 12                                                                                                                                   | Bookworm packages [Python 3.11](https://packages.debian.org/bookworm/python3) and [jq 1.6](https://packages.debian.org/bookworm/jq) separately. Neither is a direct dependency of [Git 2.39](https://packages.debian.org/bookworm/git) or [gh 2.23](https://packages.debian.org/bookworm/gh).                                                                                                 |
| [Debian 12 slim, amd64](https://raw.githubusercontent.com/debuerreotype/docker-debian-artifacts/dist-amd64/bookworm/slim/rootfs.manifest)   | Bash 5.2.15 and mawk 1.3.4, no Python, `jq`, Git, or `gh`. Check even the shell baseline in minimal containers.                                                                                                                                                                                                                                                                               |
| GitHub Actions hosted images                                                                                                                | [Ubuntu 24.04](https://raw.githubusercontent.com/actions/runner-images/main/images/ubuntu/Ubuntu2404-Readme.md) (20261129.29.1) lists Python 3.12.3 and `jq` 1.7. [macOS 15](https://raw.githubusercontent.com/actions/runner-images/main/images/macos/macos-15-Readme.md) (20261207.0896.2) lists Python 3.14.7 and `jq` 1.8.2.                                                              |
| Windows                                                                                                                                     | The [README](../../README.md#quick-install) covers skill installation. Native Windows helper support is unverified. Check tools inside the actual shell, including WSL if used.                                                                                                                                                                                                               |

**Git plus `gh` guarantees neither command on PATH.** On the Mac, I put
only symlinks to Homebrew Git 2.56.1 and `gh` 2.108.0 in an empty
directory. With `PATH` set to that directory in `/bin/bash`, both
`--version` calls and `gh help formatting` worked. Both `command -v jq`
and `command -v python3` failed. This probes discovery, not a clean OS.

To repeat the Mac checks, use `sw_vers`, `uname -m`, `xcode-select -p`,
and `pkgutil --pkg-info=com.apple.pkg.CLTools_Executables`. Run the
system binaries above with `--version`. For both `/usr/bin/python3` and
`/Library/Developer/CommandLineTools/usr/bin/python3`, use
`-I -S -c 'import json,sys; print(sys.version,sys.executable)'`.

**Use 3.9 as an API floor.** It covers both measured Apple interpreters
and supplies the needed modules and isolation flags. A 3.11 floor would
exclude both. No version is universal. [Upstream support for 3.9](https://devguide.python.org/versions/)
ended in October 2025. Use a maintained vendor build or a supported newer
release. A version check cannot establish patch coverage. Requiring
both Python and `jq` would exclude users missing either and duplicate
JSON handling.

## Launch Cost and Batching

Milliseconds on the Mac above, median (first to third quartile).
Each cell measures a whole group of fresh processes.

| Executable |               Empty |          One record |        Ten together |         Ten separately |
| ---------- | ------------------: | ------------------: | ------------------: | ---------------------: |
| Bash       |    1.50 (1.41–1.55) |                 N/A |                 N/A |                    N/A |
| BWK awk    |    1.30 (1.21–1.35) |    1.32 (1.25–1.40) |    1.45 (1.37–1.49) |    13.45 (13.31–13.73) |
| jq         |    1.57 (1.49–1.68) |    1.60 (1.49–1.63) |    1.61 (1.54–1.67) |    15.83 (15.54–15.93) |
| Python     | 12.32 (12.28–12.45) | 30.07 (29.84–30.26) | 30.02 (29.78–30.11) | 300.34 (299.81–301.49) |

Use the absolute paths above. Time these commands directly, without
a wrapper shell. Bash alone has no JSON decoder. The `awk` row measures
the shell solution's parser. Set `lib` to the contents of the survey's
`AWK_JSON_LIB` here-document, excluding its delimiters.

```sh
/bin/bash -c ':'
/usr/bin/awk 'BEGIN{exit}'
/usr/bin/jq -r empty
/usr/bin/python3 -I -S -c pass

/usr/bin/awk "$lib"'
{if(!j_parse($0))exit 1; print JDATA["status"]}'
/usr/bin/jq -r .status
/usr/bin/python3 -I -S -c 'import sys,json
for s in sys.stdin: print(json.loads(s)["status"])'
```

Use empty stdin for launch and newline-terminated
`{"repo":"o/r","status":"passed"}` for extraction. Send ten copies
in one call or one each in ten serial calls. From Python 3.9.6, time
`subprocess.run` with `perf_counter_ns`, piping input and output and
checking exit 0 and one `passed` line per record. Discard one warm-up
per cell. Sort 31 samples and take positions 8, 16, and 24.

This local test includes imports and pipe overhead. It excludes a
launcher probe, validation beyond extraction, network calls, and other
platforms. A second Python launch to check the version adds cost.
Batch first. In a [live ten-unit refresh](../../devlog/2026-12-19-1300-batch-tracker-refresh-reads.md),
cutting 11 `gh` calls to two took elapsed time from 5.423 to 1.841 seconds.
That separate result cannot predict a survey speedup from changing languages.

## Conditions for Adoption

1. **Check prerequisites before work.** A Bash launcher would check
   `command -v python3`, resolve a trusted executable, and probe it with
   `-I -S -c 'import sys,json,subprocess; sys.exit(sys.version_info < (3, 9))'`.
   Include all required modules in that probe. On a Mac with only Apple's
   shim, check for selected developer tools before invoking it to avoid
   an install prompt. Never install anything automatically.
2. **Preserve the caller's choices.** For a missing, broken, or old
   interpreter, leave stdout empty, explain the prerequisite and point
   to the skill's `SKILL.md` on stderr, and exit 69. Otherwise run the
   same executable with `-I -S`, the trusted absolute script path, and
   quoted arguments. Propagate its exit status. Invalid input stays a
   data error. Never retry a failed write through another path.
3. **Specify the fallback in each skill.** On 69, use an existing
   equivalent checked helper if available. Otherwise report the blocked
   operation and stop before acting. For example, without a complete
   survey, never infer readiness. Without verified refresh output,
   never overwrite a tracker.
4. **Isolate imports.** [Isolated mode](https://docs.python.org/3.9/using/cmdline.html#cmdoption-I)
   ignores `PYTHON*`, the script directory, and user site packages.
   Add `-S` to skip site initialization. A local probe with a raising
   `json.py` beside the script, that directory as cwd, and `PYTHONPATH=.`
   loaded Xcode's standard library. This also rules out ordinary sibling
   imports. It cannot protect against a hostile interpreter, script,
   or executable search path. Use trusted paths and argument vectors.
5. **Constrain inputs.** Bound untrusted input before parsing, require
   the expected shape, and define duplicate-key and numeric limits.
   Python's [JSON defaults](https://docs.python.org/3.9/library/json.html)
   admit nonfinite numbers and repeated names. Reject ambiguous records
   explicitly. Keep data out of shell source and filter programs.
6. **Test the floor.** Before shipping a helper, exercise macOS with
   `/bin/bash` 3.2 and BWK `awk`, plus Linux with Bash 5 and its default
   `awk`. Run the same offline fixtures with Python 3.9 and a current
   supported version on both. Test any proposed standalone filters
   against `jq` 1.6 and current on both. Assert the versions, including
   the launcher selection. [Today's Ubuntu jobs](../../.github/workflows/markdown.yml)
   missed an [empty-array failure](../../devlog/2026-11-18-2222-merge-cleanup-bash32.md)
   that broke 72 cases on Bash 3.2.
7. **Check the boundary.** Run `bash -n`, Python `compile()` without
   executing the helper, and static import checks against the minimum
   standard library. Reject undeclared dependencies and dynamic imports.
   Exercise missing, old, and broken interpreters, import shadowing,
   missing `jq`, malformed data, and exit propagation with controlled
   paths. Check that Python works without `jq` and 69 causes no writes.
8. **Check documented flags both ways.** At assessment time the structure
   checker recognized Python launchers but discovered only shell and JavaScript scripts.
   For paired launchers, inspect the Python entry point's AST for
   literal `argparse` declarations such as
   `parser.add_argument("-r", "--repo")`. Disable abbreviation, make
   help explicit, and reject computed flags. Attribute the options to
   the public launcher. Exclude evaluations. Extend discovery and
   `parsed_flags` in `scripts/check-skill-structure.sh` together.
   Cover valid, undocumented, and invented example flags plus an
   evaluation decoy in `scripts/test-check-skill-structure.sh`.
