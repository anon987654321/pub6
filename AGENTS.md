# pub6 repository guidance

Read `MASTER/AGENTS.md`, `MASTER/constitution.yml` and the relevant tree-local
`AGENTS.md` before changes. The constitution wins; this file records the
operator's standing workflow instruction for this checkout.

## Version control

Work in the existing checkout and publish to `main` only.

- Commit and push to `main`. Do not create feature branches, pull-request
  branches, worktrees or separate workspaces.
- Do not open a pull request to carry a change; land it on `main`.
- Before publishing, verify direct-publication authority under
  `MAIN_PUBLICATION_AUTHORITY` in `MASTER/constitution.yml`. If authority
  cannot be verified, stop and report; do not create a branch as a fallback.
- No force pushes and no history rewrites.
- Keep repository content local unless the operator authorizes publication.

## Reply style

Write to the operator in Strunk and White English.

- Short sentences. One idea each.
- Active voice. Name the actor.
- Omit needless words. Cut adverbs and hedges.
- Prefer the concrete and the definite. Give numbers.
- Put statements in positive form. Say what is, not what is not.
- Keep paragraphs to a few lines.
