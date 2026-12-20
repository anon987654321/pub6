# Playlist layer consistency — 2026-12-20

Follow-up to `playlist_subdomain_reconciliation_20261220.md` and the
relayd / SOA investigation.

## Cross-layer matrix (mirror only)

For every live city apex, all three layers carry both `playlist` and `radio`:

| apex | SOA serial | zone playlist | zone radio | relayd playlist | relayd radio | ACME playlist | ACME radio |
|------|------------|---------------|------------|-----------------|--------------|---------------|------------|
| brgen.no | 2026120901 | yes | yes | yes | yes | yes | yes |
| oshlo.no | 2026122001 | yes | yes | yes | yes | yes | yes |
| stvanger.no | 2026122001 | yes | yes | yes | yes | yes | yes |
| trndheim.no | 2026122001 | yes | yes | yes | yes | yes | yes |
| cardff.uk | 2026122001 | yes | yes | yes | yes | yes | yes |
| edinbrgh.uk | 2026122001 | yes | yes | yes | yes | yes | yes |
| frankfrt.de | 2026122001 | yes | yes | yes | yes | yes | yes |
| denvr.us | 2026122001 | yes | yes | yes | yes | yes | yes |
| lndon.uk | 2026122001 | yes | yes | yes | yes | yes | yes |
| lsangeles.com | 2026122001 | yes | yes | yes | yes | yes | yes |
| wshingtondc.com | 2026122001 | yes | yes | yes | yes | yes | yes |

**Gaps in the mirror: none.**

## Relayd routing (summary)

- Default `block request`; only explicit `Host` values pass.
- `playlist.<apex>` and `radio.<apex>` (and `:443` forms) forward to `<brgen>`.
- App selects vertical from Host; relayd does not distinguish playlist vs radio
  beyond allowing both names.
- TLS keypair is per apex cert; SNI must match ACME alt names.

## SOA serial notes

- Serial form is `YYYYMMDDNN`. Comment in each zone requires a bump on RRset change.
- Ten city zones sit at `2026122001` after the playlist A add (from `2026121002`).
- `brgen.no` remains at `2026120901`. That zone already contained both
  `playlist` and `radio` A records under that serial generation. A later git
  commit that re-touched the file without changing RRsets does not require a
  serial bump. Bumping without an RRset change would only force unnecessary
  secondary transfers.
- `amber.nu` `2026121702`, `bsdports.*` `2026121002` — unrelated to playlist.

## Still not claimed

Live NSD reload, secondary transfer of the new serials, ACME issuance for new
alt names, or production resolution of `playlist.<apex>` on the ten cities.
