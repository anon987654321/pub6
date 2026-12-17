# Johann sources

Seven photographs of the subject, recovered 2026-12-17 from the pull-request
refs of `anon987654321/pub4`. They were invisible to a plain `git log --all`
because they only ever lived on `refs/pull/*/head`; fetching those refs brought
them back. Every file is the exact blob from that history.

| Local file | Origin in pub4 | Commit | Size |
| --- | --- | --- | --- |
| `johann-20240627-000251.jpg` | `STUDIO/lora/johann/sources/20240627_000251.jpg` | `85000cd` | 3648x2736 |
| `johann-20240705-161331.jpg` | `STUDIO/lora/johann/sources/20240705_161331.jpg` | `85000cd` | 2944x2208 |
| `johann-20260725-015451.jpg` | `STUDIO/lora/johann/sources/20260725_015451.jpg` | `85000cd` | 4128x3096 |
| `legacy-02.jpg` | `STUDIO/lora/johann/2.jpg` | `1f31a9f` | 1440x1194 |
| `legacy-03.jpg` | `STUDIO/lora/johann/3.jpg` | `1f31a9f` | 960x1280 |
| `legacy-04.jpg` | `STUDIO/lora/johann/4.jpg` | `1f31a9f` | 676x1428 |
| `legacy-939ff474.jpeg` | `studio/lora/johann/939ff474-580a-40f3-96ec-cafc9e7544d0.jpeg` | `687c07a` | 1080x1920 |

Three are full-resolution phone captures. The rest are older, smaller selfies
with harder light — useful as lighting variety, weak as likeness detail.

## One file was not him

`legacy-01.jpg` (`STUDIO/lora/johann/1.jpg`, `1f31a9f`) is a studio-style
black-and-white portrait of a different, much younger man with no beard and a
different bone structure. It sat in the same folder as the others, so the folder
was a mixed collection, not a curated set. It is quarantined at
`../out/not-johann-legacy-01.jpg` rather than deleted: if it is the subject at
twenty, say so and it comes back, but training on it as-is would pull the face
toward a stranger.

## Duplicates and derived files

- `STUDIO/lora/johann/self_2024d.jpg` and `4.jpg` are the same blob.
- `474625749_9096842643726968_8361561957813202242_n (1).jpg` and `3.jpg` are
  the same blob.
- `MASTER/tools/lora/johann/*.jpg` and `MASTER/tools/studio/lora/johann/*.jpg`
  hold byte-identical copies of `1..4.jpg`.
- `dataset/a_photo_of_johann_01..03.jpg` (`85000cd`) are derived crops of these
  sources, not originals, so they were left in history rather than restored.

## Standing conditions

`consent.yml` and its evidence are valid for this subject, and since
2026-12-17 they cover `subject_sources` and `likeness_review` too, so all five
actions validate.

What is still absent is a likeness review receipt: `--check-model` refuses with
`UNREVIEWED_VERSION` because there are no local weights and no approved review,
and a review needs a render, which needs a provider call. Seven photographs is
also thin for training — enough to see the face, not enough to hold it across
poses.
