# BSDPorts

<!-- about:bsdports -->
Find the port. Understand what comes with it.

Search the OpenBSD ports tree as you type. Each port has its own page with dependencies, security advisories and maintainer details.
<!-- /about -->

Rails 8.2.0.alpha, compatible Ruby (3.2+), SQLite, Falcon and Hotwire.
Search uses an FTS5 index of port names and comments in the same database.

The classic Google front page sets the visual direction: Arial, white,
`#202124` text, `#4d5156` secondary text, `#1a0dab` links and square corners.
Keep results compact and exact. Borrow OpenBSD's technical seriousness,
not a dark terminal theme. Share the engine's layout and accessibility
contracts with Brgen and Amber, not their visual dialects.

The interface defaults to Norwegian. The feature promise, stack and shipped
status live in `RAILS/apps.yml`, under `bsdports`.

`ports:import_now` reads a local ports tree and reports the loaded count.
Set `PLATFORM=openbsd` and `BSDPORTS_TREE_PATH=/usr/ports`.
`ports:import` queues the same work on Solid Queue.
When no local tree is present, the importer tries the signed HTTPS ports tarball only when
`BSDPORTS_PORTS_TARBALL=1`, a matching trusted signify key and the `signify` executable are
available, and free disk space is sufficient. Otherwise it uses the thin package index. That
index updates package names and versions; it does not authoritatively describe dependency edges,
so an index-only import preserves previously known dependencies.

NVD cross-reference is asynchronous and operator-only. Set `BSDPORTS_ADMIN_EMAIL` in
`/etc/bsdports.env` to the operator account's email address; leave it unset to disable manual
cross-reference requests. `NVD_API_KEY` is optional and changes the shared request interval, not
the authorization boundary. Cross-reference jobs reserve distinct database-backed request slots,
and the scheduled refresh queues work instead of making NVD requests inside a web request or
bulk refresh thread.

The shared engine's social routes (notifications, reactions, reports) are off here, because the
schema has none of their tables. Setting `BSDPORTS_SOCIAL=1` draws them, and it should wait
until the migrations land. Conditional GET is on for a port page and a maintainer page, keyed on
the viewer, because those pages carry a watch button and a comment form. The shared README
gives the reasons.

A deploy runs through `OPENBSD/bin/vps-deploy bsdports`, which runs `bsdports.sh` on vm23 and
copies the tree to `/home/bsdports/app`. The shared engine sits beside it at
`/home/bsdports/__shared`. Every deploy sheds amber and bsdports together, and relayd keeps
answering TLS while their ports are closed, so a site that looks alive from outside can be
down underneath. After any deploy, prove that `127.0.0.1:47312` answers `/up` and `/health`.
`/up` proves liveness; `/health` checks Solid Cache, Solid Queue and the database.

## Agent surface

`/llms.txt` indexes the public tree for answer engines. Each port page has a
plain-text twin at `/ports/:id/markdown`, and at `/ports/:id.md`, the suffix the
llms.txt convention names. The twin answers "what depends on this port" and "is
there an advisory" in one quotable sentence each. The HTML page names the twin
in a `Link: rel="alternate"` header, and answers a request that sends
`Accept: text/markdown` with the twin. The HTML page stays canonical.

The port page emits one JSON-LD `@graph` holding the SoftwareApplication and an
FAQPage for those two questions.

`indexnow:submit` tells Bing, Yandex and the rest which ports changed:

```zsh
INDEXNOW_KEY=... bin/rails indexnow:submit
INDEXNOW_HOST=bsdports.org INDEXNOW_HOURS=6 INDEXNOW_KEY=... bin/rails indexnow:submit
```

The key is served at `/INDEXNOW_KEY.txt`. Google ignores IndexNow; its sitemap
goes to Search Console. The shared README explains `Shared::IndexNow` and
`Shared::AgentSurface`.

## Try it

```zsh
cd RAILS/bsdports
PLATFORM=openbsd BSDPORTS_TREE_PATH=/usr/ports bin/rails ports:import_now
bin/ci
```

Port pages can also open a compact SVG dependency overview, bounded to 60 indexed packages and six levels. The full text tree remains available; this view uses only recorded dependency rows.
