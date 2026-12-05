# pub6

The intended successor to pub5: the same five-tree operational repository, with a radically simpler MASTER. Only MASTER is the rewrite target.

- [MASTER](MASTER/README.md): constitutional agent, runtime and [playbook](MASTER/PLAYBOOK.md).
- [RAILS](RAILS/README.md): applications.
- [OPENBSD](OPENBSD/README.md): host configuration and deployment.
- [STUDIO](STUDIO/README.md): creative tools.
- [BIZ](BIZ/README.md): business documents.

## Recovery baseline

Source: pub5 main at `beb242470c82327376a61d822cea1692443953d8`. The existing pub6 histories are integrated into main; pub5 remains intact. The complete TODO.md matches the source blob exactly.

The earlier clean-slate rewrite is not an accepted operational successor. The complete recursive Git tree inventories at pub6 revision `3676fdd5738ef4dfadd616554528a1581fca395a` show these differences relative to the source (tracked non-tree entries, including mode differences):

| Tree | Source paths | Destination paths | Missing | Extra | Changed |
|---|---:|---:|---:|---:|---:|
| MASTER | 2972 | 70 | 2963 | 61 | 9 |
| RAILS | 4405 | 4428 | 5 | 28 | 42 |
| OPENBSD | 283 | 283 | 0 | 0 | 6 |
| STUDIO | 408 | 298 | 112 | 2 | 4 |
| BIZ | 71 | 72 | 0 | 1 | 1 |

Path counts are not capability counts. Differences do not prove lost functionality, but they prevent a claim of exact preservation. Restore the four source product trees and original root tooling before simplifying MASTER. Preserve the constitutional improvements and previous history without replacing the legacy runtime with an unverified subset.

## Restoration progress

BIZ, OPENBSD and RAILS now match the pinned pub5 Git tree hashes exactly. Their previous ported versions remain in main history. The original root tooling, including Git hooks, launch wrapper, configuration and scripts, is restored by object identity; root AGENTS.md and README.md remain recovery guidance. Some restored tooling depends on legacy MASTER paths that are not yet present. Do not treat the presence of a command as proof it works.

STUDIO remains unchanged from the previous v6 port. Its complete restoration is blocked by a failed transfer of the 6,089,611-byte tracked training archive (blob `c7b96077a0b5ccb0963fd8eb79dcd5ec22cd32ff`). The source remains intact in pub5. The complete legacy MASTER tree and pub5 commit ancestry are not yet imported. Continue recovery before simplifying or making deployment claims.

## Acceptance

- Verify the complete source product tree hashes, root tooling and backlog.
- Inventory and retain MASTER's public commands, runtime, web face, deployment contracts, knowledge and safety properties.
- Simplify through verified consolidation. File and line counts are diagnostics, not acceptance gates.
- Execute and verify /fix MASTER, then /fix RAILS and /fix OPENBSD on a non-production development host. Verify semantic repair, perceptual repair and actual independent council deliberation separately from mechanical checks.
- Retain full evidence, no truncation and no external source disclosure.

Status: INCONCLUSIVE. The full pub5 operational baseline and cross-repository ancestry have not been imported, and the complete integration suites have not been executed. No production deployment is authorized.
