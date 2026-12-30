# ADR-0008: Run the UI tests after the merge, not before it

- Date: 2026-12-30
- Status: Accepted

## Context

A pull request's `check` waited for every test. Lint, the scripts' tests, and the unit and hosted tests took 12 to 19 minutes in CI; the 160 UI tests, in three parallel jobs, took 41 to 51, and one job was cut off at its limit of 60. A UI test that fails by chance on CI's slow machines held up a merge as a real failure does. The UI tests also grow with each issue, while the account runs at most five macOS jobs at a time, for all its projects.

shared-expense-tracker, another project of the owner's, runs its end-to-end tests after the merge (its ADR-0008), and turned down several simulators on one runner, which has 3 cores and 7 GB (its ADR-0017). That was not tried here.

50 of the 132 requirements are proven only by UI tests. The owner allowed this change on 2026-12-30.

## Decision

- A pull request's `check` waits only for lint, the scripts' tests, the unit and hosted tests, and the requirement trace over them.
- The UI tests run after each merge to main, and by hand on any branch, in four equal jobs. They block no merge. Unit and hosted tests don't run again on main: a merge needs a branch that is up to date with main, so main's tree is the one `check` saw.
- A requirement that only UI tests prove is marked `(ui)` in its spec. The trace check lists these for a pull request, and fails on main if one has no passing test.
- The implementer runs the whole UI target locally on the exact code before a pull request is ready, and its description names the commit and the result. The reviewer checks that this record is there.
- No build goes to TestFlight or the App Store from a commit whose UI run isn't green, and a red run on main is mended before the next merge.

## Consequences

- A pull request waits 12 to 19 minutes for CI instead of 41 to 60, and takes one macOS job instead of four. A run on main takes four, which leaves one.
- A fault that only a UI test finds on CI's machine is found after the merge: main can be broken for as long as it takes to see and mend it.
- Two merges in a row can hide whose fault it is: the second may be on main before the first's UI run ends, and of several commits that wait for one, GitHub runs only the newest.
- Before the merge, a fault that UI tests can find rests on a session's own run and its word for it, on one fast machine. The reviewer sees the record, not the run.
- A branch brought up to date with main without a conflict in the app or the UI tests keeps its record, so what the two changes do together is first tested on main.
- Someone has to look at main's run: nothing stops a merge while it is red but the rule.
- It is no answer to a UI test that fails by chance. Such a test still fails on main, and still has to be understood.
