# amber — agent notes

- **Domain:** amber.nu. **Port:** 61352. **Deploy root:** `RAILS/amber`.
- **Shared engine:** `RAILS/__shared`.
- **Inventory:** `apps.yml` (active); wardrobe horizon items in
  `apps.horizon.yml` (ignore).
- **Operations:** `RAILS/amber/README.md` (deployment, queue and backup contract).
- **Golden checks (off-host, repository root):** `ruby RAILS/test/run_all.rb`;
  `ruby MASTER/bin/master check RAILS/amber`.
- **VPS:** `MASTER/bin/operator vps deploy amber --remote`.
- **Honesty:** photo polish ≠ ML segment/matting; fingerprint ≠ embedding; tips
  = rules; live_streams = style sessions (no video).
- **AI:** `OPENROUTER_API_KEY` for LLM; otherwise heuristics. STUDIO photos only
  if `AMBER_ENABLE_STUDIO_PHOTO=1`.
- **Seeds:** `Amber::EditorialSeed` (`lib/amber/editorial_seed.rb`) adds six
  named creators, their wardrobes, looks and comment threads; it runs in
  development (or with `SEED_EDITORIAL=1`) after the Faker flood, never in test.
- **Hygiene:** `DeclutterHygieneJob` daily (challenges + 30d box); see
  `config/recurring.yml`.
