# Direct License Writes on POSIX Shells

Chose to have `license-philosopher` write verbatim license texts straight to
disk on POSIX-shell hosts, over reading the full text into model context and
rewriting it with file tools. Writing straight to disk saves 5,000 to 11,000
tokens per setup (especially LGPL's two-file bundle) and removes verbatim
transcription risk.

## Decisions

- **Stage beside the target and rename, over redirecting directly to
  `<target>`.** A plain `gh api ... > LICENSE` truncates an existing license
  file before `gh` fails. Staging with `mktemp "<target>.XXXXXX"` keeps the
  temporary file on the same filesystem for atomic `mv -f`, ignores `TMPDIR`,
  and cleans up via an `EXIT` trap on any failure. `chmod 644` normalizes
  `mktemp`'s `0600` mode and any read-only bundled file permissions.
- **Check both routes explicitly for non-whitespace content, over a single
  trailing `grep` or size check.** `gh api --jq .body` prints a newline even
  for an empty or null body, so a non-empty file check isn't enough. Grouping
  each route with its own `grep -q '[^[:space:]]'` and terminating with
  `|| exit 1` guarantees a failed write never replaces `<target>` with
  whitespace or partial output.
- **Gate on POSIX shell capability, over adding PowerShell or helper-script
  routes.** Hosts with no shell or only a non-POSIX shell such as PowerShell
  (whose `>` redirection can re-encode files) fall back to reading the bundled
  text and writing it with file tools. Keeping one documented shell command in
  `SKILL.md` avoids shipping and maintaining a helper script.
- **Use bundled-only text without a POSIX shell, over invoking `gh` without a
  shell.** Without a POSIX shell, the agent can't redirect `gh` output straight
  to disk without pulling the full text into context anyway, and the bundled
  copies already supply the five canonical texts.
- **Verify opening lines (`head -n 3`), over reading the whole written file.**
  Reading the full file back would discard the token savings. Checking the
  opening lines confirms the file isn't empty or swapped (for LGPL, GPL-3.0 in
  `LICENSE` and LGPL-3.0 in `LICENSE.LESSER`).
- **Keep API-first order without comparing bytes against the bundled copy.**
  Requiring byte equality with `references/licenses/*.txt` would make the
  bundled copy the only effective source and defeat API-first fetching.

## Refute-First Pass

Verified the documented command across `sh`, `bash`, and `zsh` (plain, `-e`,
`-C`, `-eC`, and `-euC`), with spaces in `<skill-dir>` and `<target>`,
read-only bundled files, and the `evals/README.md` `gh` stub.

- **Confirmed and fixed (partial stdout on failed `gh`):** In an earlier
  candidate command (`gh ... && grep ... || cp ...; grep ... && chmod ... && mv ...`),
  a failed `gh` call that printed partial non-whitespace stdout combined with
  a missing bundled file caused shells without `set -e` to fall through to
  the final `grep`, exit `0`, and overwrite an existing `LICENSE` with
  partial garbage. Reproduced in `sh` and fixed by grouping each branch with
  its own non-whitespace check and `|| exit 1`.
- **Confirmed and fixed (directory destination):** When `<target>` is a
  directory or a symlink to a directory, `mv -f "$tmp" "<target>"` moves the
  staged file inside the directory and exits `0`, leaving a stray temporary
  file behind. Caught by GPT 6.3 Astra's pre-push review, reproduced across
  `sh`, `bash`, and `zsh`, and fixed by failing fast with
  `[ ! -d "<target>" ] || exit 1` before staging.
- **Confirmed and fixed (interrupted fetch cleanup):** In POSIX `sh` (`dash`)
  and `zsh`, an `EXIT` trap alone doesn't run on `HUP`, `INT`, or `TERM`, so
  cancelling a hanging `gh api` call left the staged temporary file behind.
  Caught by GPT 6.3 Astra's pre-push review and fixed by adding
  `trap 'rm -f "$tmp"; exit 1' HUP INT TERM`, verified across `sh`, `bash`,
  and `zsh` on `SIGINT` and `SIGTERM`.
- **Disproved by check:** Blank, newline-only, and multi-whitespace API or
  bundled outputs are rejected without altering an existing target or leaving
  temporary files. `set -C` (noclobber) works via `>|`; `set -u` never trips;
  `EXIT` traps preserve nonzero exit status in `sh`, `bash`, and `zsh`; missing
  `gh` on `PATH` falls back cleanly; read-only existing targets (`0444`) are
  replaced cleanly; and `gh` receives the exact four arguments the eval stub
  expects.
- **Allowed by explicit decision (unread body):** Reading only opening lines
  would miss a wrong body under a valid license title. Accepted because all
  five bundled texts match the live API and a full read or byte diff would
  defeat the token savings or API-first order.
- **Allowed by explicit decision (symlink to a file):** `mv -f` replaces a
  `LICENSE` symlink pointing to a regular file without modifying the
  symlink's old target (verified). Symlinks to directories are rejected by
  `[ ! -d "<target>" ]`.
- **Allowed by explicit decision (non-POSIX `mktemp`):** `mktemp` isn't in
  POSIX itself, though standard on macOS and Linux. On a host lacking it,
  `mktemp` fails, the subshell exits nonzero without modifying `<target>`, and
  the skill tells the agent to stop and report the failure.

Revisit when a license text needs validation beyond opening lines, when a
non-POSIX direct-write route is requested, or if the eval stub's argument check
changes.
