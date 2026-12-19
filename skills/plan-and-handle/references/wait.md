# Waiting on Route 1 Threads

## §wait-script

`wait-for-handoff.sh` ships beside `SKILL.md`. Run it as a background command,
so that its exit wakes you. It watches the forge and, where it can, the
threads. Run it with `--help` for the full contract.

```text
wait-for-handoff.sh --repo <owner/name> [--branch <name>]...
  [--issue <number>]... [--thread <branch>=<thread-id>]...
  [--thread-state <command>] [--seen <branch>=<token>]...
  [--interval <seconds>] [--max-rounds <n>]
```

- **`--repo`:** This repository. On a host other than `gh`'s default, set
  `GH_HOST` for the script.
- **`--branch`:** The branch of one running implementer. Repeat it for each.
  The script needs at least one `--branch` or `--issue`. It refuses a name
  outside the safe shape with a usage error (exit 64) before any forge read.
  `SKILL.md` Check the Plan states the shape.
- **`--issue`:** An issue to watch until it closes. A pull request's number
  works too. Repeat it for each. The branches are checked first. Pass it only
  with a `sprint`: for a batch it keeps open (`SKILL.md`, A Batch Kept Open),
  or by itself before that batch's first unit starts. In a batch kept open, it
  takes the issues `sprint` names and the numbers that section adds for units
  held by `§exclusive-with`.
- **`--thread`:** The thread implementing a branch, for each thread the
  thread-state command can read. Leave the others out.
- **`--thread-state`:** A shell command that prints one thread's state. It
  gets the thread ID as `$1`, and its first line is `running` or
  `stopped <token>`. The token is one word that changes when the thread runs
  again and stays the same while it's idle. Pass it whenever you pass
  `--thread`, and leave both out when it covers no running thread. It must end
  by itself, because the script puts no time limit on it.
- **`--seen`:** The token of a stop you already read. It counts as running
  until the token changes. It needs a `--thread` for that branch.
- **`--interval` and `--max-rounds`:** Leave the defaults (120 seconds, 14
  rounds). They end the wait before a host that stops background commands at
  30 minutes does. Lower `--max-rounds` on a host with a shorter limit.

It prints one line on stdout and exits:

| Line                       | Exit | Meaning                                                                      |
| -------------------------- | ---- | ---------------------------------------------------------------------------- |
| `HANDED_OFF <branch> <pr>` | 0    | The handoff signal holds. The slot is free.                                  |
| `STOPPED <branch> <token>` | 0    | The thread stopped without the signal. Read its final message before acting. |
| `CLOSED <issue>`           | 0    | The watched issue closed. It frees no slot and doesn't say why it closed.    |
| `WAITING <rounds>`         | 3    | The round limit ended the wait. By itself it frees no slot.                  |

Exit 64 is a usage error, 69 means `gh` is missing, and 70 means it couldn't
create a temporary file. Each is a fault to fix, never a freed slot.

A failed read never ends the wait. It prints `READ_FAILED <branch> <what>` or
`UNKNOWN_STATE <branch> <line>` on stderr, and the branch is read again in the
next round. A failed issue read prints `READ_FAILED #<issue> issue`, and is
read again the same way. Read stderr when the script exits.

A `CLOSED` line only says that the issue's state is closed. A merge, a close
as completed, and a close as not planned all print it, and whoever can close
the issue can cause it. A close counts as a merge only when a merged pull
request closed the issue, or an account that can write to its repository
closed it as completed. So read the forge again before you start anything on
it: a sprint reruns its recheck first, and you rerun a held unit's launch
checks. Drop a closed number before the next run, or that run reports it again
at once.

Two things follow from keeping the marker in the PR's body:

- **A rewritten body can drop the marker.** That delays the wake and never
  frees a slot. The thread's stop with a handoff report still frees it.
- **The marker can reach a commit message.** In a repository whose merge or
  squash message uses the PR's body, it lands in that commit's message.

## §thread-state-examples

These are examples of a thread-state command. The rules in `SKILL.md` govern
on every host, including any host without one here. Check an example against
your host before relying on it: run it on a running thread and a finished one.

### T3 Code (Example)

Checked against the `t3` command on 2026-11-28. Save it to a file in the
session's temporary workspace, then pass
`--thread-state "$(cat <that file>)"`:

```sh
t3 thread show --json --messages 0 "$1" | python3 -c '
import json, sys
t = json.load(sys.stdin)["thread"]
s, run = t["status"], t["latestRunId"]
if not run:
    print("unknown", s, "with no run")
elif t["pendingRequestCount"]:
    print("stopped", "%s:request:%s" % (run, t["itemCount"]))
elif (s in ("preparing", "queued", "starting", "running", "waiting")
      or t["blockedOnThreadWait"]):
    print("running")
elif s in ("completed", "interrupted", "failed", "cancelled"):
    print("stopped", run)
else:
    print("unknown", s)
'
```

- **The token is the latest run ID.** It changes only when the thread runs
  again. `updatedAt` doesn't work: it keeps changing on a finished thread, so
  every restart would report the same stop again.
- **Background tasks don't decide.** A thread whose run waits on a subagent,
  an awaited command, or an awaited PR watch already has the status `waiting`.
  `pendingBackgroundTasks` also lists a dev server or a finished PR watch. If
  it counted as running, a thread that ended with one would never read as
  stopped.
- **A pending request counts as stopped,** so a question reaches the owner.
  An answered request continues the same run, so the token adds the item
  count to tell a second request from the first. This state hasn't been seen
  live.
- **A yield it can't see.** A thread that waits on an unawaited command shows
  `completed`, so it reads as stopped. Its final message says it's waiting,
  and `--seen` covers it.
- **This machine only.** A thread ID belongs to one environment, so the
  command fails for a thread on another machine. For those, read
  `references/machines.md` §host-examples.
- **Ending the turn.** After starting the script as a background command, call
  `t3_background_wait` with its task ID before you end the turn. Otherwise the
  thread may not stay working.
