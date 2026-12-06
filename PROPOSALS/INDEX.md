# pub6 — proposals index, 2026-12

Status: PROPOSAL. This index lists the five module-level proposal files
submitted under the current review cycle. Nothing here is implemented
or merged by this file. Each entry below links to its module file and
records the admission state.

Authority: this index sits under `MASTER/constitution.yml`. Admission of
any individual item still requires its own before/after diff and
evidence receipt, per `EVIDENCE_BEFORE_CLAIM` and `SMALLEST_EFFECTIVE_CHANGE`.
This index is not a second task queue and does not supersede `TODO.md`.

## Files

| Module  | File                                                   | PR  | Admitted |
|---------|--------------------------------------------------------|-----|----------|
| MASTER  | [MASTER/PROPOSALS/2026-12-proposals.md](../MASTER/PROPOSALS/2026-12-proposals.md)   | #30 | 0 / 7    |
| RAILS   | [RAILS/PROPOSALS/2026-12-proposals.md](../RAILS/PROPOSALS/2026-12-proposals.md)     | #31 | 0 / 8    |
| OPENBSD | [OPENBSD/PROPOSALS/2026-12-proposals.md](../OPENBSD/PROPOSALS/2026-12-proposals.md) | #32 | 0 / 8    |
| STUDIO  | [STUDIO/PROPOSALS/2026-12-proposals.md](../STUDIO/PROPOSALS/2026-12-proposals.md)   | #33 | 0 / 8    |
| BIZ     | [BIZ/PROPOSALS/2026-12-proposals.md](../BIZ/PROPOSALS/2026-12-proposals.md)         | #34 | 0 / 8    |

`Admitted` is a count of items in each module file that have been
individually landed with evidence. The initial state is zero across the
board; updating this column requires the admitting PR, not this file.

## Admission procedure

1. Pick one numbered item from a module file.
2. Open a PR that implements that item only. Include:
   - the before/after diff,
   - the measured evidence (test output, lint run, rendered artifact hash
     as appropriate to the module),
   - the scope statement from the proposal item, verbatim.
3. On merge, update this index's `Admitted` column and, where relevant,
   the owner file (`MASTER/constitution.yml`, `RAILS/apps.yml`, etc.) in
   the same PR.
4. Do not bundle items across modules. Shared-engine impact review
   (see `RAILS/README.md`) still applies within RAILS.

## Scope boundary

- No proposal file authorizes a change to vm23, publication of a BIZ
  plan, release of STUDIO media, or a new MASTER law.
- `MAIN_PUBLICATION_AUTHORITY` governs who can merge to `main`. This
  index does not alter it.
- `apps.yml`, `apps.horizon.yml` and `deploy_inventory.json` are
  untouched by the proposals.
