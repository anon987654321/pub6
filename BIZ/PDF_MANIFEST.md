# PDF manifest — built PDFs untracked from git

Untracked from git in Wave 1 of the 2026-12-18 sweep (proposal removed; [sweep critique](../MASTER/COUNCIL_LOGS/sweep_critique_02203f7.md) keeps its record): every tracked PDF in BIZ is a build artifact of a committed HTML sibling and regenerates on demand by printing that source. Regenerated files may differ from these hashes by producer metadata (timestamps, PDF id); content is what matters.

Recorded 2026-12-18 at head `38fb48bf`. Total: 2,997,739 bytes.

| file | bytes | SHA-256 |
| --- | --- | --- |
| `bob.pdf` | 521493 | `e1220d72e2c723eddcbf06dc02e7a846115e37ed0f100a2f8d10083d4960a02f` |
| `bob2.pdf` | 204207 | `36494b81a5a33b14a34759afbcdf3dd20ca1333619b688c434799bca81e47a89` |
| `bob3.pdf` | 28261 | `37734bddf00267ff6591769e570aab3ca65b6dde6a65bc14336919fdb23d29fd` |
| `htu.pdf` | 184489 | `8af5c602486021db94985287e37902b9aae26d6aed5a4fe1ffa937eaf450489b` |
| `fetat.pdf` | 306843 | `bb49b6ad7ef94ea6723715d62b8d15bb008e6b366548a5861e3bf5a20e472d9a` |
| `parametric_shoes.pdf` | 1067062 | `1c61f375144f37e4aabc11f0df72c8f7d92002992fcde729dea348012780fdd1` |
| `self_constructing_hospital.pdf` | 608761 | `83a686f801cdc152f5bd588b968561fb162ab3a3f5194bd2885a5fd47b9cdb14` |
| `self_constructing_space_ship.pdf` | 76623 | `d28d65aba9277cd0c0e9bdff774d664fe5ae7b3427327eacd8309c623a45e6b2` |

Sources: `BIZ/fetat.html`, `BIZ/parametric_shoes.html`, `BIZ/self_constructing_hospital.html`, `BIZ/self_constructing_space_ship.html`, `BIZ/__templates/bob.html`, `BIZ/__templates/bob2.html`, `BIZ/__templates/bob3.html`, `BIZ/__templates/htu.html`

Document-family pipeline, 2026-12-23: `data/families.json` declares five business profiles —
`business-plan`, `funding`, `legal`, `corporate`, `financial` — each authored as its own template
(`__templates/business_plan.html`, `__templates/funding_request.html`, `__templates/legal_framework.html`,
`__templates/corporate_profile.html`, `__templates/financial_overview.html`). `verify.rb` checks every
profile for coherence (the `biz-family` meta names its profile, the register title is the one leading
h1, the prose and accessibility floors hold) and reports `families: 5 profiles; N coherent; M awaiting
print`. The PDFs print from the templates on demand (`chrome --headless --print-to-pdf`), stay untracked
like every PDF here, and the pair path owns the PDF floor. Printed 2026-12-23 from the templates with
Chromium: all five pairs verified, `--compare` reports full lexical overlap per family (196/196,
148/148 words on the first two checked), and the overall verdict stays INCONCLUSIVE until the eight
plan pairs are also printed in the same run.
