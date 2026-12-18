# Amber persona council — layout, logo, front page (three seats)

Date: 2026-12-18 · Scope: `amber/app/views/layouts/application.html.erb`,
`amber/app/views/home/index.html.erb` + `_mannequin.html.erb`,
`amber/app/views/shared/_logo.html.erb` and `_footer.html.erb`,
`amber/__logo/plates/` and `app/helpers/amber_logo_helper.rb`. Source review
only; the browser lane is not in this sandbox, so every finding below carries
the file and line it rests on, and nothing here is verified against rendered
pixels.

The operator asked for critique "especially logo and front page" from three
seats. Each seat speaks in its own register; every finding is load-bearing and
cited, because a council log that is only voice is not a council log.

---

## Seat 1 — Doja Cat (artist, very online, lives on her phone)

Verdict: **PASS WITH NOTES.** The page has exactly one moment of real
temperature and the rest of the guest path is protocol.

- **The mannequin is the moment. Keep it first.** A canvas doll wearing the
  wardrobe, captions read from the top down, arrows that talk only to screen
  readers, a pause button that admits motion is a choice
  (`_mannequin.html.erb:37-50`). That is attitude. Everything else on the
  guest page is furniture.
- **The page names four looks three times before showing a new one.** The h1
  is `visually_hidden` "Four looks from the wardrobe"
  (`home/index.html.erb:20`), the details summary repeats the same key
  verbatim (`:23`), and the carousel's group label says it again
  (`_mannequin.html.erb:13`). Say it once, then show the fits.
- **The hairlines die at the size you actually use.** The mark rides nine
  white strokes from 0.5 to 4 viewBox units (`_logo.html.erb:56-64`), but the
  layout renders the word's ink box — `view_box: "60 104 410 115"`
  (`layouts/application.html.erb:100`) — at bar size on every non-home page.
  A 0.5-unit stroke in a 410-unit box displayed ~200px wide is a quarter
  pixel: on a 1x phone screen the two finest hairlines are simply gone, and
  the "retro lines" the aria label promises
  (`en.yml:44`, "Amber logo with retro lines") silently become "Amber logo
  with one thick line". Either floor the stroke widths at what survives the
  sanctioned sizes or retire the thinnest ones.
- **Give the sparkles a trigger.** Twelve sparkles and a shooting star fire
  unconditionally on home (`layouts/application.html.erb:88-91`). Ambient
  motion that answers something — the stylist answer arriving, a look change
  — would be a signature; ambient motion that answers nothing is wallpaper.
  The reduced-motion handling for the mannequin exists (`_mannequin` pause);
  the sparkle layer has none of its own beyond the global sheet.

## Seat 2 — Random employee at My Little Pony (brand governance, Hasbro)

Verdict: **PASS WITH REQUIRED ACTIONS.** This is the most governable logo
system I have audited — and its canonical asset has one structural flaw.

