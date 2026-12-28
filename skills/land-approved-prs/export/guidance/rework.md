Rework a PR only when the landed change dictates the fix: a rename, a moved
file, a changed signature, or a test that now needs the new fixture.

Stop instead when the fix needs something the PR's issue or body didn't call
for, or a decision the landed change doesn't settle. Size is not the test. A
ten-line dictated fix proceeds, and a one-line fix that picks between two
defensible behaviors stops. Rework may make the PR true again on the new
default branch; it may not extend what the PR does.
