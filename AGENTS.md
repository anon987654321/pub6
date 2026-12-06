# Repository guidance

pub6 succeeds pub5. The rewrite scope is MASTER/** only. At the recovery baseline, restore RAILS/, OPENBSD/, STUDIO/ and BIZ/ with exact pub5 Git tree identities, and retain the original root tooling and backlog. Do not relocate MASTER dependencies into the product trees to meet a size target. Root orientation documents may record the migration and its evidence.

Read [MASTER/constitution.yml](MASTER/constitution.yml), [MASTER/AGENTS.md](MASTER/AGENTS.md) and relevant tree-local contracts before changes. Preserve working commands, contracts, knowledge, security and evidence. Simplify implementations, not capabilities. Never truncate; process complete lossless parts or report incomplete coverage. Do not enforce arbitrary file or line budgets at the expense of function.

Follow `MAIN_PUBLICATION_AUTHORITY` in MASTER/constitution.yml for publication. Use main only when authorized; PR-only agents use a dedicated PR branch. No unnecessary branches or worktrees. Keep source local unless explicitly authorized. Do not run /fix or heavy validation on vm23. Do not claim readiness until the real /fix MASTER, /fix RAILS and /fix OPENBSD paths have been exercised and verified. See README.md for the recovery baseline.
