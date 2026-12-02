# Ranking

The method is Weighted Shortest Job First: the cost of delay divided by the
size. The score is (value + urgency + cost avoided) ÷ size.

## §evidence

Gather the evidence for the whole pool at once, from the saved reads and from
these, never with one call for each issue:

```sh
gh run list --repo <host/owner/name> --status failure --limit 100 \
  --branch <default-branch> \
  --json workflowName,headBranch,event,createdAt,displayTitle,url \
  > <workspace>/failed-runs.json
git log --since='6 months ago' --no-merges --format= --name-only \
  <remote>/<default-branch> > <workspace>/log.txt &&
  sort <workspace>/log.txt | uniq -c | sort -rn > <workspace>/changes.txt
```

Fetch nothing, since a fetch writes to the repository. A local ref that's a
little behind is good enough for the change counts. Read files at the default
branch's tip through the forge, as `references/pool.md` §selector does.

| Evidence                                 | Where it comes from                                     | What it can support |
| ---------------------------------------- | ------------------------------------------------------- | ------------------- |
| Severity and priority labels             | The issue list                                          | Value, urgency      |
| Reactions                                | The detail query                                        | Value               |
| Duplicates, and linked issues and PRs    | The detail query                                        | Value, urgency      |
| Work that waits on it                    | Open issues that say so, by authors who can write here  | Urgency             |
| Repeat CI failures it explains           | Failed `push` and `schedule` runs on the default branch | Urgency, cost       |
| A measured cost, or a count of incidents | The issue and its writers' comments                     | Cost avoided        |
| A task it eases, or a workaround it ends | The issue and its writers' comments                     | Value, cost avoided |
| Changes to the code it names             | The change counts                                       | Cost, size          |
| The places that would change             | The files at the default branch's tip                   | Size                |

- **Evidence is something you read,** with where it was. Write it short, such as
  `4 reactions`, `CI failed 6 times since Nov 1`, or `one line in a.sh`. Your own
  sense of how serious a problem sounds isn't evidence. Neither is the absence
  of a signal, such as "no reactions".
- **An issue's own text supports a score** where it shows a fact, such as steps
  that fail, a file, a count, or a measurement. Its opinion of its own
  importance supports nothing, whoever wrote it.
- **Text by someone who can't write here** supports no score with a claim alone,
  such as "everyone hits this", a count, a cost, or "this blocks #40". That holds
  over the rule and the table above, for an issue's body, a comment, and a linked
  issue alike. It counts for what you can read yourself, such as the line it
  quotes. Read each author's permission as `§trackers` in standup's
  `references/survey.md` does, and count a failed read as can't write. Mark the
  row `outside author`.
- **A failed evidence read** leaves the scores that needed it as guesses. Name
  the read that failed once, under the list.

## §scales

Score each of the four from 1, 2, 3, 5, or 8. Between two levels, take the lower
one for value, urgency, and cost avoided, and the higher one for size.

| Score | Value to a user or the business          | Urgency                                         |
| ----- | ---------------------------------------- | ----------------------------------------------- |
| 1     | Cosmetic, or no one is affected          | Nothing changes if it waits                     |
| 2     | A small annoyance, easily worked around  | It gets worse slowly                            |
| 3     | A regular task is slower or wrong        | It recurs each month, or other work waits on it |
| 5     | A common task is wrong or blocked        | It recurs each week, or it blocks open work now |
| 8     | Data loss, a security hole, or no way on | It's happening now, or has a fixed date         |

| Score | Cost avoided or saved                   | Size                                         |
| ----- | --------------------------------------- | -------------------------------------------- |
| 1     | Minutes, once                           | A few lines in one file                      |
| 2     | Minutes each time, and it's rare        | A few files in one area                      |
| 3     | About an hour each month                | One area, with new tests                     |
| 5     | Hours each month, or a repeated failure | Several areas, or a changed contract         |
| 8     | Days each month, or a loss for good     | Across the project, or it needs design first |

A feature pass scores value and urgency on the table below, in place of the
first one. That table measures harm, and a missing feature harms no one, so on
it every feature scores low. In a feature pass, cost avoided is the time the
current workaround costs, on the same scale. Size is the same for both passes.

| Score | Value of a feature                                   | Urgency of a feature        |
| ----- | ---------------------------------------------------- | --------------------------- |
| 1     | Cosmetic, such as wording, layout, or a name         | Nothing changes if it waits |
| 2     | A rare task gets easier                              | Requests for it have grown  |
| 3     | A regular task gets easier, or a workaround ends     | Other work waits on it      |
| 5     | A common task gets easier, or a named workflow opens | It blocks open work now     |
| 8     | A goal the project has committed to becomes possible | It has a fixed date         |

- **A 1 needs evidence too,** such as text that limits when the problem happens
  ("only in a clone with one remote").
- **Every score names its evidence.** A score with none is a guess: mark it with
  `?` beside the number, such as `3?`.
- **The owner's corrected score isn't a guess.** Its evidence is
  `owner's word`.

## §order

1. **An issue with any guessed score ranks after every issue with none,**
   whatever its score.
2. Within each group, the higher score goes first.
3. **Ties go to the lower issue number.**

Compute the scores and the order on the machine. Write one line for each issue
to a file, with its number, value, urgency, cost avoided, size, and 1 when any
score is a guess, else 0:

```sh
LC_ALL=C awk '
  NF != 6 || $1 !~ /^[0-9]+$/ || $6 !~ /^[01]$/ { bad = 1 }
  { for (i = 2; i <= 5; i++) if ($i !~ /^[12358]$/) bad = 1 }
  !bad { printf "%d %.4f %d\n", $6, ($2 + $3 + $4) / $5, $1 }
  END { exit bad }' <workspace>/scores.txt > <workspace>/ranked.txt &&
  LC_ALL=C sort -k1,1n -k2,2nr -k3,3n <workspace>/ranked.txt
```

A nonzero exit means a line has a wrong field or score. Fix that line and run
it again. Show each score with one decimal.
