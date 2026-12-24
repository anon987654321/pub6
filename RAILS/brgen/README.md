# Brgen

<!-- about:brgen -->
The world has enough social networks. Your city needs one.

Meet your neighbours. Find something nearby. Sell what you no longer need. Find love. Order dinner. Listen to local playlist.

One city. One network. Everything local.

Make the internet small again.
<!-- /about -->

A digital twin of each city. Bergen is not Los Angeles. Neither should look like the rest of the internet.

The city is the network. Not the algorithm.

## Cities

43 cities. One idea. Eleven registered city domains; 32 dormant. Registration does not prove public availability.

| City | Country | Apex host | Marketplace host |
|---|:---:|---|---|
| Bergen | NO | `brgen.no` | `markedsplass.brgen.no` |
| Longyearbyen | NO | `longyearbyn.no` | `markedsplass.longyearbyn.no` |
| Oslo | NO | `oshlo.no` | `markedsplass.oshlo.no` |
| Stavanger | NO | `stvanger.no` | `markedsplass.stvanger.no` |
| Tromsø | NO | `trmso.no` | `markedsplass.trmso.no` |
| Trondheim | NO | `trndheim.no` | `markedsplass.trndheim.no` |
| Reykjavík | IS | `reykjavk.is` | `markadur.reykjavk.is` |
| København | DK | `kbenhvn.dk` | `markedsplads.kbenhvn.dk` |
| Göteborg | SE | `gtebrg.se` | `marknadsplats.gtebrg.se` |
| Malmö | SE | `mlmoe.se` | `marknadsplats.mlmoe.se` |
| Stockholm | SE | `stholm.se` | `marknadsplats.stholm.se` |
| Helsinki | FI | `hlsinki.fi` | `markkinapaikka.hlsinki.fi` |
| Birmingham | GB | `brmingham.uk` | `marketplace.brmingham.uk` |
| Cardiff | GB | `cardff.uk` | `marketplace.cardff.uk` |
| Edinburgh | GB | `edinbrgh.uk` | `marketplace.edinbrgh.uk` |
| Glasgow | GB | `glasgw.uk` | `marketplace.glasgw.uk` |
| London | GB | `lndon.uk` | `marketplace.lndon.uk` |
| Liverpool | GB | `lverpool.uk` | `marketplace.lverpool.uk` |
| Manchester | GB | `mnchester.uk` | `marketplace.mnchester.uk` |
| Amsterdam | NL | `amstrdam.nl` | `marktplaats.amstrdam.nl` |
| Rotterdam | NL | `rottrdam.nl` | `marktplaats.rottrdam.nl` |
| Utrecht | NL | `utrcht.nl` | `marktplaats.utrcht.nl` |
| Brussels | BE | `brssels.be` | `marche.brssels.be` |
| Zürich | CH | `zrich.ch` | `marktplatz.zrich.ch` |
| Liechtenstein | LI | `lchtenstein.li` | `marktplatz.lchtenstein.li` |
| Frankfurt | DE | `frankfrt.de` | `marktplatz.frankfrt.de` |
| Bordeaux | FR | `brdeaux.fr` | `marche.brdeaux.fr` |
| Marseille | FR | `mrseille.fr` | `marche.mrseille.fr` |
| Milan | IT | `mlan.it` | `mercato.mlan.it` |
| Lisbon | PT | `lisbon.pt` | `mercado.lisbon.pt` |
| Warszawa | PL | `wrsawa.pl` | `marktplatz.wrsawa.pl` |
| Gdańsk | PL | `gdnsk.pl` | `marktplatz.gdnsk.pl` |
| Austin | US | `austn.us` | `marketplace.austn.us` |
| Chicago | US | `chcago.us` | `marketplace.chcago.us` |
| Denver | US | `denvr.us` | `marketplace.denvr.us` |
| Dallas | US | `dllas.us` | `marketplace.dllas.us` |
| Detroit | US | `dtroit.us` | `marketplace.dtroit.us` |
| Houston | US | `houstn.us` | `marketplace.houstn.us` |
| Los Angeles | US | `lsangeles.com` | `marketplace.lsangeles.com` |
| Minneapolis / Minnesota | US | `mnnesota.com` | `marketplace.mnnesota.com` |
| New York | US | `newyrk.us` | `marketplace.newyrk.us` |
| Portland | US | `prtland.com` | `marketplace.prtland.com` |
| Washington DC | US | `wshingtondc.com` | `marketplace.wshingtondc.com` |