- **Approved:** the variant system. `AMBER_LOGO_VARIANT` selects from a frozen
  allow-list of twelve plates with documented concepts
  (`amber_logo_helper.rb:15-22`, e.g. "many perforated carriers resolve into
  one readable form"), anything unknown falls back to the canonical mark, and
  the canonical's provenance is written down where the designer needs it:
  HarfBuzz-shaped Caprasimo outlines, pixel-equivalent verification dated
  2026-11-07, licensing note that a brand mark paints its own fixed colours
  (`_logo.html.erb:1-17`). That is a brand book inside a comment. The
  registered mark is baked into the geometry with its own offset
  (`:6`, `dx=10 dy=-40`, path at `:41`).
- **Required: the canonical mark's ink is not geometry.** The word reads
  through a `clipPath` of real glyph outlines — but the paint is an HTML
  `<div class="animated_gradient">` inside a `foreignObject`
  (`_logo.html.erb:51-56`), styled by the page stylesheet
  (`application.scss:303-314`, registered custom properties at `:174-180`).
  An SVG consumed as an image — `<img>`, background, og-image rasterizer,
  print pipeline, sanitizer — renders in secure static mode and drops
  `foreignObject` content entirely: the mark produces a **blank box**. The
  variant plates are pure paths and survive everywhere; the canonical one is
  the only amber asset that cannot leave the page it lives in. The invariant
  the file's own header claims ("the word renders identically with scripts,
  fonts and network off") holds for the offline PWA because the stylesheet
  is cached — it does not hold for SVG-as-image reproduction. Required: a
  solid-ink or pure-geometry fallback layer inside the canonical SVG so the
  mark degrades to the plates' construction outside the browser.
- **Required: production markup is carrying test scaffolding.**
  `data-visitor-orientation` sits on the landing h1 and the file admits it
  "has no CSS or controller behind it" (`home/index.html.erb:18-20`) — it
  exists for a walkthrough check. A brand surface should not ship an
  undocumented marker attribute; gate it to the walkthrough environment or
  write it into the layout contract the file header already maintains.
- **Nits, would block nothing:** `<nav role="navigation">` is redundant role
  noise twice (`layouts/application.html.erb:129,184`); the stylesheet
  duplicates the `// chrome: mark, hero, footer` banner
  (`application.scss:291-293`) — copy-paste drift in the governance sheet
  itself.

## Seat 3 — The Eric Andre Show (chaos as method)

Verdict: **APPROVED, NO CHANGES** — with two stress notes, because a set that
cannot survive chaos is a set that cannot survive Tuesday.

- **The mannequin is the show.** A headless doll wearing the viewer's own
  clothes, run by a canvas, captions printed for every look with only the
  worn one revealed (`_mannequin.html.erb:34-47`). The guest variant hands
  the stranger a door into the MASTER face behind `?master=1`
  (`:67`) and admits what they are looking at
  (`:68`, the "generated" note). A secret door behind a query parameter, on
  the landing page, with the honest label attached. New falling mannequin.
- **The layout documents where chaos is allowed and where it is forbidden** —
  and that is rare and good. The magic layer "is a sibling of the canonical
  logo link. It cannot mask, filter, transform or otherwise touch the SVG"
  (`layouts/application.html.erb:86-87`). The sparkle chaos has a hard
  boundary. Most codebases let the bit eat the mark. This one wrote the rule
  down.
- **Stress note one: the empty wardrobe.** A look whose garments are all
  unphotographed renders a slide with nothing but `visually_hidden` text
  (`:17-26` — every garment is `next unless photo.present?`), and the arrows
  happily cycle a stranger through invisible outfits. The landing page's
  hero component has no empty-state guarantee. Chaos-proofing is not
  decoration: `HomeLooks` filters to viewer-owned or public demo, but nothing
  here refuses a look with zero renderable garments.
- **Stress note two: "Guests play; the ask is the consent."** The encounter
  CTA pairs a stranger with a visitor, no account required, one
  `button_to ... method: :post` (`home/index.html.erb:30-36`). The copy is
  honest and the consent ask is on the surface. The question a chaos seat
  asks: what does the pair surface look like when the stranger is a bot? The
  council logs already carry rate-limit and consent findings for encounters;
  this seat simply refuses to let the landing page's loudest button be the
  least-fortified endpoint without that being stated in the log. It now is.

---

## Cross-seat convergences

1. **The looks title repeats three times in one viewport** (Doja + Pony, and
   the pony frames it as brand-voice hygiene): one `t("home.looks.title")`
   serving h1, summary and carousel label.
2. **Hairlines vs. sanctioned sizes** (Doja + Pony): the finest strokes do
   not survive the bar-size render the layout itself chose. Needs a measured
   floor, not taste.
3. **Ink portability** (Pony + Doja): the canonical mark is page CSS +
   `foreignObject`; every non-inline context gets a blank. The plates prove
   the geometry fallback is already feasible.
4. **The chrome needs chrome** (Eric): tab bar + coach + peel
   (`layouts/application.html.erb:164-215`) is three components whose job is
   finding the first component. It is honest mobile chrome — the coach
   dismisses, `kept_between_visits` stops re-nagging — but it is also the
   cost of the scroll-chrome decision, and the landing page is right to
   exempt itself (`unless home`).

## Required actions

1. **Geometry fallback for the canonical mark** (Pony, structural): add an
   SVG-internal solid-ink paint layer under the `foreignObject`, so every
   non-browser reproduction context renders the wordmark instead of a blank
   box. The plate construction is the reference.
2. **Hairline floor at sanctioned sizes** (Doja, needs the capture lane):
   measure the 0.5/1/1.5-unit strokes at the ink-box bar render on 1x and 3x
   screens; keep what survives, drop the rest, and update the aria label if
   "retro lines" stops being true.
3. **De-duplicate the looks title** (all seats, mechanical): distinct copy or
   distinct keys for h1, summary and carousel label.
4. **Retire or gate `data-visitor-orientation`** (Pony): walkthrough markers
   do not ship in the brand surface's markup.
5. **State the guest-encounter threat model** (Eric, log-only): the landing
   page's loudest button points at an unauthenticated POST; the rate-limit
   and consent contract for it gets a row in the next council pass.

## Optional follow-ups (operator discretion)

- Sparkle layer answering a real event instead of looping.
- Dark-mode-first art direction pass: the mark's peach/lilac/mint/sky grade
  is tuned against the light sheet the operator froze in 2026-08-29; check
  the grade against the dark root before declaring it the brand.
- The `?master=1` door deserves a mention in the guest walkthrough copy —
  secrets that are documented stop being accidents.

## Verdict

All three seats pass the layout: the header's two-icon corner, the exempt
home page, the honest guest doors, the consent-carrying stylist form and the
mannequin are a coherent, governed surface. The logo system is genuinely
above fleet standard — provenance, variants, accessibility — with one
structural exception: the canonical mark's ink does not survive leaving the
page. Required actions 1-4 are lane-verifiable and small; action 5 is a log
row. No source changes were made in this session; the log is the deliverable.
