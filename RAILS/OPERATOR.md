# Rails apps

The best software gets out of the way of everyday life.

Find your city. Wear what you own. Find the software you need. Ask a better
question. Share the engineering, not the personality.

- [Brgen](brgen/README.md): local conversation, places, commerce, dating and media.
- [Amber](amber/README.md): understand your wardrobe and build outfits.
- [BSDPorts](bsdports/README.md): find and explore BSD software packages.
- [MASTER](master/README.md): an assistant with a living web face.

[apps.yml](apps.yml) owns active features, ports, domains and stack versions.
Brgen's city services are internal engines. Brgen, Amber and BSDPorts share
Rails components; MASTER stands alone. vm23 runs the inherited SQLite and
Falcon release; pub6 readiness remains unproved.

Hjerterom, MyToonz and Mr Damascy were deleted 2026-12-08 at the operator's
request; apps.yml records where to recover them.

Ideas in apps.horizon.yml are not active work. See [backlog](TODO.md)
for outstanding acceptance. Historical operator references are not active commands.

Launch priorities: fast first render, reliable core journeys, mobile interaction,
accessibility and real commerce attribution. Measure latency, memory and errors
before adding infrastructure. Keep new services off the critical request path.
Treat new mobile and spatial features as proposals until tested.
Read this tree's CLAUDE.md and each app's AGENTS.md; preserve product voice
and follow [MASTER's editorial rules](../MASTER/AGENTS.md).

## App store discovery

People search for the URL as well as the brand. Run
`ruby RAILS/bin/store-listings` from the repository root to export proposed
Apple and Google listing names, short copy, existing native identities and
domain search acceptance cases. This is a draft, not a submission or a
claim of availability. City aliases derive from owned domains and the
city catalogue; they do not create separate city apps.

Publish only Brgen (brgen.no) and Amber (amber.nu) to both stores.
Brgen's city domains and verticals belong to the Brgen listing, not to
separate apps. BSDPorts and MASTER remain web-only. The store admission
flag in apps.yml governs both native build exports and listing drafts.
Legacy vertical package identities and their association contracts remain
for compatibility; they are not candidates for submission.

Keep all PWAs available. Use Android Trusted Web Activities with verified
Digital Asset Links. The recovered iOS shell supports native sharing,
universal links and APNs. The native host allowlist follows the registered
city catalogue; it excludes MASTER, dormant domains and arbitrary subdomains.
Verify cross-origin journeys and account isolation before submission. Localise
listing copy and prove functionality beyond a web wrapper on devices.

Generate native build inputs off-host:

```zsh
ruby RAILS/bin/store-listings en
ruby RAILS/bin/store-listings nb
ruby RAILS/bin/mobile-project icons /tmp/pub6-mobile
ruby RAILS/bin/mobile-project ios /tmp/pub6-mobile > /tmp/pub6-ios.yml
xcodegen generate --spec /tmp/pub6-ios.yml --project /tmp/pub6-ios
ruby RAILS/bin/mobile-project android
```

The icon exporter needs ruby-vips and libvips with SVG support. It uses the
existing Brgen tenant mark and Amber icon, creates 1024px opaque iOS assets
and 512px Play listing PNGs; inspect them before upload. The generated iOS
spec includes the icon catalogue when present. Configure the team, signing,
capabilities and provisioning in Xcode. The en/nb metadata is draft copy;
map it to the corresponding storefront locales and review before publishing. Its native bridge retains
the existing Brgen web event contract. Test sign-in (including external
identity providers), media upload, sharing, deep links and notification
delivery. Native source recovery is not App Store acceptance.
For Android, run `bubblewrap init --manifest=<manifest URL>` in a separate
off-host build directory for each admitted app, retaining its registry
package ID. Apply the exported additionalTrustedOrigins to its Bubblewrap
manifest and verify each origin independently. The iOS directory argument
writes per-app associated-domain entitlements; APNs stays primary-origin
only until cross-city account ownership is proved. Use the Play app-signing fingerprint for published builds;
verify the exact origin before uploading a signed bundle.

The listing export includes public privacy and account-deletion URLs. The
latter explains the existing authenticated deletion flow and grace period;
verify both URLs on the live domains before entering them in either console.

Before release, verify signing, domain associations, real device journeys,
privacy disclosures, moderation and account deletion where applicable,
billing compliance, screenshots and store review. Test the exported search
queries in both stores after publication; search ranking is not guaranteed.
Only link to a store listing or show an install badge once its public
availability is verified. No build or publishing work belongs on vm23.

## Shared-engine impact review

Treat changes to `__shared` and mountable Brgen engines as cross-product
changes. Identify active consumers in `apps.yml`; trace routes, authorization,
data meaning, locales and presentation through each app and nested engine.
Run shared and affected app/engine tests. For rendered changes, measure
affected browser surfaces, viewports, keyboard interaction and accessibility.
Name untested consumers. Share behavior, not product identity.

Brgen serves the feed on every city apex in `Brgen::DomainRegistry`.
Its subdomain engines share code across cities: `dating.brgen.no` and
`dating.lsangeles.com` use the same engine. Under `brgen/engines/` live
dating, maps, marketplace, messenger and radio (playlist and tv).
Takeaway lives in `brgen/engines/marketplace/engines/takeaway`.
Count recursively, including nested engines. Read `brgen/AGENTS.md` before
editing a vertical and `brgen/README.md` before adding one.

Apps load the `rails-shared` gem from `__shared` by local path.
On the host, `/home/<app>/app` and `/home/<app>/__shared` are siblings.
Syncing to the wrong path makes asset precompilation a silent no-op.
See `__shared/README.md`. Rails owns MASTER's routes; `MASTER/lib` owns
access and inference. The legacy service at `/home/dev/pub5/MASTER/web`
has not migrated; its deployer is not the native migration path.

Historical pub5 commands: `MASTER/bin/operator cities` lists owned apexes
without booting Rails; `triangle` boots declared ports; `premerge` checks
premerge proof; `coverage` runs coverage; `ci` delegates to each app's
`bin/ci` for RuboCop, Brakeman, bundler-audit and tests. The CSS builder
is restored at `MASTER/tools/rails/build_all_css.rb`. Other inherited
operator tools remain incomplete: verify or restore their capabilities
before use.

## Authority and derived copies

RAILS owns application behavior, data and deploy inventory. MASTER owns shared
laws and tools; OPENBSD owns hosts and services; STUDIO owns media production.
Each app or engine owns its implementation contract. Record cross-tree
evidence at the owning boundary.

Primary/secondary applies only to derived copies. Generate
RAILS/__shared/design_tokens.yml from MASTER/data/tokens.yml. Deployed shared
engines are runtime copies, not authoring sites. Repair drift at its source
and verify the projection.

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

Source checks run through MASTER's detectors: `ruby MASTER/bin/master check
RAILS`. The contract suite runs `RAILS/test/*_test.rb`, one process per file,
with `ruby RAILS/test/run_all.rb`; its known-failures ledger registers every
file that may legitimately stay red. Shared JavaScript contracts run with
`node --test RAILS/test/*.test.mjs`. The browser-backed contracts drive Chrome
over the DevTools Protocol and measure what the browser laid out; without
Chrome they skip or degrade to warnings, so a green run is not by itself
evidence that anything was measured.

Media work goes through the restored contract in `MASTER/contracts/studio.rb`.
It delegates to STUDIO's entrypoints using MASTER's bounded process runner.
Rails loads the authenticated legacy MASTER client at startup; the client
retains the separate ingress protocol and does not fall back to the
browser's shared session. The new MASTER web runtime does not yet serve
that ingress; conversation integration remains unavailable until a
session-isolated service is restored and tested. STUDIO owns postpro,
replicate and dilla, and Rails does not load their classes. Provider
tokens belong in the app's env file on the box and never in credentials or
source. All three apps compile the same service worker from the engine's `pwa`
directory, and the styled error pages in the engine's `public` directory are
copied into each app at deploy.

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
same address policy and request path instead of building their own HTTP
exchange. The shared request path applies body caps, explicit open/read/write
timeouts and a hard total deadline including DNS resolution (600 seconds
maximum; the default is the largest socket timeout), so slow DNS and slow-drip
responses cannot hold a request open indefinitely. `Shared::Scrape` applies
equivalent host-resolver pins to Chromium and blocks names it has not approved.
Net::HTTP does not follow redirects automatically. A future redirect flow must
re-enter this policy for each Location before connecting; it must never reuse
the original approval.

Keep outbound HTTP behind this shared boundary. A hostname allowlist or HTTPS
alone is not a substitute for classifying every resolved address and pinning
the actual socket.

## Visual identity

The shared contract is `visual_identity` in `MASTER/data/tokens.yml`, which also
holds its values. Shared hierarchy and the semantic signal may travel across
apps; product dialects do not collapse into one palette. Brgen retains its local
editorial identity, Amber protects garment colour and neutral presentation, and
BSDPorts keeps its ultra-minimal white, classic-Google-style search surface with
Arial and blue result links. MASTER's face uses the signal on ink. MASTER shares
Brgen's brand character by the operator's decision, recorded in `apps.yml`; its
pages still render only the face's own stylesheet. Review generated assets and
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

### Tradedoubler activation

Brgen's marketplace gallery draws on the original [BRGEN_OLD archive](https://github.com/anon987654321/pub/blob/ff73247ac8389c29dd6a9f426d16d39900c17815/__OLD_BACKUPS/BRGEN_OLD.zip)
(blob `4a68ac5d4313fe1de00067b665f13b29b31f5082`). Its
`app/assets/images/banner_slide_1.png`, `banner_slide_2.png`,
`app/views/affiliate_products/_banner.html.erb` and
`app/assets/javascripts/affiliate_products.js` establish the black city-centre
wordmark, outlined selection action, packed product photographs and depth.
The current gallery uses live text, a responsive grid and reduced-motion
support; it does not restore the old hidden overlays, delayed visibility,
jQuery or archived credentials. Amber retains its own quieter catalogue.

Verify each publisher site with Tradedoubler and join advertiser programmes.
Use the actual publisher site ID and exact approved hostnames; never assume
that approval for one site covers another. Include `markedsplass.brgen.no`
only once explicitly approved; its goods landing page and deals gallery read
the same fresh tracked catalogue. Local listings and checkout stay separate.
Set `TRADEDOUBLER_SITE_ID`,
`TRADEDOUBLER_APPROVED_HOSTS` (comma-separated) and `TRADEDOUBLER_MARKET`
in the corresponding app environment. Keep PRODUCTS and VOUCHERS system
tokens off-host. Amber and Brgen may need separate publisher tokens.

In the matching app on a development machine with a migrated, isolated
database and its publisher credentials loaded:

```zsh
AFFILIATE_IMPORT_OFF_HOST=1 AFFILIATE_SNAPSHOT=/tmp/affiliate.json bin/rails affiliate:catalog:export
```

Transfer the snapshot through the existing authenticated operator channel.
Load it in the matching app with the same publisher identity:

```zsh
AFFILIATE_SNAPSHOT=/path/to/affiliate.json bin/rails affiliate:catalog:load
```

The load is bounded and local; the bulk network import never belongs on vm23.
Refresh daily. The new cards expire after two days without fresh inventory.
Do not share snapshots across different publisher sites. To disable catalogue
placements, clear the approved-host list and restart the app. Verify a real
click and the resulting attribution with Tradedoubler before claiming revenue.
For daily delivery from your Mac, create `~/.config/pub6/affiliate/` (mode
700) and one private JSON file (mode 600) per approved app, `brgen.json` or
`amber.json`. Each contains the matching `TRADEDOUBLER_SITE_ID`,
`TRADEDOUBLER_APPROVED_HOSTS`, `TRADEDOUBLER_MARKET` and
`TRADEDOUBLER_PRODUCTS_TOKEN` strings. Optionally include the VOUCHERS token,
feed IDs and language under their environment-variable names. Never commit
these files.

From clean main with the locked gems installed and the snapshot loader already
deployed:

```zsh
ruby MASTER/tools/rails/operator/affiliate_catalogue.rb all
ruby MASTER/tools/rails/operator/affiliate_catalogue.rb all --schedule
```

Use `brgen` or `amber` instead of `all` for a single refresh. The scheduled
run creates temporary, private SQLite test databases and checks isolation before schema load,
then delivers through the existing host identity, apply lock and resource
admission. It does not restart apps, migrate production or import on vm23.
The Mac must be available for delivery; failed refreshes do not extend freshness.
Inspect `~/.config/pub6/affiliate/affiliate.log`. Activation and a verified
first delivery are still required.

Each approved publisher can receive conversion events at `/webhooks/tradedoubler`
on its own app. Configure a distinct `TRADEDOUBLER_WEBHOOK_SECRET` per app,
include `siteId`, `transactionId`, `orderNumber`, `messageTypeId`, `epi`,
`currencyId` and `publisherCommission` in the subscription, and verify a real
conversion before treating the attribution report as revenue evidence.

### Wolt Takeaway

`takeaway.brgen.no` is the compatibility host for Marketplace food.
[Wolt NOR (332863)](https://directory.tradedoubler.com/en/programs/332863-Wolt-NOR)
uses Tradedoubler for qualifying new-customer referrals. Register the exact
Takeaway host and obtain programme approval. Use links generated by
Tradedoubler; disclose paid referrals before the click. Do not presume
approval of other promotional surfaces or recurring-order commissions.

The [Wolt Menu API](https://developer.wolt.com/docs/menuguide) supports
authorized venue integrations, not unrestricted marketplace extraction.
Confirm menu feed availability, image reuse rights, venue coverage and
permitted deep-link destinations with Wolt before publishing its inventory.
The existing Tradedoubler importer can consume an approved product feed if
one is supplied. A separate venue importer is needed for authorized Menu
API snapshots.

Bind source venues to verified restaurants and cities. Retain stable item
identities, NOK prices, availability, modifiers, provenance and freshness.
Unknown allergens remain unknown. Keep referral stock out of native carts
and payments. Wolt Drive is a separate last-mile delivery service for
Brgen's own orders, subject to a separate commercial agreement.

The Takeaway landing page accepts fresh, tracked rows for programme 332863
only, after exact host approval. Product display also requires
`TRADEDOUBLER_WOLT_PRODUCTS_APPROVED=1` in Brgen's runtime environment,
set only after Wolt authorizes the supplied catalogue and image use. Vouchers
use the existing approved-host and publisher checks. Retail and wardrobe
catalogues exclude this programme. No live feed or native ordering integration
is admitted yet.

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
consumers; a rendered change needs browser evidence. The curated screenshots
live in `test/screenshots/`; raw captures stay in temporary storage.
Do not run these commands on vm23.

The detector floor has three accepted gaps: the two JetBrains Mono Nerd Font
`woff2` files under `__shared/public/fonts` and the vendored
`brgen/vendor/javascript/maplibre-gl.js` stay unmeasured because they are
binary or oversized. The fonts are licensed upstream font bytes; maplibre is
vendored upstream library bytes we do not own but do ship. Nothing in the
detectors reads them, and no claim of a clean check extends to their
contents. Accepting this gap explicitly is the recorded decision of the
2026-12-18 openhands critique; replacing maplibre with owned code is the
alternative, not a detector change.

## Public-page metadata contract

The central rendered `surface_schema` check measures the existing Brgen home,
marketplace, cart, dating and messenger surfaces for unique title, description,
absolute canonical URL, and Open Graph title/description/URL. The corresponding
positive fixtures carry complete metadata, and focused MASTER tests prove
missing/duplicate/relative metadata is rejected. These contracts do not yet
replace the outstanding live audit of every owned hostname, alias redirect,
robots.txt, sitemap and JSON-LD document; that audit stays open until its
evidence lands.

## Response security headers

The RAILS contract suite also rejects literal JSON-LD `<script>` elements in
view templates; views must use `SchemaHelper`/`Shared::SeoKit#json_ld_script`,
whose serializer escapes HTML-significant characters before marking the JSON
safe. The existing helper-level test covers a `</script>` payload. The root
check runner's `security_headers_source` contract checks the shared Rails
security-header initializer, relayd's edge headers, and both nonce-CSP
initializers. CSP must remain app-owned: a global relayd CSP can replace the
app's nonce-bearing policy and break the MASTER face. The check does not claim
production enforcement; `PUB5_CSP_ENFORCE=1` remains a live operator change and
must be verified against real vm23 response headers.

## Optional integrations

Each park is RAILS-side. MASTER's plugin loader does not scan this tree, so
nothing here is loaded. Reviving a park takes a git mv back and rewires each
consumer that called it.
