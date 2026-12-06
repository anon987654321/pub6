# CORE

Five projects. One constitution. Work belongs to its natural owner.

| Tree | Owns | Start |
|---|---|---|
| MASTER | Laws, repair, agent runtime, shared contracts | [README](README.md) |
| RAILS | Web applications and their shared engine | [README](../RAILS/README.md) |
| OPENBSD | Infrastructure and deployment | [README](../OPENBSD/README.md) |
| STUDIO | Music, photography and film tools | [README](../STUDIO/README.md) |
| BIZ | Plans, proposals and document production | [README](../BIZ/README.md) |

## Before work

1. Read [constitution.yml](constitution.yml), then the applicable full laws in
   [REFERENCE.yml](REFERENCE.yml) (or laws.yml when present).
2. Read the owning tree's instructions, implementation, callers and tests.
3. Confirm scope and publication authority. Keep source local; never run repair
   or heavy builds on vm23.
4. Prefer deletion, direct correction and reuse. Preserve working behavior.
5. Read the completed diff, test affected behavior and record real evidence.
   Consequential changes need council review; visual and audio work need
   appropriate perceptual evidence. Name gaps rather than claim success.

Use plain dmesg-style status lines: `test0: 145 passed`, not aligned columns.
Preserve verbatim evidence. See DMESG_TRANSCRIPT.

This is a navigation aid, not a second constitution. Canonical rules win.

## MASTER paths

| Path | Role |
|---|---|
| constitution.yml | Authority, absolutes, method, principles |
| laws.yml or REFERENCE.yml | Complete law corpus |
| bin/, lib/, test/ | Runtime and behavioral proof |
| data/tokens.yml | Shared design values; product palettes remain owned |
| tools/design_tokens.rb | Generate and verify design projections |
| tools/rails/build_all_css.rb | Off-production stylesheet builds and checks |
| contracts/ | Stable cross-tree interfaces |
| [TODO.md](TODO.md) | Single human execution index |
| VERSION | Repository version |

The root contains only the five project trees and native integration entries:
Git ignore/attribute and editor rules, hooks, agent discovery files and GitHub
metadata. Git and agents discover these by location; moving them without a
replacement silently disables behavior. No project scripts or backlog at root.

From the repository root:

```zsh
ruby MASTER/bin/master agent-contracts --check
ruby MASTER/bin/master check MASTER
ruby MASTER/bin/master fix MASTER
```

Find full laws without scrolling the corpus:

```zsh
ruby MASTER/bin/master law
ruby MASTER/bin/master law --search typography
ruby MASTER/bin/master law BRINGHURST PRESERVE_FIRST
ruby MASTER/bin/master law --related SOLID
ruby MASTER/bin/master law --audit
ruby MASTER/bin/master law --evidence PRESERVE_FIRST REACH
```

Lookup distinguishes current rules from historical entries, including all
original statement metadata. Search lists every match; it is navigation,
not an applicability verdict. Audit distinguishes shared IDs from current and
historical-only entries, and lists registered narrow detectors, not proof of
full-law enforcement. Related laws follow explicit historical parent links.
The evidence guide names the kinds of proof and concrete acceptance questions
for every current law; historical-only entries remain available separately.
It is a review aid, not a verdict or a new source of policy. In repair,
`evidence-gap: LAW_ID reason` records a missing requirement in the model
reply and blocks PASS. A successful closing test cannot erase that gap.
Repair still receives the full governing corpus.

A passing mechanical check is not a live repair, rendered review or deployment.
