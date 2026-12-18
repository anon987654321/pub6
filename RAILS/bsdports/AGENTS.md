# bsdports — agent notes

- **Domain:** bsdports.org. **Port:** 47312. **Deploy root:** `RAILS/bsdports`.
- **Jobs:** `PortsImportJob` in `config/recurring.yml`; requires
  `db/queue_schema.rb` + Solid Queue on VPS.
- **Golden checks (off-host, repository root):** `ruby RAILS/test/run_all.rb`;
  `ruby MASTER/bin/master check RAILS/bsdports`.
- **VPS:** `MASTER/bin/operator vps deploy bsdports --remote`.
- **Explore:** `Ports::ExploreAssistant` at `/ports/:id/explore`.
