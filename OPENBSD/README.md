# OPENBSD

A production server has one job: serve.

vm23 (`46.23.89.226`) is the production OpenBSD host for Rails and MASTER. Launch acceptance requires measured request latency,
resource headroom and recovery, not just a running process. Apps and deployment
tools live elsewhere. Each `mirror/` path maps to the corresponding host path.

## Architecture

- pf(4) admits public traffic; application ports stay on loopback.
- httpd(8) serves acme-client(1) challenges and redirects HTTP to HTTPS.
- relayd(8) terminates TLS, preserves the client address and forwards requests
  to Falcon, including WebSocket connections. Rails does not terminate TLS.
- NSD serves authoritative signed zones; Domeneshop runs the secondary.
- OpenSMTPD handles mail. rc.d(8) starts applications as separate unprivileged
  users; keep deployed code and runtime dependencies protected from app writes.

## Ownership

Git stores bytes and executable bits, not OpenBSD ownership or full modes.
Verify or establish these before replacing host files.

- `/var/nsd/zones/master`: root:_nsd, mode 0750.
- Admitted public zone sources and signed counterparts: root:_nsd, mode 0640.
- DNSSEC private keys: mode 0600; never copy them from Git or rotate them
  as part of a permissions repair.
- Application environment files: root-owned, readable only by root and the
  corresponding application group.

Manual redeploy recognizes the exact historical _nsd:_nsd ownership of
admitted zone files and their master directory. Under the shared host lock,
it changes only the owner, preserves group, mode and bytes, and rejects
unsafe file types, links and writable paths. The signer inherits ownership
from the unsigned source. Never use recursive chown or chmod over live
DNS state.

Install through verified, serialized release with rollback. Never blind-copy
the mirror or overwrite host-only signed zones, private keys, `/etc/*.env`
or the live root crontab. `redeploy all` updates a cron line only when Git
history holds exactly the line on the host. It reports hand-edited, repeated
and missing jobs as `cron0: HELD` for the operator; `redeploy readiness` shows
the same without writing.

## TradeDoubler ownership

The registered public site IDs live in
[`RAILS/__shared/config/tradedoubler_sites.yml`](../RAILS/__shared/config/tradedoubler_sites.yml).
Ordinary Rails releases ship the catalogue with the shared engine. Each
registered host automatically renders its own verification comment, meta
tag and visible site ID, without an API token or an environment-file edit.

Keep `/etc/brgen.env` (root:brgen, 0640) and `/etc/amber.env`
(root:amber, 0640) host-only. Existing `SITE_VERIFICATION` entries override
the corresponding catalogue entry; remove stale TradeDoubler overrides
during maintenance while preserving unrelated networks. Configure a verified
`SITE_CONTACT_EMAIL` for each app. Publisher API tokens, attribution settings
and approved hosts remain separately configured; registration alone must not
activate tracking or import. Import catalogues off-host.

After a serial release, check each public homepage from the development machine:

```zsh
curl -fsS --max-time 15 https://brgen.no/ | grep -F '<!-- TradeDoubler site verification 3515357 -->'
curl -fsS --max-time 15 https://amber.nu/ | grep -F '<!-- TradeDoubler site verification 3515359 -->'
```

Submit ownership verification in TradeDoubler. A matching comment does not
establish advertiser approval.

## Host files

- `mirror/etc/` — pf, relayd, httpd, acme-client, doas, sshd, login.conf,
  rc.conf.local, rc.d, mail, newsyslog, daily/weekly.local
- `mirror/var/nsd/` — nsd.conf and zone sources (`*.zone`); signed files
  and DNSSEC keys stay on the host
- `mirror/usr/local/` — scripts installed on the box (cron, daily, helpers)
- `data/root.crontab` — source of truth for our root cron jobs; `redeploy all`
  merges changed lines and leaves the system's own jobs alone

The app rc.d scripts (`brgen`, `amber`, `bsdports`) retain identical
`# port holders: begin` … `end` blocks to avoid a new host dependency.
`MASTER/checks/lib/source/rc_block_parity.rb` rejects drift.

## Other owners

- Application code → `RAILS/`, `MASTER/`
- Deploy / release / check machinery → `MASTER/`
- Secrets, signed zones, live crontab state → host only

Prepare and verify releases **off-host**:

```zsh
ruby MASTER/bin/master deploy all --plan
```

The plan is read-only. The operator supports individual and serial fleet
releases, including MASTER. `deploy openbsd --release` admits updates to
existing maintenance scripts, manuals and httpd/relayd configuration when the installed bytes match
known Git history. Staging, checksums, atomic replacement and rollback use the
shared host lock. A detached host worker restores unconfirmed changes and
retains the lock when recovery is ambiguous. Web services require native
configuration admission and external health before acknowledgement. Unknown
drift, missing files, firewall, SSH, privilege and DNS configuration remain
blocked. Native end-to-end acceptance remains outstanding.
See [the operator guide](../MASTER/OPERATOR.md) for admission and rollback.
Never run repairs, repository scans, tests, dependency installation or builds on vm23.

