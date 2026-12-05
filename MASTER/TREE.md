# MASTER tree

Quiet map of the constitutional product. Not a full inventory of cargo.

```
pub6/
├── MASTER/                 constitutional core + optional runtime
│   ├── constitution.yml     highest authority
│   ├── AGENTS.md           operator card
│   ├── CORE.md             in-scope map
│   ├── REFERENCE.yml       full law statements (promote to governing)
│   ├── bin/master          runtime entry
│   ├── lib/
│   │   ├── minimal_master.rb
│   │   └── master/         agent, tools, receipts, fix, …
│   └── test/
├── RAILS/                  applications (cargo)
├── OPENBSD/                host and deploy (cargo)
├── STUDIO/                 creative tools (cargo)
└── BIZ/                    business documents (cargo)
```

## List tool

`list` prints a **bounded tree** (default depth 4, max 200 entries):

- directories first, then files
- directories marked with `/`
- `.git` and most dotfiles omitted
- optional `pattern` flattens glob matches
- optional `depth` (1–8)

Laws in play: KANSO, BOUNDED_LOAD, SIGNAL_OVER_NOISE, UNIX_PHILOSOPHY, POLA.
