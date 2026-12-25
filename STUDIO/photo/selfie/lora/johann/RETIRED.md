# Johann retirements

On 2026-12-08 the reference fallback was audited. `idea_picture.rb` reads the
first four sorted images in `sources/additional/`; that list had been feeding a
clean-shaven younger frame, a black-and-white hood frame and a two-person photo
into generation.

Retired from the active reference set into `out/retired-johann-source-*`:

- `johann-1.jpg` — clean-shaven younger appearance
- `johann-2.jpg` — black-and-white hooded frame
- `johann-20240627_000251.jpg` — two-person photo
- `johann-3.jpg` and `johann-474625749.jpg` — red/hard-light hood frames
- `johann-4.jpg` and `johann-self_2024d.jpg` — black-and-white partial frames

Retired from `dataset/` into `out/retired-johann-dataset-*`:

- `01`, `face_02`, `face_04`, `src_02`, `src_03`, `src_04`

The dataset keeps one representative from each distinct scene: `02`, `03`,
`face_01`, `face_03`, `src_01`, `src_05`. The current published LoRA was trained
before this pruning and does not change until retraining. The five new chat
images are still not present as files in the workspace.
