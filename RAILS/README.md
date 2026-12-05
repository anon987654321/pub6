# Rails apps

**Five Rails apps, one shared engine, and one Brgen process that answers to a
hundred hostnames.** Brgen is the city network. Its verticals are mountable
engines under `brgen/engines/`, not sibling app trees. Amber is the wardrobe;
BSDPorts searches the ports tree; the constitutional agent face (when present)
is separate cargo; Mr Damascy handles ordering for one Bergen kitchen. The apps
run on SQLite behind Falcon on vm23. Brgen, Amber and BSDPorts share one engine;
mrdamascy stands alone.

> **pub6 paths:** There is no nested `MASTER/` tree. See [PATHS.md](PATHS.md) and
> [cargo/README.md](../cargo/README.md). Constitutional core:
> [constitution.yml](../constitution.yml), [AGENTS.md](../AGENTS.md).

Hjerterom is restored separately at `RAILS/hjerterom` as an archived
source tree from pub4. It is not one of the active Rails apps and is not in
the deploy matrix; its vm23 service, DNS, certificate and relayd route remain
retired. The production database remains in the historical backup at
`/var/backups/pub4/hjerterom-20260812` on vm23 and has not been restored.

MyToonz is a standalone Rails 8.2.0.alpha app under `RAILS/mytoonz`, pinned
to the fleet's Rails source revision and local `pub5-shared` engine. Its
provider consent, bounded prediction polling, tests and Norwegian copy follow
the same application conventions as the active apps. It remains in the
recovered inventory, not the active deploy matrix: historical port 10008,
production database, provider token, service, DNS, certificate and relayd
route are not active or restored.

This README is the entry to the tree. Feature truth is `apps.yml`, which also
holds the ports, the domains and the stack versions, so nothing here restates
them. Planned work that is not yet real sits in `apps.horizon.yml` and is
marked for agents to ignore. Operator-only seams are tracked in issues or
tree notes (the old `MASTER/data/operator_seams.yml` path does not exist in
pub6). Rules for working in the tree are in `CLAUDE.md` beside this file, and
each app keeps its own contract in an `AGENTS.md`. Product copy keeps each
brand's voice; technical documentation follows the shared editorial standard
in [AGENTS.md](../AGENTS.md).

## Shared-engine impact review

A change to `RAILS/__shared` or a mountable Brgen engine is a cross-product
change until its consumers have been checked. Read the active consumer list
from `apps.yml`; trace the changed contract through each consuming app and
nested engine; compare its routes, authorization, data meaning, locales and
product-specific presentation; then run the shared tests and the affected
app/engine suites. A rendered or interaction change also needs browser,
viewport, keyboard and accessibility evidence for the affected surfaces.
Record which consumers were measured and which could not be run. Do not
homogenize Brgen, Amber or BSDPorts to make a shared implementation easier;
share stable behavior, not their distinct product identities.

Brgen serves the feed on every city apex in `Brgen::DomainRegistry`.
Its engines are reached on subdomains of those apexes, so
`dating.brgen.no` and `dating.lsangeles.com` are the same code under two city
names. The canonical engines live under `brgen/engines/`: dating, maps,
marketplace, messenger, and radio (playlist and tv). Food ordering is nested
inside marketplace at `brgen/engines/marketplace/engines/takeaway`. Anything
that counts Brgen's code must recurse through the entire `brgen/engines/`
subtree. Read `brgen/AGENTS.md` before touching a vertical, and
`brgen/README.md` before adding one.

The shared engine is the `pub5-shared` gem and lives in `__shared`. Each app
loads it by local path. On the box, the copy-tree deploy puts each app at
`/home/<app>/app` and gives it its own copy of the engine at `/home/<app>/__shared`,
a sibling and never a subdirectory. Syncing to the wrong one makes the asset
precompile a silent no-op. `__shared/README.md` describes what the engine owns.
A separate in-place "MASTER web" deploy under `/home/dev/pub5/MASTER/web` was a
pub5 layout; pub6 has no nested MASTER web app unless reintroduced as cargo.

Cross-app proof in pub6 is thinner than pub5's operator surface. Prefer:

```sh
bin/master check RAILS
cd RAILS/brgen && bin/ci
```

List owned apexes from `apps.yml` directly. App-local `triangle` helpers, when
present under this tree, still boot declared ports. Design tokens come from
`RAILS/__shared/design/tokens.yml`; the shared engine's `design_tokens.yml` is
generated from it, not a second source.

## Authority and derived copies

RAILS is not a secondary copy of the constitution. It is the authoritative
product tree for its Rails applications and shared engine. Repo-root
`constitution.yml` governs shared constitutional policy; RAILS owns application
behaviour, product data and its deploy inventory. Within RAILS, `apps.yml` is
the active app/deploy inventory, `apps.horizon.yml` records ideas that are not
active work, and each app or engine owns its implementation contract.

The DNS primary/secondary analogy applies only where one source deliberately publishes a derived copy. `RAILS/__shared/design/tokens.yml` is the design-token authoring source; `RAILS/__shared/design_tokens.yml` is generated from it. The shared engine's deployed copies are runtime artefacts of the tracked source, not independent places to author fixes. Refresh and verify a projection from its owner; never repair drift by creating a second writable source.

This is one authoritative owner per concern, not one authority for every concern. Keep product decisions and application implementation in RAILS, shared constitutional policy at repo root, host and service truth in OPENBSD, and media-production truth in STUDIO. When a change crosses those boundaries, record the contract and evidence at the owning boundary rather than flattening the trees into one hierarchy.