[City catalogue](config/cities.yml) · [Ownership and features](../apps.yml). Link only cities in both `CITY_NETWORK_DOMAINS` and `LIVE_DOMAINS`; verify DNS, TLS and ingress separately. Preserve dormant tenant identities and data.

## Hosts

The apex serves the feed. `www` is an alias. Marketplace uses the localized host above; food lives at `/food`, with `takeaway.<apex>` retained for compatibility. Playlist, dating, TV, maps and messenger use their English subdomain names. Only Bergen has the extra `playlist.brgen.no` alias.

`ai.brgen.no` is MASTER; `mail.brgen.no` is mail. Amber (`amber.nu`) and BSDPorts (`bsdports.org`, `bsdports.net`) are separate apps. Lost, dormant and unconfirmed domains stay out of production.

## Verticals

### brgen dating

<!-- about:dating -->
Matchmaking for a city you already live in.

Discover people nearby, share a little about yourself and get to know each other when the interest is mutual.
<!-- /about -->

Profiles, prompts, local discovery, mutual matches, daily picks and conversation. Vipps identity checks fail closed; only explicit demo mode may bypass them. Human-reviewed verification, never automatic face matching or precise public location.

### brgen maps

<!-- about:maps -->
See your city differently.

Find shops, cafés, events and neighbourhood corners on one map. Share where you have been.
<!-- /about -->

MapLibre, OpenFreeMap, search, clusters and check-ins. Preserve the accessible list and Turbo morph guard.

### brgen marketplace

<!-- about:marketplace -->
Good things are closer than you think.

Buy, sell, rent, hire and discover local shops in one place. Give what you no longer need a new home.
<!-- /about -->

Private listings and shops share a catalogue. Search, filters, variants, reviews, checkout and returns. The storefront is shop-first; classifieds remain incomplete. Distinguish private and professional sellers. Stripe, Vipps and gated Dintero settle through verified webhooks; preserve order splits and approved payout destinations. Solidus is staging-only.

### brgen takeaway

<!-- about:takeaway -->
Good food from kitchens in your city.

Discover local restaurants, browse their menus and order without leaving the local network.
<!-- /about -->

Menus, group orders, scheduling, reviews and driver assignment. Calculate totals on the server. Never invent hours, coordinates, couriers or ETAs. Live GPS and external courier delivery remain unfinished.

### brgen messenger

<!-- about:messenger -->
The city's conversations, without losing the thread.

Talk privately or in groups with people you know through Brgen.
<!-- /about -->

Direct and group threads, attachments, voice notes, search, receipts and expiry. Membership and blocks govern access. MASTER may join. Private does not imply end-to-end encryption. Account erasure clears personal content after 30 days while preserving thread structure.

An open conversation suppresses pushes only to that browser endpoint or native
push token. Other devices and conversations still receive their own notifications.
Hiding or leaving releases the device's lease, which also expires without a
leave request. From the Brgen root, run
`bin/rails test engines/messenger/test/controllers/message_push_test.rb`
to check device ownership, isolation and expiry.

### brgen playlist


<!-- about:playlist -->
Music is better when someone is listening with you.

Build playlists together, discover local sounds and share listening moments.
<!-- /about -->

