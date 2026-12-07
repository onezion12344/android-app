# Licence — Noice launcher icon derivative (GPL-3.0)

This file is the per-asset licence note for the launcher icon art added to this
repository on branch `icons-2026-12-07`. It applies **only** to the files listed in
§3, and it does **not** reach the brand master or any other repository — see §4.

## 1. The grant

The icon files listed in §3 are part of this application and are distributed under the
**GNU General Public License, version 3**, the same licence as the rest of this
repository — the full text is in [`/LICENSE`](../../LICENSE). SPDX identifier:
`GPL-3.0-only` (this repository names no "or later" clause).

You may copy, modify and redistribute them under those terms, and the copyleft
obligations of GPL-3.0 apply to them exactly as they apply to the app's source code.

Copyright (C) 2026-12-07 the OneZion project. Authorship is recorded in this
repository's git history.

## 2. What the derivative is

The art is a **generated derivative of the owner's Yellow Sheep mark**, produced for this
app only. Named for the record as **"Yellow Sheep — Noice variant"**.

| | |
|---|---|
| Upstream mark this derives from | `onezion-connect-icon.png`, the owner's Yellow Sheep brand master |
| Mark SHA-256 | `72c98a35ad223534a1a6ab3427e90a639798857f3b8a71704509927eb5f7cc50` |
| Generation route | Magpie codex image route, `POST http://127.0.0.1:3425/v1/images/generations`, model `codex/gpt-6.2-sol` |
| Generated at (UTC) | 2026-12-07T11:34:25Z |
| Source as returned (1254 × 1254 RGB) | SHA-256 `b395ede5ac421dfb2b4307debef840686b9d754947287efbac19d4fe90541a1a` |
| Committed source master (1024 × 1024) | SHA-256 `16f2224e2e49d86df20df275c435334e0629bf6e4f18141d3be2aa1df62b70e7` |
| Prompt, verbatim | [`generation.json`](generation.json) |
| Derivation steps and measurements | [`../launcher-artwork.md`](../launcher-artwork.md), [`checks.json`](checks.json) |

Nothing in the derivative was traced, copied or recoloured from the upstream Noice
glyph. The upstream vector `app/src/main/res/drawable/launcher_108.xml` was deleted by
this branch and is not incorporated into the new art in any form.

## 3. Files this licence covers

Launcher resources (22 files, every density):

- `app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`
- `app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher_round.png`
- `app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher_foreground.png`
- `app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher_monochrome.png`
- `app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`
- `app/src/main/res/mipmap-anydpi-v26/ic_launcher_round.xml`

Supporting assets and records in this directory:

- `source-1024.png`, `foreground-master-1024.png`, `monochrome-master-1024.png`,
  `icon-512.png`
- `generation.json`, `checks.json`, `assets.json`

Per-file sizes, dimensions and SHA-256 are in [`assets.json`](assets.json), where every
entry carries `"licence": "GPL-3.0-only"`.

## 4. Scope — what this licence does **not** cover

This grant is deliberately narrow. It covers the files in §3 and nothing else.

- **It does not cover the brand master.** `onezion-connect-icon.png` (SHA-256 above) is
  the owner's own mark. It is not part of this repository, it is not relicensed by this
  file, and nothing here grants any right to it.
- **It does not cover the other three apps' icon sets.** The icons in the
  `onezion-connect`, `onezion-vpn-client` and `ultimate-connect` repositories are
  original artwork distributed without this copyleft. They stay exactly as they are;
  this file is not a licence for them and must not be read as one.
- **It does not cover the rest of this application.** The app's own resources and code
  keep whatever licence they already had.

In short: the GPL-3.0 grant here exists because this icon ships inside a GPL-3.0
application. It is not a statement about the Yellow Sheep brand, and it must not be
cited as one.

## 5. Why the icon is GPL-3.0 at all

The icon is not derived from GPL code — it was generated from the owner's own mark. It is
GPL-3.0 because it is distributed as part of this GPL-3.0 application, which is the
option the owner chose for this fork. The alternative — keeping upstream art, or shipping
no icon change — was considered and rejected; see the decision recorded in
[`../launcher-artwork.md`](../launcher-artwork.md) §6.
