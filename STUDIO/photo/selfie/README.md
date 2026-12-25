# Selfie and subject photography

A portrait should feel like a person, not a demonstration of a model.

Begin with camera distance, light and expression. Use a model trained on
authorized references, then develop the final grade. Consent, likeness
and source rights come before rendering or uploading.

Selfie owns subject-aware training, inference, evaluation and photography.
Keep each subject's datasets, consent evidence, model versions and likeness
reviews separate. Keep private media and credentials out of the public repository unless
explicit operator publication approval is recorded. The 2026-11-24 approval in Privacy covers
only the named files.

## Which command do I run

One door: `ruby STUDIO/photo/selfie/lora.rb VERB`. With no verb it asks. The scripts
beside it are the engines behind the verbs; run a verb, not a script.

| I want to | Verb |
| --- | --- |
| render a selfie series for a subject | `selfie --subject NAME` |
| make stills, clips and frames the way Ragnhild's accepted set was made | `series stills\|clips\|frames NAME` |
| make or animate one photograph | `photograph` |
| cut a finished selfie film or a promo | `film`, `promo SUBJECT` |
| pull candidate frames out of a video | `frames VIDEO NEW_DIR` |
| check that a subject may be trained or rendered | `validate`, `readiness` |
| audit a dataset (duplicates, sharpness, captions) | `audit --subject NAME` |
| train a likeness model | `train --all --approve-spend-usd USD` |
| measure a trained model against its dataset | `evaluate --subject NAME --generated DIR` |
| review a finished series against holdouts | `review --subject NAME` |
| put delivered finals before the council | `gate [PATHS]` |
| recover private source material | `recover` |

## Editorial review gate

`selfie.rb` runs the configured editorial council after rendering and writes a
receipt under `selfie/receipts/`. Final `SELFIE_*` stills are converted to PNG;
`PROMO_*` cuts contribute three sampled frames. Raw sources, reference photos,
datasets, consent records and working renders are never uploaded.

The gate is fail-closed. Without a configured provider it records
`REVIEW_BLOCKED` and exits non-zero. Local Ollama remains the default. External
vision requires an explicit flag and a fresh provider key in the environment,
never in this repository:

```sh
MASTER_ALLOW_EXTERNAL_REVIEW=1 \
MASTER_VISION_MODEL=gemini:<editor-model> \
MASTER_COUNCIL_MODELS=gemini:<critic-1>,gemini:<critic-2>,gemini:<critic-3> \
ruby STUDIO/photo/selfie/selfie.rb --all-subjects --count 4
```

Review delivered finals directly, or rerun council over existing assets:

```sh
ruby STUDIO/photo/selfie/lora.rb gate
ruby STUDIO/repligen/bin/studio review
rake -f STUDIO/repligen/Rakefile review
```

`STUDIO_SKIP_REVIEW=1` skips the gate for a local render that is not being
delivered. Audio review is separate; the visual council does not judge WAVs.

## Editorial portrait directions

`--direction underground` compiles eight independent electronic-music editorial
sittings (concrete, flash, carbon, transit, Nordic, industrial, afterhours,
anti-fashion), each at three framings. Use a native capture and one existing
laboratory grade. Keep clothing and setting out of the subject descriptor and
training captions. Preserve actual likeness, age and skin texture.

```sh
ruby STUDIO/photo/selfie/photograph.rb --selfie-series --subject johann --direction underground --count 4 --chain native
```

This command makes paid predictions only after the existing consent and model
preflight; it is not a readiness check.

