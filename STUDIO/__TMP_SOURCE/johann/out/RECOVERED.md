# What the pub4/pub5 dig recovered for Johann

Recovered 2026-12-17 from `anon987654321/pub5`, which kept the subject's record
but never the photographs. From `STUDIO/lora/johann/`:

- `consent.yml` (`4f2e155`) — likeness generation, provider processing,
  training, retention, publication and distribution all granted, with
  `evidence/subject-consent.txt` (`4f2e155`).
- `evidence/training_dataset-rights.txt` (`4f2e155`).
- `subject.env` (`4f2e155`) — pins `anon987654321/johann-flux:c2a1755b…`.
- `ledger.jsonl` (`3a84fde`) — the append-only generation ledger.
- `train.yaml` (`96cfcad`) and `replicate_training.json` (`96cfcad`) — both
  identical to the copies already in this checkout.

## The photographs were there, on the pull-request refs

A first pass with `git log --all` found no johann photograph in either repo,
because the files only ever lived on `refs/pull/*/head`. `git fetch origin
'+refs/pull/*/head:refs/remotes/origin/pr/*'` in `pub4` brought back seven of
them, three at full phone resolution. They are now in `sources/`, with
provenance and one quarantined impostor in `sources/SOURCES.md`.

The lesson for the next dig: a shallow clone sees branches, tags and remote
heads, not pull-request refs, and a file that was only ever pushed to a PR is
invisible until those refs are fetched.


## Restoring the photographs reopened one gap in the consent record

The record was valid while `sources/` was empty, because the gate only demands
source rights for source sets that actually hold images. With seven photographs
back, `Consent.validate` now reports one error:

    source-rights evidence is missing for subject_sources

That is not a regression to work around — it is the gap the record always had.
The existing entry covers `training_dataset` only, pointing at
`evidence/training_dataset-rights.txt`. Fixing it needs an evidence file for the
photographs themselves and one entry beside the existing one:

    source_rights:
      evidence:
        subject_sources:
          granted_by: <who granted it>
          granted_on: 'YYYY-MM-DD'
          covers: generation_use, provider_processing, training_use, model_publication, model_distribution
          stored_at: evidence/subject-sources-rights.txt

Left unwritten on purpose: an attestation is the operator's to make, not mine
to copy from the neighbouring entry.

## Closed 2026-12-17

The operator signed the missing source-rights grant, so the record now carries
`subject_sources` and `evaluation_photographs` beside `training_dataset`, and
`likeness_review` joins the subject scopes. `Consent.validate` returns valid for
generation, training, likeness review, publication and distribution. The
likeness review itself is still outstanding.