Production is one box. A deploy sheds amber and bsdports, and relayd keeps
answering TLS with their ports closed, so the outage looks like a hang and not a
server error. The deploy command restores them. If you deploy by hand, check
ports 61352 and 47312. Health is `/up` for liveness and `/health` for the depth of
Solid Cache, Solid Queue and the database. Secrets live in `/etc/<app>.env` on the
box, and no `config/master.key` is in git. `_deploy.sh` is the orchestrator,
`deploy.sh` a thin shim, and each app's own script sources the shared contract.
The apps default to Norwegian, so tests assert through I18n keys and never through
English literals.

Strict loading is on in every environment. Reading a lazy association off a record
fetched by id raises in test and in production, so check that before you report a
server error. Money is stored as integer minor units.

Constitutional and hygiene detectors for this tree run via:

```sh
bin/master check RAILS
```

App suites remain authoritative for behaviour. Media work is owned by STUDIO;
Rails does not load STUDIO classes. Provider tokens belong in the app's env
file on the box and never in credentials or source. Apps compile the service
worker from the engine's `pwa` directory, and styled error pages in the engine's
`public` directory are copied into each app at deploy.

## Outbound network boundary

Remote URLs, DNS answers and response bodies are untrusted. The shared
`Shared::OutboundHttp` boundary accepts HTTPS on port 443, refuses credentials
and fragments, bounds DNS names, rejects single-label search-domain lookups,
and checks every A and AAAA answer. A mixed public/private answer set fails
closed. IPv4-mapped, NAT64, 6to4, Teredo, unique-local, link-local, multicast,
documentation and reserved ranges are not public destinations.

The service resolves once and pins the socket to an approved public address.
It keeps the original hostname for TLS verification and SNI, disables
environment proxies, and bounds the response body and connection timeouts.
`LinkConverter#sync!`, `S2sPostbackJob`, and the Amazon Creators API use that
same address policy. The shared request path applies body caps, explicit
open/read/write timeouts and a hard total deadline including DNS resolution
(600 seconds maximum; the default is the largest socket timeout). Slow DNS
and slow-drip responses cannot hold a request open indefinitely. The Link Converter, S2S and Amazon callers use this
path instead of constructing their own HTTP exchange. `Shared::Scrape` applies
equivalent host-resolver pins to Chromium and blocks names it has not approved.
Net::HTTP does not follow redirects automatically. A future redirect flow must
re-enter this policy for each Location before connecting; it must never reuse
the original approval.

Keep outbound HTTP behind this shared boundary. A hostname allowlist or HTTPS
alone is not a substitute for classifying every resolved address and pinning
the actual socket.

## Visual identity

Shared hierarchy and the semantic signal may travel across apps; product
dialects do not collapse into one palette. Token source:
`RAILS/__shared/design/tokens.yml`. Constitutional principles for interface
honesty live in repo-root `constitution.yml`. Brgen retains its local editorial
identity, Amber protects garment colour and neutral presentation, and BSDPorts
keeps its ultra-minimal white, classic-Google-style search surface with Arial
and blue result links. Review generated assets and rendered screenshots, not
source tokens alone.

## Monetisation and the ad visual contract

Advertising is governed, not sprinkled. This tree binds source partials to
`tokens.yml#ad_visual_contract` in `test/ad_visual_contract_test.rb`. The two
surfaces carry their disclosure differently and both ways are contractual:
`_ad_slot` (AdSense) renders nothing without an advertising-consent signal and
labels itself through `t("shared.advertisement")`; `_affiliate_feed_unit`
(Tradedoubler/Amazon) renders the `affiliate_disclosure` partial, marks every
outbound link `rel="noopener sponsored"`, and carries a per-link paid-link
mark. No ad partial may hard-code a hex color — every value resolves through
the token contract. The affiliate stack lives in the shared engine:
`Shared::Tradedoubler`, `AffiliateProduct`, `AffiliateVoucher` and
`AffiliateConversion`.

## Running it

For ordinary edits, use the repository repair path:

```text
bin/master fix RAILS
```

(or a narrower path). Prefer the smallest complete proof for the changed paths:

```sh
bin/master check RAILS/brgen
cd RAILS/brgen && bin/ci
cd RAILS/__shared && bin/ci   # when present
```

A shared-engine change intentionally selects all dependent app suites. A
single-app change selects that app's suite.

Use the live app fleet only when a check actually needs running servers or a
browser. `triangle up brgen` starts one app; `triangle status` reports ports;
`triangle down brgen` stops only a process proved to belong to this checkout
and to an isolated process group, refusing foreign or unverified listeners. A full
`triangle up` is for cross-app rendered checks, not a prerequisite for source
tests.

Broad local acceptance:

```sh
bin/master check RAILS
cd RAILS/brgen && bin/ci
```

## Public-page metadata contract

Rendered surface checks (where present under this tree) measure Brgen home,
marketplace, cart, dating and messenger surfaces for unique title, description,
absolute canonical URL, and Open Graph title/description/URL. These contracts
do not yet replace the outstanding live audit of every owned hostname, alias
redirect, robots.txt, sitemap and JSON-LD document; that audit stays open until
its evidence lands.

## Response security headers

The RAILS contract suite also rejects literal JSON-LD `<script>` elements in view templates; views must use `SchemaHelper`/`Shared::SeoKit#json_ld_script`, whose serializer escapes HTML-significant characters before marking the JSON safe. The existing helper-level test covers a `</script>` payload. CSP must remain app-owned: a global relayd CSP can replace the app's nonce-bearing policy. `PUB5_CSP_ENFORCE=1` remains a live operator change and must be verified against real vm23 response headers.

## Optional integrations

RAILS-side parks. Nothing here is loaded by the pub6 runtime plugin surface;
these are documented relocations, revived by git mv back plus the listed consumer
re-wiring.