Choose `--direction presence`, `gesture`, `intimacy` or `counterpoint`
with `photograph.rb --selfie-series`. These explore subject presence,
transitional gestures, quiet expression and material contrast.
A clean portrait needs no invented optical defect. Compare the original
and developed images; inspect finalists at full size. See
[MASTER's constitutional craft sources](../../MASTER/constitution.yml).

## What makes a photograph good

> Recovered provenance: this document was written against pub4 (2026-08-25,
> preserved at pub4@5c1529710, read-only) and restored into pub5 because
> `STUDIO/photo/constitution.yml` cites it as its source. The body below is verbatim
> as recovered. Where the body names pub4-era state, the pub5 mapping is:
> the four layers are runtime data in `STUDIO/photo/constitution.yml` (`layers:`),
> the house grade default lives in `../photo/postpro/postpro.rb` and
> `../photo/postpro/lib/presets.rb`, and §4's uncanny metrics are measured by
> `../photo/postpro/uncanny.rb` with its ratchet. MASTER's rules in this
> repository now live in `MASTER/constitution.yml`; the refit
> section below keeps pub5's wording. The repligen chain engine did not migrate; the
> generation lane is `./` with `../repligen/client.rb`.

Research note, 2026-08-25. Written because three STUDIO tools now depend on the
answer and none of them had it written down: **lora** decides what a dataset
should contain, **repligen** decides what to ask a model for, and **postpro**
decides what to do to the result.

The useful finding is that these four layers fail independently, and only one of
them is postpro's to fix. Knowing which is which is the difference between
grading a photograph and trying to grade a mistake.

## 1. Geometry — decided before anything else, and postpro cannot touch it

**Focal length does not distort a face. Distance does.** An 85mm lens is not
flattering because of the glass; it is flattering because you have to stand
2–3 m away to fill the frame with a head, and at that distance the nose is not
meaningfully closer to the sensor than the ears. At 40 cm it is, by a large
proportion, and the nose enlarges while the ears recede.

This is why portrait photographers work at 85–135mm, and why 135mm reads as
flatter still: the working distance grows to 3–5 m.

**And it is exactly why selfies look like selfies.** A selfie is an arm's
length. The geometry is fixed by anatomy at roughly 40–70 cm, which is the
distortion range. No lighting, no grade and no retouch removes it, because it
is a projection, not a rendering.

**The opportunity that only exists in generation.** A generated image has no
real camera in it. It can be asked for the *geometry* of a 3 m portrait while
keeping the *framing and gaze* of a selfie — held eye contact, intimate crop,
casual setting. Those two have never been available at once, because in the
physical world the framing implies the distance. This is the single most
specific thing to ask a model for, and it is invisible if you prompt for
"selfie" and let the model reproduce the distortion it learned from millions of
real ones.

Ask for the distance, not the lens.

## 2. Light — shape it at capture; postpro can grade it, not move it

The classical patterns, and what each does to a face:

| pattern | key light | effect |
|---|---|---|
| **butterfly** (Paramount) | above, on-axis | small shadow under the nose that must not reach the lip; the beauty/fashion default; smooths |
| **loop** | ~45° off-axis | small shadow looping beside the nose; the most universally flattering |
| **Rembrandt** | past 45° | nose and cheek shadows meet, leaving a lit triangle on the far cheekbone; moody |
| **split** | 90° | face divided exactly in half; dramatic, cinematic |

Two modifiers that matter more than the pattern:

- **Short lighting** puts the key on the side of the face *away* from camera. It
  slims. **Broad lighting** lights the near side, and widens. Most people want
  short.
- **Catchlights** — the light source reflected in the eye — are what make eyes
  read as alive. Around 10 or 2 o'clock. Their *shape* also tells you the light:
  a round catchlight is a beauty dish or brolly, a rectangle is a softbox, a
  small hard dot is bare flash or sun.

A grade can deepen or lift what the light did. It cannot put a shadow on the
other side of a nose.

## 3. Expression — the layer that decides whether anyone cares

Technique is a floor, not a ceiling. An off expression sinks a technically
perfect frame, and no other layer compensates.

- **The eyes carry it.** They are the connection between subject and viewer, and
  the thing the eye goes to first.
- **People detect a manufactured expression reliably.** A held smile reads as
  held. The recommendation from portrait practice is to shoot *just after* a
  laugh, as the face settles — genuine contentment rather than a performed
  smile.
- **Imperfection reads as truth.** Lines, asymmetry, a scar. The most
  compelling portraits are frequently the least corrected ones.

For a dataset this is a selection criterion, not a technique: choose sources
where the expression is real, because a LoRA trained on held smiles will
generate held smiles.

## 4. The optical signature — this one **is** postpro's, and it is the AI tell

This is why generated portraits look wrong, and it is well-characterised:

- **Skin is too clean.** Models are trained on retouched photography, so they
  reproduce the retouching: no pores, no micro-texture, no blemishes. The result
  reads as wax.
- **Specular highlights are uniform.** A model infers light from caption words
  without any model of how light enters skin. Real skin is translucent — light
  scatters below the surface (subsurface scattering) and comes back warm and
  soft. Rendered skin is opaque, and the highlights sit *on* it identically
  across forehead and cheek.
- **Eye reflections are too perfect**, in the same way and for the same reason.

The result sits in the uncanny valley: not stylised enough to be read as an
image, not correct enough to be read as a photograph.

**postpro is the right tool for precisely this failure**, and it is not a
coincidence — grain, halation, H&D curves and reciprocity are a model of what
film did to light, and what film did to light is the opposite of what a
diffusion model omits. Grain restores micro-texture. Halation restores the
bleed around a specular highlight that a rendered image lacks. An H&D curve
restores the shoulder that makes highlights roll rather than clip.

## So: can postpro make a bad photo good?

Honestly, by layer:

| layer | can a grade fix it? |
|---|---|
| 4. optical signature, plastic skin, digital cleanliness | **Yes** — this is what it is for |
| 2. light, as tonality and contrast | **Partly** — it can shape what the light did |
| 1. geometry, perspective distortion | **No** — a projection, not a rendering |
| 3. expression, gesture, moment | **No** |

Plus the ordinary unrecoverables: focus, motion blur, and highlights clipped
with no data behind them.

That split is the useful part. It says get geometry and expression right at
generation — where, unusually, both are *promptable* — and leave the optical
signature to the grade, where there is a real emulation stack already built.

## What is true of the grade today

repligen grades every generation with the `portrait` preset unless
`--no-postpro` or `REPLIGEN_POSTPRO` says otherwise, so the house look is a
default rather than a flag. A chain grades only its final frame, and only when
`--postpro` names a preset; whether chains should share the house default is
the operator's call.

Video uses the same look through a different instrument. The full house chain
costs about six seconds per 1080x1920 frame, so a 37-second promo would take two
hours; Postpro's exported `house.cube` applies that chain in one ffmpeg pass.
Apparatus pieces encode through the LUT with temporal grain, and `Promo` refuses
a per-frame postpro cut above 240 frames rather than start a render it cannot
finish. Raise the ceiling with `STUDIO_PROMO_POSTPRO_MAX_FRAMES` when a short
piece is worth the wait.

The chain models the emulsion where the literature does: grain is the Boolean
silver-halide model (Newson, Delon and Galerne, CGF 36, 2017) with AFGS1 luma
knots, halation is a difference-of-Gaussians ring in linear exposure with red
widest, and the curve is a per-channel H&D toe and shoulder. Three things are
approximations rather than measurements: `stock_matrix` is a 3x3 dye crosstalk,
not a spectral sensitivity to CMY density model; print-stock curves are presets,
not fitted to a published 2383 datasheet; and the halation ring and tint are
reasoned from the physics without a scan to compare against.

The apparatus rig (slit-scan, motion-drawing, envelope cutting) and the survey
behind it are recorded in [APPARATUS.md](docs/APPARATUS.md).

## Sources

Focal length and distance: [DIYP](https://www.diyphotography.net/85mm-portrait-lens-guide/),
[Fstoppers 50/85/135](https://fstoppers.com/gear/50mm-vs-85mm-vs-135mm-ultimate-portrait-lens-comparison-714921),
[Fstoppers on what actually flatters](https://fstoppers.com/gear/right-focal-length-portraits-isnt-what-most-people-think-901135).
Lighting patterns: [Fstoppers](https://fstoppers.com/lighting/getting-started-portrait-lighting-4-classic-patterns-explained-901256),
[SLR Lounge](https://www.slrlounge.com/common-key-light-patterns/),
[Studio Q](https://www.studioqphotography.com/blog/portrait-lighting-patterns-butterfly-loop-rembrandt-split-short-broad).
Expression: [Rafal Wegiel](https://www.rafalwegiel.com/rafalwegielblog/the-power-of-facial-expression-in-headshot-photography-a-technical-and-psychological-perspective),
[RMCAD](https://www.rmcad.edu/blog/the-psychology-of-portrait-photography-making-subjects-feel-at-ease/).
The AI tell: [Imagera](https://imagera.ai/blog/fix-ai-skin-plastic-look-2026),
[Morphic](https://morphic.com/resources/how-to/fix-ai-generated-skin-realistic).
Model prompting: [FLUX prompting basics](https://docs.bfl.ml/guides/prompting_unified_basics),
[technical parameters](https://docs.bfl.ml/guides/prompting_unified_technical),
[photorealism](https://docs.bfl.ml/guides/usecases_t2i_photorealistic),
[FLUX.1 dev API](https://docs.bfl.ml/api-reference/models/generate-an-image-with-flux1-%5Bdev%5D),
[Gemini image generation](https://ai.google.dev/gemini-api/docs/image-generation),
[FLUX 3 LoRA training](https://docs.bfl.ml/flux_3/flux3_image_klein_lora_guide),
[FLUX.2 training](https://docs.bfl.ml/flux_2/flux2_klein_training).
Film emulation: [spektrafilm/agx-emulsion](https://github.com/aaronmurniadi/agx-emulsion)
(GPLv3; its physics informed the chain, no code copied),
[Spektrafilm LUT generator](https://github.com/ryancara/Spektrafilm-LUT-Generator),
[AFGS1 film grain](https://github.com/AOMediaCodec/afgs1-spec).

## MASTER's law, refitted

In pub5, `MASTER/data/laws.yml` is the canonical Law catalogue. Its executable
Laws govern repository artefacts; they do not make an aesthetic or identity
verdict on a private photograph. STUDIO therefore owns a separate photographic
quality gate: it can measure technical image properties and check that a
private, independent holdout set and review permissions exist, but identity,
expression, composition and photographic judgement still require a human
looking at the full-size images. A passing source-code audit is not a passing
photographic review.

But the rules are stated as principles rather than as syntax, and several of
them arrived in software *from* visual design in the first place — Alexander's
centres and levels of scale are architecture, and the squint test is a painter's
trick that graphic design borrowed and code borrowed after that. Refitting them
is closer to returning them than to translating them.

Where a reading below is measurable, the metric that measures it is named.
Where it is not, it says so; a rule that cannot be checked is a principle, not
a gate, and pretending otherwise is the failure this file's neighbours keep
finding.

### Composition

**`STRONG_CENTERS`** — *each module has one clear centre that organises the
whole.* A frame has one subject and everything else is subordinate to it. Two
competing centres is the commonest composition failure and it reads as
restlessness rather than as an error. Not measurable here.

**`LEVELS_OF_SCALE`** — *detail steps smoothly across scales, with no jarring
jumps.* A photograph should resolve at every distance: the silhouette at a
glance, the features at arm's length, the pores and fabric weave up close. A
jump — sharp face, mushy background texture — is what upscaling and heavy
denoise produce, and it is why an AI portrait can look right in a thumbnail and
wrong at full size. Partly measurable: `Uncanny#texture` collapses when the
smallest scale is gone.

**`SQUINT_TEST`** — *structure evident at a glance.* Squint at the frame until
detail disappears. If the subject no longer separates from the background, the
composition depends on detail the viewer will not always have. This is the
original photographic use; software borrowed it.

**`ANTI_DIVITIS`** — *no styling-only wrappers.* Nothing in the frame that is
not doing work. A prop that is there to fill space is a div with no semantics.

**`SURFACE_AREA`** — *minimise the boundary between inside and outside.* Every
element in frame is a thing the viewer must account for. Fewer, larger, deliberate.

### Honesty

**`LEAST_ASTONISHMENT`** — the strongest rule in the file for generated work.
Nothing in the frame should make a viewer stop and count: fingers, teeth,
earrings that differ, a catchlight in one eye and not the other. Astonishment
here is not delight, it is the moment the picture stops being a photograph.

**`DEFINE_ERRORS_OUT`** and **`POKA_YOKE`** — *design so the error cannot arise.*
Perspective distortion is not correctable at any effort, so the fix is to stand
three metres away, where it cannot happen. Blown highlights hold no information,
so the fix is to expose for them. Both are capture-time decisions that make a
post-production failure impossible rather than survivable.

**`PARSE_DONT_VALIDATE`** — *convert untrusted input into a trusted shape once,
at the boundary.* Fix at capture, not in the grade. `rescue.rb` exists to say
which half of a photograph is still negotiable, and its answer is one layer of
four.

### The set

**`DRY`** — two frames of the same moment are one photograph stored twice. This
is the duplicate that cost this project an image: same cap, same dog, same strip
lights, seconds apart. Measurable: perceptual distance between prepared frames.

**`CONSISTENT_ERROR_STRATEGY`** — *one strategy per module.* One grade across a
set, or the set reads as a pile. Exposure normalised to the set's own median
before grading is this rule applied.

**`MAGIC_COLOR`** — *colour references a token, not a raw value.* A grade
references a stock. "Warmer" is a raw hex; `kodak_portra` is a token, and it
carries an H&D curve, a dye matrix and a grain sigma that agree with each other.

### Process

**`CHESTERTONS_FENCE`** — understand why an element is in frame before removing
it. The clutter on the table may be the reason the picture is warm.

**`REVERSIBILITY`** — keep the ungraded original. Every grade in this repo is
applied to a copy for exactly this reason, and the one time a set was graded in
place, the recovery came out of git.

**`DESIGN_IT_TWICE`** — two setups before committing to one. Cheap in
photography and almost free in generation.

**`BROKEN_WINDOWS`** — one visible flaw undermines a frame that is otherwise
right, and viewers find it faster than they find anything you did well.

**`FULL_BY_DEFAULT`** — *defaults are maximal correctness, no fake-choice tiers.*
postpro's `house` runs the whole analog chain with no flag to discover, and the
camera-profile pass is on rather than waiting to be switched on.

**`ANALOG_WARMTH`** — the one rule already written for imagery, and the one this
project disagrees with in part. Its prescription is "film grain, vintage lens
softness, subtle colour cast"; `house` carries the grain and the cast and
deliberately drops the softness, because simulated defocus on a frame that was
already taken through a lens is invention rather than emulation, and softness is
the one artefact nothing downstream can undo. The operator's instruction
outranks the rule (soul > rules > this), and the disagreement is recorded rather
than quietly resolved.


## Merethe identity LoRA

## Subject identity

The operator-confirmed subject is **Wenche Tommervik**, who uses **Merete** as
her social-network nickname. The existing `merethe` directory, model slug and
`MERETHE` trigger remain unchanged for compatibility. Tommervik.no is public
provenance for the subject and campaign context; a public page or photograph
does not establish consent for likeness generation, provider processing,
training, publication or distribution.

This subject lives beside the other trained identities at `STUDIO/photo/selfie/lora/merethe/`. Generated stills land directly in `./`; the subject directory holds private model setup, sources, data and weights.

## Privacy

On 2026-11-24 the operator approved publication and distribution of the
Merethe/Wenche, Johann and Ragnhild likeness records: the 29 source
photographs, the 18-image captioned training dataset and ZIP, the consent and
evidence records, the Replicate weight manifest, the 15 graded selfies with
their raw stills, the contact sheets and the gallery manifest. The consent
records set `model_publication` and `model_distribution` true. The destination
model stays private on Replicate; its 164 MB weight archive is published as
the `wenche-flux-lora-2026-11-24` release asset.

That approval names the files it covers. It does not make them tracked, and
today the index does not carry them: `STUDIO/photo/selfie/lora/` tracks eight files,
all documentation, training configuration or preparation code, and no source
photograph, captioned dataset, consent record, weight manifest or contact
sheet; `selfies/manifest.js` is generated and ignored. What the index does
carry is fifteen final renders — twelve `SELFIE_*` stills and three `PROMO_*`
cuts. Publication and tracking are separate decisions.

New subject data remains private by default. Adding photographs, consent
records or weights requires a new recorded publication approval; the existing
approval covers only the files named here. Repository visibility and any
history cleanup remain separate operator actions.

A Git checkout writes tracked files with ordinary read permissions. The
consent and IdeaPicture gates still require owner-only files. Before running a
generation, consent check or gallery rebuild from a checkout, run:

    for descriptor in STUDIO/photo/selfie/*/subject.env; do
      subject_dir="${descriptor%/*}"
      chmod 700 "$subject_dir"
      for photos in "$subject_dir/sources" "$subject_dir/dataset"; do
        [ -d "$photos" ] || continue
        find "$photos" -type d -exec chmod 700 {} +
        find "$photos" -type f -exec chmod 600 {} +
      done
    done
    chmod 700 STUDIO/photo/selfie/*/evidence STUDIO/photo/selfie/lora/merethe/weights
    chmod 600 STUDIO/photo/selfie/*/subject.env STUDIO/photo/selfie/*/consent.yml \
      STUDIO/photo/selfie/*/evidence/* STUDIO/photo/selfie/lora/merethe/weights/merethe/replicate_training.json

The gallery assets (`selfies/selfies.html`, `selfies.css`, `selfies.js`) are
static and need no gate.

## Structured capture and laboratory

The photograph API accepts `action: plan` (no provider call) or `action: render_shot` with a `shot` object: scene, framing, distance (1m, 2m, 3m, 5m or selfie), lens, lighting, moment, gaze, composition and optional preset (house by default). Craft compiles the capture independently of the named Postpro laboratory preset. A structured render develops the retained original once. MASTER can call `Contracts::Studio.photograph_plan` or `photograph_shot` through the same API boundary. No model invocation is needed for planning.

The selfie series now selects distinct sittings and named grades rather than an opaque random heavy pass. The ordinary photograph CLI and render API also default to one named house grade; select another with --preset or the API preset field. Native capture applies the sitting’s named grade once and retains the original for before-and-after review. A series using an explicit development chain can also apply the shared look in `Craft::HOUSE_CHAIN`. The legacy internal random grade remains available to the code for explicit exploration and compatibility, but no CLI flag selects it. Optional key_side, catchlight and focus refine structured capture. Capture receipts are private, beside the retained original, and exclude provider upload URLs. Whole-frame technical assessment and before/after deltas are recorded separately from likeness and unreviewed artistic judgments. The refinement API returns stage-specific suggestions without automatically spending money or modifying the photographs. If a fault appears only after the grade, the suggestion points to the laboratory rather than a paid rerender. The explicit `render_candidates` action compares one to four validated shot plans under a maximum of one to eight prediction-client dispatches (including fallback attempts); failed and skipped candidates are reported, and a final selection still requires review. Provider-internal HTTP retries are not counted separately. The existing ledger records the selected recipe, grade seed, likeness verdict and unreviewed status. Named laboratory presets are actual available Postpro looks, not a claim that unavailable consumer stocks have been physically reproduced. The historical research and its provenance live in constitution.yml.

The local `series_plan` action returns up to 24 proposed sittings before any paid call. The same series supports varied, natural, cinematic, editorial, experimental and snapshot directions, each with independent capture and laboratory decisions. MASTER's named selfie requests select these directions from an explicit brief. An operator can record an explicit approve/reject decision for a ledger candidate by series ID, zero-based index and SHA-256 through `review_candidate`; `preferences` summarizes the latest decisions by preset and direction. It never treats a generated image or metric as implicit approval. Preferences stay in the subject's ignored private cache, and are not automatically imposed on an unrelated brief.

## Default selfie route

`ruby STUDIO/photo/selfie/photograph.rb --selfie-series --subject NAME` uses the
subject's pinned, reviewed LoRA by default. When the subject has no reviewed
LoRA it falls back to the `references/` photographs, then to the published
`sources/`: up to four recent `sources/additional/` photographs and four archive
`sources/` photographs, sent to the series' likeness engine,
`black-forest-labs/flux-3.1-image`. Each sitting carries the subject's own skin
clause (`Craft.skin_for`), so a per-subject look reaches every prompt. The ledger records `engine` and
`reference_photographs`. `--engine` and `--inference-profile` remain explicit
overrides; no new flag is required for the default.

Each render also records an ArcFace cosine under `likeness` in `ledger.jsonl`.
The scorer runs only with separate likeness-review consent, an eligible independent holdout set and the Ruby `onnxruntime` and `numo-narray` gems with the buffalo_l models (default `~/.insightface/models/buffalo_l`; override with `STUDIO_FACE_MODELS`). ffmpeg and ffprobe decode and resize pixels. Without those prerequisites the state is `INCONCLUSIVE`, never PASS. Generation reference images are not used as review evidence. A cosine below `0.55` is `FAIL`; review it before publishing. The house sitting keeps portrait-distance geometry with selfie
framing (README §1); `Selfie.phone_selfie` is an explicit arm's-length
distortion study, not the default.

## Likeness series

`ruby STUDIO/photo/selfie/likeness_series.rb stills|clips|frames NAME` is the recipe
the operator accepted for Ragnhild on 2026-12-24.

1. `stills` compiles craft-engine sittings (`Selfie.recipe`) into prompts. Each
   prompt leads with identity, swaps the engine's pore-and-asperity clause for
   clear even skin, and renders raw on `black-forest-labs/flux-3.1-image` with
   five frontal face crops from `references/`. No heavy grade; it made her dark
   and older.
2. `clips` animates a chosen still with `wan-video/wan-2.7-i2v`: one small
   gesture, 5 seconds, 720p.
3. `frames` takes every half second from each clip. The operator picks; the
   ArcFace score falls on turned heads, so it screens and never decides.

`stills NAME 1..8 --brief shoots|warp|best` draws the authored sittings from
`STUDIO/photo/constitution.yml` instead of the craft directions: `shoots` is fifty portrait
sittings that flatter on purpose, `warp` is twenty-four press sittings that do
not (their lead names no skin clause), `best` is the short list. Every still is
a fresh render with its own prompt. Nothing is upscaled, regraded or taken from
another frame unless the operator asks for it; any grade is one light pass
through `STUDIO/photo/postpro/postpro.rb`.

Renders run in waves of six. Dozens at once time out the local ffmpeg and
ffprobe. References are face-only crops; the full sources, and any frame showing
anything but her face and clothed shoulders, never leave the machine. Consent is
checked before every call. The accepted finals stay in the git-ignored
`lora/NAME/out/`.

## Free compute

Audit, likeness, evaluation, validation and postpro are local and free; they need only Ruby, ffmpeg and libvips. Training is the one paid step. Export the exact subject package with `ruby STUDIO/photo/selfie/train.rb --subject NAME --package-only`, then run that package on a free GPU (Kaggle or Colab) if you accept the third-party data exposure. Replicate remains the default because it keeps the subject photographs inside the existing provider relationship and produces a receipt; do not trade likeness or privacy for free GPU time.

## Prompting the models you can reach

The catalogue's default engine, `google/nano-banana-2.1`, is a reference model:
it keeps a face from the subject's own photographs. With no reference
photographs the series renders on the pinned LoRA instead, and the ledger
records a `reference_photographs` count of 0. Every nano-banana output carries a
SynthID watermark, so a generated frame is never evidence that an event
happened.

Four rules come from the vendors' own documentation:

- Medium first. Open with the stock and what it does to the frame, then the
  subject, the setting and the light. `Selfie.scene` does this.
- No negative prompts. FLUX.1 dev, FLUX.2 and FLUX 3 Image have no negative
  field. Name what fills the space: "highlights rolling off with retained
  texture", not "no clipping".
- Name the camera and the lens, and what each does. "Shot on a 35mm SLR, 50mm at
  f/2.8, visible grain" beats "professional photo".
- Only what is visible. No "beautiful", "iconic" or "masterpiece".

Guidance is the realism knob on FLUX.1 dev. Its range is 1.5 to 5, and Black
Forest Labs states that a high scale improves prompt adherence at the cost of
reduced realism; the `identity` profile runs at 2.5 for that reason.

Each sitting gets its own inference seed. `Selfie.inference_seed` derives it from
the subject and the sitting, and a retry of a rejected sitting salts it, so the
same prompt cannot buy the same frame twice. `inference.seed` in
`training_standards.yml` remains the A/B control.

A LoRA that returns one composition for every prompt is usually a caption and
dataset problem: the trigger absorbs whatever the captions do not name. Black
Forest Labs quotes 1500 to 3000 steps for a character LoRA; the shared standard
here trains 1000. Treat the gap as a candidate cause to test against a holdout,
not as a measured one.

## Consent and source rights

Likeness generation and each Replicate image upload require a consent record
with written subject permission for `likeness_generation` and
`provider_processing`. Dataset preparation additionally requires explicit
`model_training` and `model_retention` permission, plus `training_use` rights
for every source set. Merethe's source evidence must cover `me2_archive` and
`additional_images`; ZIP upload and model training additionally require a
separate `training_dataset` rights entry. Model publication and distribution
are independent permissions and default to false; the three subject records
here carry the operator's 2026-11-24 approval for both.

Copy `config/consent.example.yml` to the local
`merethe/consent.yml`. Record written subject permission in a
private file under `evidence/`; use separate rights evidence for each source
set. A public webpage is provenance, not permission to train or send
photographs to a provider. The evidence directory must be mode 0700 and each
record mode 0600. The gate reads but never creates or infers permission.

The repository ignores new untracked subject data; the approved records named
in Privacy are tracked. Ignore rules do not untrack files or erase earlier
commits. Repository visibility and history cleanup remain separate operator
actions.

## Additional portraits

The previous public source copies, per-image captions and face-match notes
have been removed from this tree. Any future material must be supplied and
reviewed locally, with written subject permission and separate photographer or
source-rights evidence before generation, provider processing or training. A
public webpage URL is provenance, not permission. Keep approved local material
under `sources/additional/`; each image needs a same-basename `.txt` caption
containing the `MERETHE` trigger.

## Recover and prepare

From the repository root:

\`\`\`sh
ruby STUDIO/photo/selfie/lora/merethe/prepare.rb --recover
\`\`\`

This downloads the 15 historical originals from commit
\`8e1955ae130592ab7c20ee266c024f061431c67e\` into the ignored local \`sources/\`
folder and verifies every file against its original Git blob SHA-1. Originals
are not modified.

The first face-led curation contains only \`10.jpg\` through \`13.jpg\`. The other
archived frames remain available in \`sources/\` but are not placed in the general
identity dataset by default: some are low-resolution, overlaid with text or
stickers, lack a visible face, or use intimate/cropped framing. In particular,
this avoids teaching a general-purpose identity model from intimate images.

Four clean portraits are not enough for a reliable first training. Add at least
eight more suitable photos to reach the 12-image minimum; eight to fourteen
additional photos (12–18 total) is the preferred range. Put them in the local,
ignored folder `merethe/sources/additional/`. Prefer ordinary,
non-intimate photos with her face clearly visible, varied expressions, angles,
clothing and everyday settings. Avoid filters, stickers, text overlays, heavy
retouching and repeated near-duplicates. Each image needs a same-basename \`.txt\`
caption in that folder, and the caption must include the trigger word \`MERETHE\`.

Example pair:

\`\`\`text
sources/additional/photo-01.jpg
sources/additional/photo-01.txt
\`\`\`

After adding and reviewing the images, run:

\`\`\`sh
ruby STUDIO/photo/selfie/lora/merethe/prepare.rb
\`\`\`

The preflight refuses fewer than 12 or more than 18 images, missing captions,
invalid caption triggers and missing/corrupt archived sources. It builds a
private ZIP only after these checks pass. Each previous prepared dataset and
training ZIP is retained under the ignored .cache/prepared-archive-* folder
before a new pair is published; an interrupted publication leaves its staging
files in place and reports their recovery path. The report is written to the ignored
\`.cache/prepare_report.json\`. The target is 12–18 images, in line with the
trainer's dataset guidance.

## Model selection and training readiness

The default remains a baseline, not a measured winner. Compare Nano Banana 3, FLUX 3.1 Image, GPT Image 2 and the existing approved LoRA on the same private reference set, independent holdouts and three matched sittings. Explicit engine selection never silently falls back. The newer FLUX 3 Klein Base trainer returns a separate adapter rather than a FLUX.1 model pin; it requires a new training and inference adapter before production use. Do not apply FLUX.1 parameters to FLUX 3.

Sources (verified 2026-12-17): [Nano Banana 3](https://replicate.com/google/nano-banana-3/readme), [FLUX 3.1](https://replicate.com/black-forest-labs/flux-3.1-image/readme), [FLUX 3 Klein](https://github.com/black-forest-labs/flux-3-image-klein), [SimpleTuner recipe](https://github.com/bghira/SimpleTuner/blob/main/documentation/quickstart/FLUX3_IMAGE.md), [Replicate trainer](https://replicate.com/simpletuner/flux-3-klein-image), [identity benchmark](https://arxiv.org/abs/2609.04151), [holistic identity](https://arxiv.org/abs/2607.25622). Research claims are hypotheses until reproduced on our private holdouts. Additional open work: [DisCO](https://github.com/Qualcomm-AI-research/disco) (FLUX.1-based, non-commercial restrictions), [PhotoMaker](https://github.com/TencentARC/PhotoMaker) (baseline), and [BeyondFacial](https://dids-aigc.github.io/BeyondFacial/) (whole-person identity evaluation). Review face geometry, expression, hair, body cues, scene adherence and realism; compare untouched full-size captures before grading. Never approve a likeness on a metric alone.

Run `ruby STUDIO/photo/selfie/lora.rb readiness --json` first. Select only ready subjects with repeated `--subject NAME` flags. Credit is not spending authorization; choose an explicit ceiling per batch. Keep private assets outside Git; back up local data before pulling the privacy cleanup.

## Training plan — shared with Johann and Ragnhild

The existing FLUX.1 baseline uses one pinned trainer and canonical contract:

- Trainer: `replicate/fast-flux-trainer`
- Immutable trainer version: `080f17375c73ef43e1009da9d560ab5f935176c61a0c7a88866c8b8387057675`
- Trigger: the subject-specific value in the private descriptor
- Training type: `subject`
- Training steps: `1000`
- Seed: `42`
- Dataset: 12–18 varied, captioned, private photographs around 1024px
- Destination: `REPLICATE_DESTINATION` in the local, owner-only `subject.env`

The exact contract lives in `STUDIO/photo/selfie/config/training_standards.yml`. The same
file supplies the Replicate request, dataset-size bounds and inference defaults.
The validator checks the local plan, trigger, captions, filesystem permissions,
consent and source-rights records before training is eligible.

Before training, place 5–24 approved evaluation photographs in the local
`evaluation/` directory. They must be separate from the training dataset,
byte-distinct from every training photograph, and stored in a 0700 directory
as singly-linked, non-empty 0600 files. The subject's consent record must
separately authorise likeness review, and the evaluation photograph source
rights must cover `review_use` with private evidence. Never add holdout images
to the training archive.

Run the read-only preflight first:

```sh
ruby STUDIO/photo/selfie/lora.rb readiness --json
ruby STUDIO/photo/selfie/validate.rb --json
```

Only when the named subjects are ready, and after the operator has deliberately
selected a total spend ceiling for this batch, training may be started. The
required spend argument is an explicit ceiling, not a price estimate:

```sh
ruby STUDIO/photo/selfie/train.rb --subject johann --subject ragnhild --approve-spend-usd 5.00
```

Replace `5.00` with the actual total USD ceiling explicitly approved for the
batch. The runner preflights every selected subject, independent holdouts and review consent before the first upload,
verifies every destination is private, and records each successful result as
`TRAINED_NEEDS_LIKENESS_REVIEW`. It does not mark the new model as approved.

Generate three private candidate portraits for each subject and compare them
against the separate evaluation/holdout photographs, never the training
photographs. Candidate rendering makes provider predictions and may incur
charges; it is not part of a read-only readiness or profile-settings check:

```sh
ruby STUDIO/photo/selfie/review.rb --subject merethe --candidate
```

The private contact sheet and report are written below
the subject's private likeness-review cache. Repeat for Johann and Ragnhild.
Only after the person is recognisable in every candidate should the exact
immutable model version be entered in that subject's local
`subject.env` as `LIKELINESS_REVIEWED_VERSION`. Also set `LIKELINESS_REVIEWED_RECEIPT_SHA256` to the review command’s reported `review_receipt_sha256`. A new receipt, changed image, expired review or different inference profile needs explicit approval.

The four-image final batch is a separate operation. Selfie generation is
append-only: no prior portrait, graded still, film or sidecar is replaced or
deleted. Compare each new series with the previous one in the private gallery.

## Promotional campaign — Tommervik.no

Campaign purpose, as confirmed by the operator: create portrait and video assets
for Merethe's business, [Tommervik.no](https://www.tommervik.no/). The site's
current public presentation includes courses, meditation and podcast content;
use its approved wording, current brand assets and a clear link back to the
site. The campaign must not invent testimonials, qualifications or service
outcomes, and must not make diagnosis, treatment or guaranteed-recovery claims.
See the site's [ethical guidance](https://www.tommervik.no/etikk-og-moral/).

This brief records the requested creative purpose; it is not a consent record.
The training and generation permissions do not grant public-use rights by
themselves. Before a film or image is published or distributed, Merethe's
private consent record and every contributing source set must separately
approve `model_publication` and `model_distribution`, with the corresponding
private evidence. Keep candidate renders and finished promo files private until
those release checks pass. Nothing from this campaign belongs in Git.

## Promo video

Once the LoRA renders a selfie series, cut it into the piece the subject
watches:

\`\`\`sh
ruby STUDIO/dilla/dilla.rb industrial-techno --bars 8 --out dilla.wav
ruby STUDIO/repligen/promo.rb --subject merethe --audio dilla.wav --out merethe-promo.mp4
\`\`\`

\`promo.rb\` pushes each still, crossfades them, lays the \`dilla_heavy\` film
look over the whole piece and sets the dilla render underneath; it writes
\`merethe-promo.mp4\` and a \`.promo.json\` sidecar. This is the assembly step
after generation and training, not a substitute for either.

## Subject environment

Copy `config/subject.env.example` to the ignored local
`merethe/subject.env` when private subject configuration is
needed. Keep the descriptor and model settings outside Git. A private training
manifest may live under \`weights/merethe/replicate_training.json\`.
Do not put API tokens in this file.
