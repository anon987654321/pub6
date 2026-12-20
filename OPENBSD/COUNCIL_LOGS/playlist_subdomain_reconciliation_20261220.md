# Playlist subdomain reconciliation — 2026-12-20

Evidence production for use-case campaign row **D3** (OpenBSD / deploy failure
domains), raised in `MASTER/COUNCIL_LOGS/use_case_critique_D_20261220.md`.

## Defect

`RAILS/brgen/lib/brgen/domain_registry.rb` makes `playlist` the canonical
public name (`PLAYLIST_SUBDOMAINS = %w[playlist radio]`, `.first` used by
`city_subdomain_for`). Generated city-network links therefore target
`playlist.<city-apex>`.

Only `brgen.no` carried matching DNS, relayd, and ACME facts:

| Surface | brgen.no | Other ten city apexes |
|---------|----------|------------------------|
| NSD zone A record | `playlist` + `radio` | `radio` only |
| relayd Host rules | both | `radio` only |
| acme-client alt names | both | `radio` only |

Visitors following a playlist vertical link on any of the other ten apexes
hit a host that did not resolve. `radio` remains the intentional legacy
accept-alias.

Affected apexes: `cardff.uk`, `denvr.us`, `edinbrgh.uk`, `frankfrt.de`,
`lndon.uk`, `lsangeles.com`, `oshlo.no`, `stvanger.no`, `trndheim.no`,
`wshingtondc.com`.

## Source change (this commit)

For each of the ten apexes, in the OpenBSD mirror only:

1. **Zone** — add `playlist IN A 46.23.89.226` beside the existing `radio` A.
2. **relayd.conf** — add Host pass rules for `playlist.<apex>` and
   `playlist.<apex>:443` immediately after the corresponding `radio` rules,
   forwarding to `<brgen>`.
3. **acme-client.conf** — add `"playlist.<apex>"` to the domain's alternative
   names list next to `"radio.<apex>"`.

`radio` records and rules are preserved. SOA serials on the ten zones bumped
from `2026121002` to `2026122001`. No live deploy, registrar mutation,
or key rotation was performed.

## What this does *not* claim

- Live resolution on the installed host (still requires authorized deploy and
  NSD reload).
- Certificate issuance for the new names (still requires authorized ACME run).
- DNSSEC or registrar state changes.
- Closure of other D3 items (failure rollback, serial locks, interrupted-
  release recovery, vm23 acceptance).

## Acceptance remaining

1. Deploy mirror → installed host under existing serial / exact-revision
   discipline.
2. Confirm `playlist.<apex>` resolves and serves the playlist vertical for
   each apex.
3. Confirm legacy `radio.<apex>` still resolves.
4. ACME issuance for the new alternative names.
5. Receipt of the above on the operator path.

Until those land, the user-facing 404 path is fixed in source and remains
unproven in production.
