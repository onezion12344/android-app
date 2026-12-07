# Launcher artwork — provenance and derivation

**Noice** (`com.github.ashutoshgngwr.noice`), the free fork. The three adaptive layers
already existed here, but the art itself was the problem: the ground was near-white
`#FEFEFE` so the icon dissolved on any light wallpaper, the glyph was a dot pattern with
~1.7 dp hairlines that greyed out at 48 dp, `ic_launcher_round.png` was byte-identical to
`ic_launcher.png`, and the artwork was upstream third-party GPL art with no relation to
the OneZion mark.

> **Licence, read this before merging.** This repository is a GPL-3.0 fork of a
> third-party app. Artwork distributed inside it is distributed under the same licence:
> **the replacement icon in this branch is GPL-3.0**, not the unrestricted original
> artwork the other three apps got. That is a licensing decision, not a technical one —
> the owner decides whether a GPL-licensed OneZion mark is wanted before this branch is
> merged. Nothing here was traced or copied from the upstream glyph; the mark was
> generated from scratch, but the licence travels with the repository it ships in.

The family rules (silhouette language, allowed palette, safe-zone geometry, derivation
algorithm) are defined once, in the OneZion Connect repository:
`docs/launcher-artwork.md`. This file records only what is specific to this app.

## 1. Source

| | |
|---|---|
| Model | `codex/gpt-6.2-sol` via `POST http://127.0.0.1:3425/v1/images/generations` |
| Requested | `{"model":"codex/gpt-6.2-sol","prompt":"…","n":1,"size":"1024x1024"}` |
| Answer | `HTTP 200`, 24.1 s, 1,258,537 bytes, **1254 × 1254** RGB (colour type 2, no alpha) |
| Requested at (UTC) | 2026-12-07T11:34:25Z |
| Raw response SHA-256 | `b395ede5ac421dfb2b4307debef840686b9d754947287efbac19d4fe90541a1a` |
| Committed master `docs/launcher-artwork/source-1024.png` | `16f2224e2e49d86df20df275c435334e0629bf6e4f18141d3be2aa1df62b70e7` |
| Prompt (verbatim) | `docs/launcher-artwork/generation.json` |

Accent line — concentric arcs are the only curved-line motif in the family, so this mark
reads as a sound ideogram even when the face blurs:

> the sheep wears warm gold #F5C759 headphones: a thin gold band over the top of the head
> between the two horns, and one gold earcup covering the base of each horn. Three
> concentric cream #FBEFDF arcs radiate out from the left side of the wool like sound
> waves, the arcs separated by navy gaps.

## 2. Palette

Ground `#16374B` replaces `#FEFEFE`; cream `#FBEFDF` wool; horn blue `#516E82`; warm gold
`#F5C759` as this app's single accent. Measured back out of the committed source (8-bit
quantised histogram): `#103048` 42.0 %, `#103848` 27.6 %, `#F8E8D8` 15.0 %, `#486880`
4.7 %, `#F0B850` 1.6 %.

The ground change is the whole point: at 48 dp on a light wallpaper the old icon was a
white square with a faint grey speckle. It is now the only icon in the family with a warm
gold accent, and the arcs give it a silhouette no sibling has.

## 3. Derivation

Same algorithm and the same script as the rest of the family
(`docs/launcher-artwork/render_icons.py` in the OneZion Connect repo). Numbers for this
app, all in `docs/launcher-artwork/checks.json`:

| Step | Result |
|---|---|
| Corner-seeded flood fill, tolerance 24, sampled ground `#12374E` | 73.8 % of the canvas removed |
| Feather: 1 px erode + radius 1.0 blur, edge unmixed against the ground | no navy halo on the transparent layer |
| Safe-zone fit: bbox ≤ 66.7 % and inside the 72/108 dp circle | bbox 57.3 %, max opaque radius 333.9 px of 341.3 px, centre offset (0, 0) px |
| Corners transparent | alpha `[0, 0, 0, 0]` |
| Subject opaque | 99.39 % of the core at alpha 255 |
| Monochrome | one colour, `#FFFFFF` + alpha; 14,946 enclosed ink pixels punched out |

The three sound arcs are separate islands in the alpha mask. They survive as three
distinct strokes down to 48 px because each arc is drawn far heavier than the old ~1.7 dp
hairlines.

## 4. What is in the tree

| Path | What it is |
|---|---|
| `app/src/main/res/mipmap-{m,h,x,xx,xxx}dpi/ic_launcher.png` | legacy square, 48/72/96/144/192 (replaced) |
| `…/ic_launcher_round.png` | legacy circular clip, same sizes (replaced with a real clip) |
| `…/ic_launcher_foreground.png` | adaptive foreground, 108/162/216/324/432, transparent (new) |
| `…/ic_launcher_monochrome.png` | adaptive monochrome, same sizes, `#FFFFFF` + alpha (new) |
| `…/mipmap-anydpi-v26/ic_launcher{,_round}.xml` | now point at the two mipmap layers instead of `@drawable/launcher_108` |
| `…/values/colors.xml` → `ic_launcher_background` | `#FEFEFE` → `#16374B` |
| `app/src/main/res/drawable/launcher_108.xml` | **deleted** — the upstream dot-pattern vector, replaced on both layers |
| `docs/launcher-artwork/` | source, masters, store icon, `generation.json`, `checks.json`, `assets.json` |

Left alone deliberately: `res/drawable/launcher_24.xml`. It is still the upstream 24 dp
glyph used as the notification small icon
(`SoundPlaybackNotificationManager`, `SoundDownloadNotificationManager`), in the About
screen and in `alarm_ringer_activity.xml` — it is not the launcher icon, and changing it
means deciding what a monochrome notification mark should be. `ic_preset_shortcut` and
the app-intro colours are untouched.

## 5. Verification

This repo has no CI workflow. `.github/workflows/android-icon-resources.yml` (new) runs on
any change to `app/src/main/res` and does two things with `aapt2`:

1. `aapt2 compile --dir app/src/main/res` over the **whole** resource tree — every XML file
   still parses and every PNG still compiles, including the ones edited here;
2. `aapt2 link` of the icon resources alone against a synthetic manifest that declares
   `android:icon`/`android:roundIcon` and the background colour — which proves the adaptive
   XML resolves its three layers and that the declared densities exist.

Scope, stated plainly: it does **not** run the Gradle build. A full
`:app:processDebugResources` would also pull the AndroidX dependency graph, and this
workflow is deliberately a resource gate for the icon set only. The full app build of this
fork is unverified by this branch.

## 6. Licence

GPL-3.0, as the repository it ships in — see the warning at the top. The artwork is
original (generated, not traced, not copied from upstream), but it is distributed under
the same copyleft as the rest of this app.