Hosted tracks, imports, collaborations, synchronized listening, timed comments and aggregate analytics. The Playlist Bergen tunnel uses [35 curated tracks](config/playlist_bergen/tracks.yml). Run `playlist_bergen:import_curated` only after tenant tests pass and recording rights are confirmed. Playback starts by gesture. Preserve credits and genuine listening counts. The visualizer combines the original [pub tunnel](https://github.com/anon987654321/pub/blob/HEAD/index.html) with monochrome pointillism inspired by [Joey Reinisch’s Pluribus titles](https://www.rowbyte.com/blog/pluribus-stipple); keep the wireframe selectable. No simulated audio measurements.

Playlist opens with a five-second [animation](https://codepen.io/basicfeatures/pen/WbpvBoV), then plays [the operator's SoundCloud catalogue](https://soundcloud.com/test-account-887027088). For measured audio reactivity, publish original recordings in the operator-owned public playlist `Playlist — Originals`. Reuse `PLAYLIST_BERGEN_OWNER_EMAIL` to identify the account. Only public, playable, attached recordings owned by that account enter the local queue; SoundCloud remains available afterward. Without that configuration, SoundCloud is the entire station.

### brgen tv

<!-- about:tv -->
A screen for the things your city makes.

Discover local videos and channels, publish your own and follow the people whose work you enjoy.
<!-- /about -->

Channels, videos, episodes, subscriptions and timed notes. Rank recorded watch time, not page loads. `tv:starter_pack` and `tv:ingest` support the content pipeline; use explicit test cards without a generation token. Production live-video delivery remains unshipped.

## Architecture

Signed-in readers with no follows get their own timeline plus ranked posts they can see
from their city in Following. The page labels the fallback, and readers with
follows keep their usual timeline. The feed keeps block, removal, city and
private-community restrictions. From the Brgen root, run
`bin/rails test test/lib/home_feed_test.rb test/controllers/home_controller_test.rb`
to verify ranking, visibility and the fallback label.

One Rails process, many websites. Rails 8.2, SQLite, Falcon on port 38182, Hotwire, Solid Queue/Cache and relayd. The Host selects city (`acts_as_tenant`) and vertical. Shared users and sessions; isolated city content. Norwegian and English translations, with complete-language fallback. About pages mirror the marked English copy through Rails I18n.

Engines: Dating, Maps, Marketplace (nested Takeaway), Messenger and Playlist (Playlist and TV). Host owns shared models, migrations and payment entry points; Messenger routes are host-drawn. Include `Shared::VerticalEngine`, require the engine and mount at top level with the `constraints:` keyword. Use unprefixed helpers inside isolated engines, namespaced helpers from the host, `main_app` for shared attachments and `::Playlist::Playlist` within Playlist. Test routes, attachment rendering and broadcasts.

Design: [shared UI](../__shared/README.md) · [tokens](../../MASTER/data/tokens.yml). One-column feed, horizontal vertical navigation, mobile tab bar. No manufactured engagement or global trends.

## Growth

Earn attention locally. Unique local pages, per-host sitemaps, social cards and `/merchant-feed.xml` expose genuine public content. Measure visits, clicks and paid orders. No platform take rate is wired; the NOK 399/month business plan requires Stripe and entitlement. Affiliate income requires approved programmes and storefront-specific credentials. Label placeholders; exclude them from real inventory and affiliate rows from merchant feeds. Send paid-order conversions with hashed identifiers, deduplication and honest consent.

## Demo media

Seed city-specific identities, not a fabricated audience. Bulk vertical fixtures belong to Bergen. Production synthetic content requires `BRGEN_DEMO_MODE=1` and `BRGEN_DEMO_NOTICE=1`. `brgen:synthetic_content` counts seeded accounts and text, and removes them with `APPLY=1`. `brgen:places:import` puts the committed OpenStreetMap places on each live city's map; refresh them off-host with `brgen:places:fetch`. Retain tracked graded media, credits, licences and provenance; never grade twice or bulk-scrape Unsplash. Use deterministic presets. Tests never attach media. See seed code and the STUDIO manifest.

## Operations

Read [AGENTS.md](AGENTS.md), [apps.yml](../apps.yml) and [OPENBSD](../../OPENBSD/README.md). The optional IRC channel bridge binds loopback:6667; no direct messages, SASL or general IRC service. Public exposure requires explicit admission.

```zsh
cd RAILS/brgen
bin/rails test
```

From the clean workstation repository root:

```zsh
ruby MASTER/bin/master redeploy
```

One verified revision, serialized deployment, durable receipts and rollback. Never repair, test, install dependencies or build on vm23.

## Agent surface

Each city host serves `/llms.txt`, naming that city feed and search. See
`RAILS/__shared/README.md`.

The city layout emits `rel="alternate"` hreflang pairs for `nb`, `en` and
`x-default`, and the sitemap root repeats them as `<xhtml:link>`.
