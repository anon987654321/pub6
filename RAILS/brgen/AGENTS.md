# brgen — agent notes

One Rails process, one `rc.d/brgen`, one SQLite. **Not one website.**

A **city** is an apex host. **Every** city in `Brgen::DomainRegistry::ENTRIES`
gets the same shape: main feed at the apex, namespaced subapps on subdomains.
Bergen and Los Angeles below are two worked examples, not the whole network.
`oshlo.no`, `lndon.uk`, `chcago.us`, `kbenhvn.dk` — same process, same engines,
same `<subapp>.<apex>` rule.

Apex names are the city with a vowel dropped (or similar): Bergen → `brgen.no`,
Oslo → `oshlo.no`, Los Angeles → `lsangeles.com`, London → `lndon.uk`. Do not
invent a host; the source records are `config/cities.yml`, projected as the stable
six-field `DomainRegistry::ENTRIES` API. `CitySeed` derives coordinates and time zones
from those same records. `CITY_NETWORK_DOMAINS` is product membership and
`LIVE_DOMAINS` is the operator-verified TLS/deployment set.
The footer, search palette and mobile switcher use
`DomainRegistry.live_network_entries`: only their intersection is linked;
pending members remain quiet until DNS and TLS are verified.

The Host header picks both the city (`acts_as_tenant`) and the vertical. Same
users, same session, same deploy.

```
<substack>.<city-apex>
dating.brgen.no          dating.lsangeles.com          dating.oshlo.no
markedsplass.brgen.no    marketplace.lsangeles.com     markedsplass.oshlo.no
```

## Hosts (two cities as the pattern; every `ENTRIES` row works like this)

| What | Engine / code | Bergen | Los Angeles |
|---|---|---|---|
| Main feed (posts, communities, events, stories, DMs) | host `app/` | `brgen.no` | `lsangeles.com` |
| Marketplace + food | `engines/marketplace` + nested `engines/marketplace/engines/takeaway` | `markedsplass.brgen.no` + `/food` | `marketplace.lsangeles.com` + `/food` |
| Dating | `engines/dating` | `dating.brgen.no` | `dating.lsangeles.com` |
| Legacy Takeaway host | compatibility mount of Marketplace food at `engines/marketplace/engines/takeaway` | `takeaway.brgen.no` | `takeaway.lsangeles.com` |
| TV | `engines/radio/tv` | `tv.brgen.no` | `tv.lsangeles.com` |
| Maps | `engines/maps` | `maps.brgen.no` | `maps.lsangeles.com` |
| Playlist | `engines/radio/playlist` | `radio.brgen.no` | `radio.lsangeles.com` |
| Messenger | host-drawn routes; Stimulus asset engine in `engines/messenger` | `messenger.brgen.no` | `messenger.lsangeles.com` |

Marketplace is the only vertical whose **subdomain word** is localized
(`markedsplass` / `marketplace` / `marktplatz` / …). Food ordering is a Marketplace
surface at `/food`; the old takeaway host remains only for compatibility. Dating,
tv, maps, messenger and playlist are the same English token on every city.

**Not a brgen subapp.** `ai.brgen.no` is MASTER (`RAILS/master`), different rc.d.
`amber.nu` is a separate Rails app. Do not mount either here.

Recipe for engines: `README.md`. Engine paths are under this directory's
`engines/` subtree; their shared test inventory is `RAILS/test/engine_roots.rb`.
Feature inventory: `RAILS/apps.yml`. Local
verticals need `Host: dating.brgen.no` (etc.); `dating.localhost` 404s because
the registry keys off city apexes, not localhost.

## Deploy

Full Rails 8 app in this directory. `brgen.sh` copy-tree deploys to
`/home/brgen/app` on vm23. Port **38182**. Shared engine: `RAILS/__shared`.

- Golden checks (off-host, repository root): `ruby RAILS/test/run_all.rb`;
  `ruby MASTER/bin/master check RAILS/brgen`.
- VPS: `MASTER/bin/operator vps deploy brgen --remote` (serial — never parallel with
  other apps).
- Do not: enable `force_ssl` behind relayd; edit `OPENBSD/deploy_inventory.json`
  without updating `apps.yml`; add a fourth public Brgen city-network app.

## Demo content is two layers

`BergenDemoSeeder` seeds the short curated feed and the verticals. The
long-form posts live in `lib/brgen/bergen_demo_editorial_posts.rb` and are
skipped in test unless `SEED_EDITORIAL=1`, so `bin/ci`'s seeded database keeps
its row counts. A comment row there is a string or `{ body:, reply_to: index }`;
the seeder resolves `reply_to` to `parent_id`, which is how demo threads have
replies.

The verticals carry the same kind of copy. Marketplace rows live in
`lib/brgen/bergen_demo_vertical_listings.rb`: each names a leaf category slug,
a graded condition and the paragraph a seller would write, so a filtered
marketplace page has something true to show. `RAILS/test/seed_data_contract_test.rb`
loads that file, the editorial posts and amber's editorial seed on a bare Ruby
and checks the invariants the seeders assume: every handle exists in `USERS`,
every `reply_to` points at an earlier comment, every look wears an item its own
wardrobe holds, and every named photograph is shipped. A broken row is red
there instead of halfway through `db:seed`.

## BergenDemoSeeder stays one class

`lib/brgen/bergen_demo_seeder.rb` breaches `NO_GOD_CLASS` on length (about 330
code lines against 300) and is left whole. Its literal Bergen data already lives
in `bergen_demo_data.rb`; what remains is sixteen private methods, one per
vertical, driven by one `seed!`, and splitting them makes ten files with one
caller each, which trades a god class for `FILE_SPRAWL`. The finding is accepted
here. Models that hold several subjects split the other way, into concerns in a
directory named after the model, as `Conversation` and `Takeaway::Order` do.

## The storefront nav bars stay two partials

`marketplace/_nav_bar.html.erb` and `takeaway/_nav_bar.html.erb` share their
markup skeleton and every style, from the marketplace nav bar section of
`application.scss`, so their
geometry cannot drift apart. What differs is content: marketplace carries a
cart and six sections, takeaway no cart and four different sections, and each
names its own engine's routes and search keys. One partial would take the
section list, the cart and the labels as locals, which moves two readable
templates into a table of hashes that each engine fills in. It would also have
to live outside both engines. The duplication is the cheaper shape.
