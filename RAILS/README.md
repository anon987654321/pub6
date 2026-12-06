# Rails apps

Software for everyday life. Find out what is happening in your city, make
something of the clothes you already own, discover software, or order dinner.
These applications share engineering where it helps and keep their own
character where it matters.

- [Brgen](brgen/README.md) is a local network for conversations, places,
  marketplace listings, dating and media across cities.
- [Amber](amber/) helps people organize their wardrobes and put outfits together.
- [BSDPorts](bsdports/) helps people find and explore BSD software packages.
- [MASTER](../MASTER/README.md) provides an assistant with a web face.
- [Mr Damascy](mrdamascy/) handles ordering for a Bergen kitchen.

The active inventory lives in [apps.yml](apps.yml). Brgen's city services
are engines inside its own application. Brgen, Amber and BSDPorts share
common Rails components; MASTER and Mr Damascy stand alone. Production
uses the inherited SQLite and Falcon deployment on vm23; pub6 readiness
has not been established.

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
marked for agents to ignore. Operator-dependent acceptance is listed in [TODO.md](../MASTER/TODO.md); older
references to pub5's retired operator registry are historical. Rules for working in the tree are in `CLAUDE.md` beside this file, and
each app keeps its own contract in an `AGENTS.md`. Product copy keeps each
brand's voice; technical documentation follows the shared editorial standard
in [MASTER/AGENTS.md](../MASTER/AGENTS.md).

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
master does not mount the engine and is not copied: it runs in place under
`/home/dev/pub5/MASTER/web`, deployed by `OPENBSD/bin/vps_deploy_master.sh`,
and its own `CLAUDE.md` governs it.

The following cross-app commands and paths describe the inherited pub5
workflow. The CSS builder is restored at `MASTER/tools/rails/build_all_css.rb`.
Other inherited operator tools and `MASTER/bin/operator` remain incomplete;
restore or replace their required capabilities before use. From the
repository root, use `MASTER/bin/operator cities` to list the owned apexes in
`apps.yml` without starting Rails. The `triangle` command boots
the live entries on their declared ports. `premerge` runs premerge proof,
`coverage` runs the full coverage pass, and `ci` delegates to the
`bin/ci` in each app for RuboCop, Brakeman, bundler-audit and tests.
The design tokens come from `MASTER/data/tokens.yml`, and the shared engine's
`design_tokens.yml` is a file generated from it, not a second source.

## Authority and derived copies

RAILS is not a secondary copy of MASTER. It is the authoritative product tree for its Rails applications and shared engine. MASTER governs shared constitutional policy and common tooling; RAILS owns application behaviour, product data and its deploy inventory. Within RAILS, `apps.yml` is the active app/deploy inventory, `apps.horizon.yml` records ideas that are not active work, and each app or engine owns its implementation contract.

The DNS primary/secondary analogy applies only where one source deliberately publishes a derived copy. `MASTER/data/tokens.yml` is the design-token authoring source; `RAILS/__shared/design_tokens.yml` is generated from it. The shared engine's deployed copies are runtime artefacts of the tracked source, not independent places to author fixes. Refresh and verify a projection from its owner; never repair drift by creating a second writable source.

This is one authoritative owner per concern, not one authority for every concern. Keep product decisions and application implementation in RAILS, shared Laws in MASTER, host and service truth in OPENBSD, and media-production truth in STUDIO. When a change crosses those boundaries, record the contract and evidence at the owning boundary rather than flattening the trees into one hierarchy.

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

The checks are rows in `MASTER/checks/checks.yml`, run by `MASTER/checks/runner.rb`,
which can list them. Most run in process. The source checks read text, and the
rendered checks drive Chrome over the DevTools Protocol with a small stdlib
session, and measure what the browser laid out. Without Chrome the rendered checks
degrade to warnings, so a green run is not by itself evidence that anything was
measured. A check can only see what it globs. Shared views once sat outside every
check because the page inventory read each app's views and never the engine's, and
the inventory now names them explicitly.

Media work goes through the restored contract in `MASTER/contracts/studio.rb`.
It delegates to STUDIO's entrypoints using MASTER's bounded process runner.
Rails loads the authenticated legacy MASTER client at startup; it retains
the separate ingress protocol and does not fall back to the browser's
shared session. The new MASTER web runtime does not yet serve that ingress;
conversation integration remains unavailable until a session-isolated
service is restored and tested. STUDIO owns
postpro, replicate and dilla, and Rails does not load their classes. Provider
tokens belong in the app's env file on the box and never in credentials or source.
All three apps compile the same service worker from the engine's `pwa` directory,
and the styled error pages in the engine's `public` directory are copied into each
app at deploy.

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

