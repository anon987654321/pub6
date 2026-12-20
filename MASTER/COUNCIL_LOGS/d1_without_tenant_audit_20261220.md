# D1 — ActsAsTenant.without_tenant audit

2026-12-20. Evidence production for use-case campaign row **D1** (tenant
isolation under concurrent use), from
`use_case_critique_D_20261220.md`.

## Rule under review

Tenant context is set from Host in `ApplicationController` via
`ActsAsTenant.current_tenant = result.city_record` and cleared on refuse.
Every `ActsAsTenant.without_tenant` block is an intentional hole in that
default scope. It must be justified, narrow, and safe under concurrency.

## Inventory (14 non-test call sites)

| # | Location | Kind | Justification in code | Isolation risk | Disposition |
|---|----------|------|----------------------|----------------|-------------|
| 1 | `channels_controller.rb:40` | Request path | Preload channel messages for thread render; comments note same partial as DM view | **Medium** — request-scoped read of messages while tenant is cleared. Channel is already loaded under tenant; messages may cross city if association is not constrained | **Review** — confirm `messages.for_thread_render` cannot return another city’s rows when `city_id` is set on the conversation |
| 2 | `nearby_controller.rb:72` | Request path | Same pattern: preload messages for nearby widget | **Medium** — same as #1 | **Review** — same check as #1 |
| 3 | `user.rb:222` | Model | Load `blocks_as_blocker` ordered list without tenant (blocks are user-global) | **Low** — blocks are intentionally cross-city; result is scoped to the user as blocker | **Accept** — document as intentional user-global read |
| 4 | `channel_bot.rb:65` (`bot_for`) | Service | Bot users are city-less (`bot: true`); find/create without tenant | **Low** — bots are global by design; create path sets bot attributes only | **Accept** — bots must not be city-scoped |
| 5 | `channel_bot.rb:119` (`reply_to`) | Service | Load bot participants and post reply without tenant | **Medium** — write path under cleared tenant. Message is created on `channel` already in hand; risk is if participant query or create picks up ambient tenant incorrectly when nested | **Review** — ensure `channel.messages.create!` does not attach a city from a residual outer tenant, and that participant query is limited to this channel |
| 6 | `conversation/geo_rooms.rb:24` | Model | Geo rooms are cross-city (`city_id: nil`); find/create without tenant so a city tenant cannot hide an existing cell room | **Low–Medium** — intentional cross-city room; create sets `city_id: nil` | **Accept** with note — concurrent create races handled by `RecordNotUnique` rescue |
| 7 | `conversation/geo_rooms.rb:34` | Model | `find_by!(slug:, city_id: nil)` without tenant | **Low** — same cross-city invariant | **Accept** |
| 8 | `tv/channel.rb:68` | Model | Slug uniqueness across all cities when assigning channel slug | **Low** — read-only uniqueness check; slug is global to avoid collisions | **Accept** — prefer unique index at DB if not already present |
| 9 | `seeds.rb:583` | Seed only | Count all users after seed; bulk users may lack `city_id` | **None in prod request path** | **Accept** — seed/dev only |
| 10 | `bergen_demo_seeder.rb:62` | Seed only | Find/create admin that may pre-exist outside tenant | **None in prod request path** | **Accept** — seed/dev only |
| 11 | `per_city_seeder.rb:44` | Seed only | Find existing user by email across tenants before adopting into city | **None in prod request path** | **Accept** — seed/dev only; adopts only if `city_id` nil |
| 12 | `community_twin_merge.rb:33` | Maintenance | Merge twin communities grouped by `city_id` without outer tenant narrowing the set | **Low** if offline/maintenance only; **Medium** if invokable under a web tenant | **Review** — confirm call path is maintenance/seed only, not a request |
| 13 | `playlist_whyp_seeder.rb:102` | Seed only | Find/create playlist owner user for a city by email | **None in prod request path** | **Accept** — seed; sets `user.city = city` |
| 14 | (channel_bot seating / related) | Service | Covered under #4–#5 | — | — |

Exact line numbers may drift; search `without_tenant` in `RAILS/**/*.rb` excluding `test/`.

## Findings

### Accepted (intentional, low risk)

- User-global blocks (#3)
- City-less bots (#4)
- Cross-city geo rooms with `city_id: nil` (#6, #7)
- TV slug uniqueness scan (#8)
- All seed/demo paths (#9–#11, #13)

### Needs follow-up (not closed)

1. **Request-path message preloads (#1, #2)**  
   Clearing tenant while loading `@conversation.messages` is only safe if the
   association is constrained by the conversation’s own `city_id` (or the
   conversation is city-less by design).  
   **Evidence required:** test that a message belonging to another city’s
   conversation cannot appear when the current request tenant is city A and
   the loaded conversation is for city A. Prefer scoping the relation
   explicitly over relying on default tenant alone.

2. **Bot reply write path (#5)**  
   `reply_to` clears tenant then creates a message.  
   **Evidence required:** unit/integration test that the created message’s
   city/conversation cannot attach to the wrong tenant under concurrent
   requests for two cities.

3. **community_twin_merge (#12)**  
   **Evidence required:** call-graph check — maintenance/seed only. If any
   HTTP or job path can invoke it with a request tenant set, either keep
   `without_tenant` and assert city_id grouping is the only partition, or
   refuse to run under a request tenant.

### Concurrent isolation (still open)

This audit does **not** replace concurrent multi-tenant load tests. It only
classifies every `without_tenant` site. D1 remains open until:

- concurrent requests for two cities cannot read or write each other’s
  tenant-scoped rows, and
- the three review items above have tests or an explicit “seed-only” guard.

## Next actions

1. Add/confirm association constraints + tests for channel/nearby message
   preloads (#1, #2).
2. Add bot `reply_to` cross-tenant create test (#5).
3. Guard or document `community_twin_merge` call path (#12).
4. Optional: DB unique index on `tv_channels.slug` if missing (#8).
5. Do not remove accepted `without_tenant` sites without replacing the
   cross-city invariant they encode.

## Status

Audit complete for source inventory. **D1 not closed.** Three review items
and concurrent tests remain. Mechanical form was not in scope.
