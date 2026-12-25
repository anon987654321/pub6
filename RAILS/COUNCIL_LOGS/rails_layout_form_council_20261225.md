# Layout and form council, brgen, sub-apps, amber, bsdports — 2026-12-25

Manual council, one model playing five personas (typographer, grid, form
designer, accessibility, product). Advisory only: no local models, no second
model. Operator request: "manual council critique session for brgen, brgen
subapps, amber, bsdports layout and form fine tuning", then "yes all".

## Method and the first mistake

Round one read the committed screenshots under `*/screenshots/`. They date from
2026-12-04. The pages had since been redesigned, so most of round one was stale:
the amber feed cards, the bsdports port list, the brgen neighbourhood select with
its "Bruk" button, the dating chips and the marketplace hero placeholder no longer
exist on the live pages. That list is withdrawn. Round two captured the live
public pages headless (desktop 1440 and mobile 390, read-only GETs):
brgen.no, markedsplass, dating, maps, messenger, playlist, tv, amber.nu and
bsdports.org. Messenger and playlist were captured and not read.

## Findings that held on the live pages, and what landed

| App | Finding | Disposition |
|---|---|---|
| bsdports | Footer: "Changelog" sat about 9 px above the other links; links were blue, the cookie button dark, the version line grey | Landed: row centred, one grey for links, button and version line |
| bsdports | Mobile: the chat tab covered the "Rules" link | Landed: the footer's last lines end above the chat band (two tap heights) |
| marketplace | Three left edges: Kategorier 112 px, tabs 120 px, hero text 136 px | Landed in CSS: hero copy 24 px inline, Kategorier text at 24 px. Not rendered here: the page needs a host-routed brgen server |
| amber | Home: sparkles floated far from the word, behind the letters | Landed earlier: sparkles gather over the word, above the ink, smaller on phones |
| amber | Welcome popup covered the first screen | Landed earlier: removed from amber, kept on brgen |

## Open, not changed

- bsdports mobile: "Sign in" wraps under the nav row. It reads as intended, right-aligned. Left alone.
- brgen and tv headers: the page title ("Forsiden", "TV") sits 22 px from the top edge. It looks deliberate; no change proposed.
- Cookie banner on every brgen surface: three equal buttons, no emphasis. A consent norm; no change proposed.

## Coverage limits

Single model, single viewport pair, logged-out pages only. No signed-in screens, no
forms past the first screen (listing, dating profile, post composer), no keyboard
or screen-reader pass. The form-fine-tuning half of the request is therefore only
touched: a signed-in capture round is the next step.