The shared contract is `MASTER/data/laws.yml#visual_identity_contract`, and its
values are generated from `MASTER/data/tokens.yml`. Shared hierarchy and the
semantic signal may travel across apps; product dialects do not collapse into one
palette. Brgen retains its local editorial identity, Amber protects garment colour
and neutral presentation, and BSDPorts keeps its ultra-minimal white, classic-Google-style
search surface with Arial and blue result links. MASTER's face uses the signal on ink.
master shares Brgen's brand character by the operator's decision, recorded in `apps.yml`;
its pages still render only the face's own stylesheet. Review generated assets and
rendered screenshots, not source tokens alone.

## Monetisation and the ad visual contract

Advertising is governed, not sprinkled. MASTER audits rendered ads against
`tokens.yml#ad_visual_contract` through `MASTER/tools/visual/audit_ad.rb`
(rake task `ad_visual_audit`); this tree binds the source partials to the same
contract in `test/ad_visual_contract_test.rb`. The two surfaces carry their
disclosure differently and both ways are contractual: `_ad_slot` (AdSense)
renders nothing without an advertising-consent signal and labels itself
through `t("shared.advertisement")`; `_affiliate_feed_unit`
(Tradedoubler/Amazon) renders the `affiliate_disclosure` partial, marks every
outbound link `rel="noopener sponsored"`, and carries a per-link paid-link
mark. No ad partial may hard-code a hex color — every value resolves through
the token contract. The affiliate stack it binds to lives in the shared
engine: `Shared::Tradedoubler`, `AffiliateProduct`, `AffiliateVoucher` and
`AffiliateConversion`.

## Check or repair

Build CSS on a development machine with the application's locked gems installed:

```zsh
ruby MASTER/tools/rails/build_all_css.rb --app brgen
ruby MASTER/tools/rails/build_all_css.rb --check --app brgen
```

Omit `--app` to select every existing application stylesheet. The builder uses
Bundler and Dart Sass, without installing dependencies or downloading fonts.
The check reads built artifacts and shared tokens, not visual quality or
freshness. A missing artifact or failed compiler is a failure. Never build on vm23.

The six inherited interface lints are restored: spacing rhythm, CSS fallback
and declaration drift, shared empty-state actions and coverage, ad-hoc empty
copy, localization of interface text and accessible labels, and dialect token
drift. They retain the inherited baselines; those counts require a fresh
measurement. The remaining operator guards and full release runner are not
restored merely by recovering these checks.


From the repository root on a development machine:

```zsh
ruby MASTER/bin/master check RAILS
ruby MASTER/bin/master fix RAILS
ruby RAILS/test/run_all.rb
```

The first command checks source. The second attempts repairs with a local
model, then invokes applicable tests. The third runs the Rails contract
suite. Missing inherited tools or dependencies must be reported, not
treated as passing checks. A shared-engine change needs all affected
consumers; a rendered change needs browser evidence. Do not run these
commands on vm23.

## Public-page metadata contract

The central rendered `surface_schema` check measures the existing Brgen home, marketplace, cart, dating and messenger surfaces for unique title, description, absolute canonical URL, and Open Graph title/description/URL. The corresponding positive fixtures carry complete metadata, and focused MASTER tests prove missing/duplicate/relative metadata is rejected. These contracts do not yet replace the outstanding live audit of every owned
hostname, alias redirect, robots.txt, sitemap and JSON-LD document; that audit
stays open until its evidence lands.

## Response security headers

The RAILS contract suite also rejects literal JSON-LD `<script>` elements in view templates; views must use `SchemaHelper`/`Shared::SeoKit#json_ld_script`, whose serializer escapes HTML-significant characters before marking the JSON safe. The existing helper-level test covers a `</script>` payload. The root check runner's `security_headers_source` contract checks the shared Rails security-header initializer, relayd's edge headers, and both nonce-CSP initializers. CSP must remain app-owned: a global relayd CSP can replace the app's nonce-bearing policy and break the MASTER face. The check does not claim production enforcement; `PUB5_CSP_ENFORCE=1` remains a live operator change and must be verified against real vm23 response headers.

## Optional integrations

RAILS-side parks. MASTER's plugin loader does not scan this tree; these are
documented relocations, revived by git mv back plus the listed consumer
re-wiring. Nothing here is loaded by anything.
