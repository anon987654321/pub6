# pub6 architecture — the map

One constitution governs five trees. [MASTER/constitution.yml](MASTER/constitution.yml)
holds absolute authority; each tree's OPERATOR.md states its local contracts; the
TODO ledgers own open items; the COUNCIL_LOGS directories own critique history.
File counts below were measured at commit 2aba6a1e with
`git ls-files <tree> | wc -l`; re-run that command before trusting them.

## MASTER — 282 files

The constitutional agent for careful software work: it observes, checks, repairs,
counsels and records. `bin/master` is the entry point; `lib/master/` owns the
repair loop (`fix.rb`), the council (`council.rb`), receipts, perception, voice
and deploy tooling; `checks/` owns the source and live detectors behind
`bin/master check <tree>`; `test/` proves MASTER itself; `data/` holds design
tokens and evidence guidance. Nothing else in the repository outranks it, and no
repair runs on the production host (PRODUCTION_RESOURCE_STEWARDSHIP).

## RAILS — 3,894 files

Five Ruby trees and the operations shell around them.

- `__shared` (678): the rails-shared engine — controllers, helpers, services,
  jobs, policies, locales and styles consumed by every app (auth, consent,
  affiliate, billing, embeds, master integration).
- `brgen` (1,877): the city social-commerce app, hosting six embedded engines:
  marketplace (236), playlist (99), messenger (77), dating (57), maps (24), tv (83).
- `amber` (574): the fashion wardrobe app — mannequin, outfits, similarity,
  premium billing.
- `bsdports` (229): package discovery for BSD ports.
- `master` (28): the Rails face that serves MASTER's web UI and embeds.
- `test/` (root level): the cross-app contract suite (`run_all.rb`) plus the
  screenshot capture lane.
- Operations: `_deploy.sh`, `_bundle.sh`, `_service.sh` and siblings; the deploy
  matrix lives in [RAILS/apps.yml](RAILS/apps.yml) and aspirational work in
  [RAILS/apps.horizon.yml](RAILS/apps.horizon.yml).

## OPENBSD — 73 files

The infrastructure mirror: NSD zones, relayd and httpd configs, pf policy, rc.d
services, crontab and health scripts under `mirror/`. Deployed to the production
host only through the tracked pipeline with an exact-revision attestation.

## STUDIO — 257 files

Creative work: `dilla` (beat production, audio in manifests not git),
`postpro` (post-processing), `repligen` (generation lanes), `selfie` (portrait
and promo pipeline; large media untracked behind MANIFEST files).

## BIZ — 12 files

Business plans and documents; HTML sources are committed, built PDFs are
gitignored and recorded in `BIZ/PDF_MANIFEST.md`.

## How work moves

1. Findings come from checks, captures or council critiques (see
   `MASTER/COUNCIL_LOGS/` and `RAILS/COUNCIL_LOGS/`, indexed by the INDEX.md in
   each).
2. A /fix mission owns one product tree, repairs with failing tests first, and
   closes with critique over the pass diff.
3. Publication follows MAIN_PUBLICATION_AUTHORITY: authorized model families
   push to main; everyone else submits pull requests.
