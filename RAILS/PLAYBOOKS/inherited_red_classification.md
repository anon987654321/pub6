# Classifying an unregistered red: inherited or new

`run_apps.rb` reports a red file with no row in `known_app_failures.yml`.
Before repairing or registering anything, establish whether this landing
caused the red or inherited it: the push gates deliberately run only the
cheap contract suite, so an inherited red can reach a landing invisibly. The
census that earned this procedure is
`RAILS/COUNCIL_LOGS/rails_receipt_lane_glm_20261218.md`; the runner and the
ledger it enforces are `RAILS/test/run_apps.rb` and
`RAILS/test/known_app_failures.yml`.

## Procedure

1. Note the head under test (`git rev-parse HEAD`) and the failing file and
   test names from the receipt line.
2. Rebuild the base revision, the revision the landing started from, in a
   throwaway worktree: `git worktree add ../base-check <base>`.
3. In that worktree, run the failing file only, with the lane environment
   `RAILS/test/off_host_lane.md` prescribes.
4. Red at base: the red is inherited. Register it in
   `known_app_failures.yml` with a reason and the revision that accepted it,
   never a bare filename.
5. Green at base: this landing owns the red. Fix it in scope or revert the
   change that broke it. Do not register a red this landing caused.
6. Remove the worktree. A throwaway worktree is never a second checkout.

## Earning receipts

- `RAILS/COUNCIL_LOGS/rails_receipt_lane_glm_20261218.md`: the inherited-red
  census, six reds classified by exactly this base rebuild.
- `RAILS/COUNCIL_LOGS/llm_ergonomics_glm_20261219.md`, item 2: the incident,
  full-suite reds invisible because nothing on the push path ran the app
  suites, and the runner that turned the archaeology into a diff.

## Evidence class

test_suite_receipt: the census rested on measured suite runs at both
revisions, not on reading the diff and guessing which side introduced the
failure.

## Retirement

Retire this playbook when `run_apps.rb` gains base-revision comparison, so
an unregistered red is answered mechanically, or when two consecutive
sessions cannot reproduce step 2 on the current lane. When the last playbook
in this directory retires, remove the directory with it.