## Redeploy and verify

From the development checkout, run:

```zsh
ruby MASTER/bin/master redeploy
```

The operator establishes DNS ownership, prepares and verifies DNS and TLS,
then admits configuration and application releases. Registrar changes remain
external; rerun the same command after completing them. Do not install
packages or build applications on the production host.

Repeated releases reuse an already healthy application at the pinned revision
and skip unchanged mirror files. Run one release at a time. Optional maintenance
acquires the same host apply lease; emergency resource shedding is not disabled.
Transfers use private per-invocation directories and bounded local transport
processes. A disconnected transport does not prove that the remote operation
stopped. Retained locks and staging files are recovery evidence: never remove
them based on age, a missing local process or an unverified PID. DNS changes
remain one zone per transaction, so rollback cannot couple independent domains.

Read-only DNS diagnostics from the development machine:

```zsh
dig @ns.brgen.no brgen.no SOA +norecurse +tcp
dig @ns.hyp.net brgen.no SOA +norecurse +tcp
dig brgen.no DS +dnssec
dig @ns.brgen.no brgen.no DNSKEY +norecurse +dnssec
dig @ns.hyp.net brgen.no DNSKEY +norecurse +dnssec
```

Use `ruby MASTER/bin/master dnssec` for the strict fleet DNSSEC audit;
matching records alone do not prove a valid chain. For a read-only host
inspection, `rcctl check nsd httpd relayd smtpd` reports service state and
`doas pfctl -s rules` shows the loaded firewall. These are diagnostics, not
substitutes for the release acceptance checks. Inspect local mail through
the mapped user's Maildir and native mail client; never expose mail or keys
in deployment logs.

## TRYM

TRYM is the second view of Brgen Radio, `https://playlist.brgen.no/studio`. The
Brgen release packages the exact pinned STUDIO files off-host; only the page
and its sound catalogue are served, and only Radio may frame them. No new
service or public port. Never copy the STUDIO tree onto vm23.

## DNS admission

Only the fourteen active Slave-DNS domains confirmed on 2026-12-10 are
admitted. The remaining 32 city catalogue entries and 13 former non-city
names are dormant or historical, not evidence of ownership or availability.
Preserve tenant data, existing zone history and private keys. Do not serve,
renew certificates for, or audit dormant names as production dependencies.
Repurchase requires fresh registrar confirmation and ordinary DNS admission.
`RAILS/apps.yml` records active registrations and non-city history; dormant
cities derive from the city catalogue minus active registrations.
The mirror contains native NSD, ACME and relayd configuration, not generators.
Every Brgen city host routes to the same app and resolves its own City tenant.
Amber uses amber.nu. BSDports uses bsdports.org and bsdports.net.
Private keys, signed zones and registrar DS state remain outside Git.

### Secondary DNS

Use Domeneshop's [free Slave-DNS service](https://domene.shop/slavedns) for
every admitted apex: ns.brgen.no (46.23.89.226) first, ns.hyp.net second.
The control panel's nameserver setting establishes delegation, not proof of
a completed transfer. NSD remains the primary and owns the signed zone.
Domeneshop must provision its secondary to pull from this primary.

All fourteen zones inherit the same `domeneshop-secondary` pattern.
The tracked PF admits TCP and UDP port 53 to the primary; NSD restricts
zone transfers to the configured peer addresses. The public secondary's
answering addresses, NOTIFY destinations and transfer-client addresses
need not be identical. Confirm the provider's current transfer sources
before changing `provide-xfr`. DNSSEC signing does not authenticate a
transfer client; do not broaden NOKEY access to arbitrary clients.

A healthy primary plus a failing secondary is a replication failure,
not proof of either a firewall fault or a provider provisioning fault.
A NOTAUTH or REFUSED reply to NOTIFY comes from a responding peer; it
does not prove that the peer attempted or was denied an AXFR. A successful
`nsd-control notify` only acknowledges the local command. Aggregate transfer
counters cannot identify which zone or peer completed a transfer.

For a single affected zone, compare primary and secondary SOA over TCP.
If needed, inspect the installed transfer pattern with the read-only
`nsd-checkconf -o provide-xfr -z DOMAIN /var/nsd/etc/nsd.conf`, and
compare the loaded PF rules with the mirror. Ask Domeneshop to confirm
the provisioned primary address, transfer-source addresses and last
transfer error for each failing apex. Do not reset NSD state, rotate
keys, re-delegate domains or open transfer access to diagnose SERVFAIL.
Rerun the ordinary redeploy after the external dependency is resolved;
already reconciled source bytes are not reinstalled.


