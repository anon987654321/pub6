# MASTER tree

Quiet map. Not a full cargo inventory.

```
pub6/
├── MASTER/
│   ├── constitution.yml      highest authority (law ids UPPER_SNAKE)
│   ├── REFERENCE.yml         law corpus (prefer laws.yml when renamed)
│   ├── AGENTS.md CORE.md     pointers only
│   ├── bin/master
│   ├── lib/minimal_master.rb
│   ├── lib/master/           agent, tools, receipts, fix, …
│   └── test/
├── RAILS/ OPENBSD/ STUDIO/ BIZ/   cargo
```

## List tool

Bounded tree: default depth 4, max depth 8, max 200 entries; dirs first; `.git` skipped; optional `pattern` / `depth`. Omission is labeled (`… N more`).