First admission: install literal source and native configuration under the
host lock. Run `doas /usr/local/bin/nsd-resign --bootstrap amber.nu` only after
ownership and zone admission. Existing keys are never replaced. Export the
active SHA-256 DS with `--ds amber.nu`; compare DNSKEY and SOA on both
authoritative servers before publishing the DS at Domeneshop. Run
`ruby MASTER/bin/master dnssec` off-host to verify both validating resolvers,
matching authoritative SOA serials and DNSKEY sets, and matching parent DS.
The read-only audit uses the native `dig` client on the development machine.
Norid [Appendix F](https://www.norid.no/en/om-domenenavn/regelverk-for-no/vedlegg-f/)
requires matching, reachable authoritative nameservers and consistent SOA
serials for .no. DNSSEC is voluntary under registry policy. During the
December 2026 recovery, `RAILS/apps.yml` explicitly permits unsigned
public admission for the fourteen confirmed domains, only after two recursive
resolvers and two registry authorities independently show no parent DS.
Existing DS must validate; ambiguity, replication, delegation, address and
TLS failures still block. Signing and keys are retained. Remove the temporary
list to restore mandatory DNSSEC; the strict DNSSEC audit is unchanged. The operator
reports registry delegation, replica agreement, DNSSEC and ingress separately.
Direct registry referrals are checked for all fourteen active domains,
using two IANA-listed parent endpoints per suffix. The registered glue for
ns.brgen.no and both authoritative copies must match 46.23.89.226 without
an unexpected AAAA record. The shared nameserver is a fleet dependency.
These checks are partial verification, not proof of full Norid compliance. Use [Norid DNSCheck](https://dnscheck.norid.no/) for external
validation. All active zone SOA contacts use hostmaster@brgen.no, which
maps to the existing mail account. Null-MX domains must not name an
unreachable local mailbox. Manual redeploy may apply only an exact SOA
contact/serial correction to an admitted source before public admission:
the live primary and local signed DNSKEY set must agree, parent DS must
remain compatible, and rollback retains signing keys. Other zone changes
retain the normal public baseline. The mailbox's live delivery and secondary
replication still require verification. Domeneshop's secondary must pull from ns.brgen.no; missing
transfers remain a provider dependency if verified NSD notifications fail.
Issue the ACME certificate before relayd activation; confirm each city host
and its tenant. `/redeploy` uses the pinned release and rollback path.
`/redeploy acme` stages the literal certificate configuration independently,
without issuing certificates or restarting relayd. Unknown host preimages
remain blocked. `/redeploy dns` applies one changed existing unsigned zone
when NSD and ACME configuration already match. It confirms both authoritative
replicas and parent DS compatibility under the active admission policy;
rollback re-signs the prior source at a newer SOA.
`/redeploy dns-prepare` stages missing literal zone sources and signs first-use
zones under the shared lock, without activating NSD. It refuses existing
parent DS, an already served zone, unknown source bytes and uncertain DNS.
Manual `/redeploy` may review an empty, non-authenticated `.net` DS response
only after both resolvers and two registry authorities agree that DS is absent.
The operator confirms the registrar state. This admits preparation, not
public DNSSEC health; final release requires authenticated DS unless the
explicit temporary unsigned admission policy independently proves its absence.
`/redeploy dns-topology` explicitly activates the tracked NSD configuration,
including retirement of omitted names. Use only after accepting that the
old domain may stop resolving before the new HTTPS service is ready. It
checks the existing signed zones, validates native configuration and uses the
same detached rollback transaction. Primary authority must confirm all zones. For a retained unsigned delegation,
both recursive resolvers and two registry authorities must show no DS, and the
live primary must match the verified signed SOA and DNSKEY set. Secondary
replication and DS publication are separate public admission gates; a broken
secondary must not block primary repair. Existing DS conflicts still block.
`/dnssec --ds` exports public SHA-256 DS records only when both authorities
agree on the SOA and DNSKEY set. Publish those records at Domeneshop, then
run `/dnssec` to validate the complete public chain. Add a domain after
`--ds` to export just its records. `/redeploy certificates` requests only
missing certificates after public DNS admission, correct addresses and a successful
HTTP-01 probe on every requested name. It verifies chains and renewal-safe
links before a separate relayd activation. Existing incompatible material
requires operator review; no forced renewal or service restart.
`/redeploy readiness` checks all admission gates without writing to vm23.
A manual `/redeploy` coordinates first-use signed sources, ACME and NSD
admission, public DNS, certificate material, existing-zone updates and the
app fleet. Retirement requires terminal confirmation; registrar publication
remains external. Repeat the same command after external action. Scheduled
ticks do not perform first-use admission. A new hostname that the installed app cannot yet
serve requires `/redeploy cutover` (optionally `--migrate`). The affected Rails
releases and literal relayd config share a detached transaction and rollback.
Prior app directories and failed releases remain available for inspection.
Database migrations and registrar changes are not automatically rolled back.

[Backlog](../TODO.md)
