# Fork inventory, `chab/oxo_synth2` upstream

A per-commit record of what this fork changes, which of those changes fix
upstream defects, and the evidence for each. Regenerate the mechanical parts
with `.agents/skills/synth2-upstream-contributions/scripts/inventory.sh`; the root causes and verdicts below are the part
that needed reading code and must be kept by hand when commits land.

Verified against `upstream/master` = `2dff2c6 "Version 1.1.8 (build 17)"`.
The previous probe was `dd4a129` (1.1.8, build 16); the only upstream change
since is **build 17, which merged the first four of this inventory's
"Welcome" fixes as PRs #23–#26** (see below). Re-probe before trusting any
verdict in this file — it is a snapshot, and the upstream author is actively
merging.

### SHIPPED upstream in 1.1.8 build 17 — do not re-file

These four were filed as issues and merged; their entries below are kept for
the root-cause reasoning, **not** as open candidates:

| Fork commit | Issue | PR | Upstream squash |
|---|---|---|---|
| `b7fd7e7` | #20 | #23 | `f48841f` |
| `95b70a0` | #21 | #24 | `6ed632e` |
| `6a1e9eb` | #16 | #25 | `3fb54d6` |
| `d80194b` | #17 | #26 | `e1c4341` |

`39aeeb9` and `98f6138` are still fork-only / already-done respectively, and
`7304dad` is still Debatable. Issue #19 (the scalable-UI proposition) is
acknowledged but **not** merged — the author said he would look at it "next
week or something".

## Contents

0. [SHIPPED upstream in 1.1.8 build 17 — do not re-file](#shipped-upstream-in-118-build-17--do-not-re-file)
1. [Which branch](#which-branch)
2. [The acceptance filter](#the-acceptance-filter)
3. [Welcome — send these](#welcome--send-these)
4. [Debatable](#debatable)
5. [Features — fork only](#features--fork-only)
6. [Superseded hashes](#superseded-hashes)

## Which branch

The fork's `master` is **not** a mirror of upstream: it is the fork's own
mainline and a strict **superset** of `upstream/master` (it holds upstream plus
the fork's work). Verified 2026-11-29: `git merge-base --is-ancestor
upstream/master origin/master` passes and `git rev-list --count
upstream/master..origin/master` = 33. So the fork has **no** pristine upstream
mirror branch, and there is nothing to reconcile against one.

```
tulitheprogrammer-literate-invention     merged into master; 0 behind upstream
```

Two traps this creates:

- **Inventory the right branch.** If the checked-out branch is frequently *not*
  the fork's work (a skill branch, a release branch, a stale scratch branch),
  a probe reports zero commits and "marker not found in either" for every
  entry — which reads as "there is nothing to send". Always pass `--fork`.
  `.agents/skills/synth2-upstream-contributions/scripts/inventory.sh` exits 4 instead of printing an empty table when the
  defaulted branch has no commits of its own, and lists branches that do.
- **Staleness hides fixes.** Upstream ships releases, so a "missing" verdict
  may be stale. Before drafting anything, confirm the fork is not behind:
  `git rev-list --left-right --count upstream/master...origin/master` (left
  number 0 = in sync). Patches must rebase onto current `master`. Sync first
  with the sibling `synth2-fork-maintenance` skill.

`contribute/patch-search` is an older lineage whose commits are all `+` in
`git cherry` against `literate-invention` too — it is superseded.
`contribute/upstream-fixes` has zero commits of its own: do not use it. Cite
`literate-invention` / `master` hashes in issues and PRs. `5a59ec2`, `9be1b69`
and `eea87f5` are upstream merges, not fork work.

## The acceptance filter

`README.md` "Contributions to this repository" is the whole test. Read it
before proposing anything, because the verdict decides whether the work is
worth formatting as a PR at all:

> The scope here is Synth1 and nothing more: the goal is a faithful clone
> for modern computers, the next best thing to Daichi's own code. Fixes,
> ports and differences from how the original sounds are welcome. New
> features belong in forks.
>
> If you have a suggestion for this repository, open an issue first, so
> that we agree on something before you spend time on it.

So: a change that makes an existing behaviour correct (a build failure that
prints no diagnostics, an installed bundle that breaks when the checkout
moves, an AU that reports another product's version) is in scope. A change
that adds a new capability is a fork feature even when it is good, and `gh pr
view 8` (patch types / favourites / tags / colours / filtering) was closed by
the owner for exactly that reason.

The "open an issue first" sentence is not decoration. Every one of the
welcome fixes below is best delivered as an issue that describes the defect
and offers the patch, not as an unrequested PR.

One live exception worth remembering: in that closed PR the maintainer said
he was open to **patch colours**, because Synth1 itself had them. That makes
`327b23e` the single feature with a plausible path in — and it still needs an
issue before a PR.

Also relevant to any PR: names and icons are not under the code license.
A fix that hardcodes the fork's product name, bundle id or AU subtype is
unusable upstream; deliver it parameterised (as `95b70a0` and `39aeeb9`
already are, reading `Identity.xcconfig`).

## Welcome — send these

**All four of the genuine defects below have been merged** into upstream
1.1.8 build 17 (PRs #23–#26). Keep the section for the root-cause reasoning
and as a template for the next round; **do not re-file them.**

| Issue | Fork commit | PR | State |
|---|---|---|---|
| #16 | `6a1e9eb` | #25 | **MERGED** `3fb54d6` |
| #17 | `d80194b` | #26 | **MERGED** `e1c4341` |
| #20 | `b7fd7e7` | #23 | **MERGED** `f48841f` |
| #21 | `95b70a0` | #24 | **MERGED** `6ed632e` |
| #19 | `7304dad` | — | acknowledged, still open (the "UI proposition": the author said "next week or something") |

`#18` was filed first for `b7fd7e7` with the wrong root cause; it is closed as
"not planned" with a pointer to #20. Do not reopen it.

**Set aside 2026-11-20 after verifying upstream:** `591ad14` and `98f6138` —
see the DROPPED entries below for why. Do not revive them without new
evidence.

The remaining live candidate is `39aeeb9` (three install hazards in
`build_vst3.sh` / `build_linux.sh`) — never filed, still absent upstream.


### `b7fd7e7` — a failing build prints "Binary file … matches" (SHIPPED: #23 → `f48841f`)

`build_vst3.sh:47`, one line: `grep -E` → `grep -aE`.

**CORRECTED 2026-11-20 — the original verdict ("a successful build reported
as a failure") is WRONG.** Do not repeat it. `cmake --build … || { grep …;
exit 1; }` runs the `grep` **only inside the `||` block**, so it cannot
manufacture a failure: the `exit 1` already happened. Measured, both
branches exit 0:

```
$ grep -E  "error:|BUILD FAILED" b.log   →  rc=0  Binary file b.log matches
$ grep -aE "error:|BUILD FAILED" b.log   →  rc=0  fatal: BUILD FAILED
```

The real defect is the **loss of diagnostics**: on a genuine failure the
developer is told "Binary file … matches" and must open a multi-megabyte log
by hand. Nothing about stale VST3s / half-installs is true.

**Why it still lands.** Same one character, and a build failure is the moment
a contributor most needs the error text. Filed as #20 with the wording above.

### `95b70a0` — an AU that advertises the wrong product's version (SHIPPED: #24 → `6ed632e`)

`OxoSynth2VST3/CMakeLists.txt` +12 lines, `au-info.plist` one line.

**Root cause.** The AU's `AudioComponents` integer `version` was a literal
maintained by hand beside `MARKETING_VERSION`. The official tree has kept
them in step by hand at every release — traced through `e4a4d8d` … `97a3821`
and now `dd4a129`, `1.1` → 65792, `1.1.1` → 65793, … `1.1.7` → 65799,
**`1.1.8` → 65800** — which is why nobody saw it. A fork that changes only
`Identity.local.xcconfig` inherits a stale literal: the fork's Synth2.1 build
reported **1.1.2** to hosts while its VST3 and Info.plist both said 2.1, so
hosts keyed on the AU version saw another product.

**Fix shape.** `string(REGEX MATCH …)` the version, then
`math(EXPR major * 65536 + minor * 256 + patch)`, and replace the literal
with `@OXO_AU_VERSION@` — the same placeholder path the plist already uses
for the names. Reproduces 65794 for the official 1.1.2 and yields 131328 for
2.1; a missing patch component counts as 0. The iPad plist is untouched, it
has no CMake configure step.

**Why it lands.** It removes a hand-maintained duplicate of a value that is
already machine-readable, and it fixes forks, which is where the maintainer
says this repository's users diverge. The plist already has the
`@OXO_*@` mechanism, so this is not a new idea, just an unused slot.

### `6a1e9eb` — the installed AU dies when the checkout moves (SHIPPED: #25 → `3fb54d6`)

`build_vst3.sh`, +16 lines.

**Root cause.** The SDK's AUv2 wrapper keeps its DSP in
`Contents/Resources/plugin.vst3`, which **in the build tree is a symlink**
into `OxoSynth2VST3/build`. `rsync -a` copies the link as a link, so
`build_vst3.sh` installed a component pointing back into a checkout. Move or
delete the checkout and the AU breaks; a strict code-seal check also rejects
it ("invalid destination for symbolic link in bundle"). The maintainer's own
`tools/prepare_mac_installer:181-189` already replaces that link with a real
copy **for the pkg** — so the dev install is inconsistent with his own
release path, not a deliberate choice.

**Fix shape.** After the `rsync`, if the inner path is a symlink, replace it
with a real `rsync -a` copy of the built bundle and re-`codesign --force
--sign -` inner then outer (sealing an added resource invalidates the
component signature; ad-hoc is right for a dev install).

**Evidence.** `auval` PASS, VST3 validator 47/47 on the installed component,
no symlinks left in it.

**Why it lands.** The precedent is already in the repository.

**Carry-along.** `35e8c08` ("Note the install's symlink fix in the build
notes") documents it in `AGENTS.md`. Any offer carries both commits.

### `39aeeb9` — three install hazards in one script

`build_vst3.sh` +79 lines (plus README/AGENTS notes). Splittable into three
independent offers if the maintainer wants them one at a time.

1. **`--global`** installs the VST3 to `/Library/Audio/Plug-Ins/VST3` but
   keeps the AU in `~/Library/Audio/Plug-Ins/Components`: a `Components`
   folder symlinked onto an exFAT volume is not scanned by
   `AudioComponentRegistrar` (measured on one machine: 48 bundles present, 4
   registered), so an AU installed there never loads at all.
2. **exFAT AppleDouble.** Writing a bundle on exFAT makes the filesystem
   create `._NAME` sidecars, and neither `rsync --exclude` nor
   `ditto --noextattr` prevents it. Unsigned sidecars break the code seal, so
   `seal_bundle` has to purge, sign, then purge again — `codesign`
   re-creates `._CodeResources` itself.
3. **`moduleinfo.json`.** The SDK writes it from a post-build script that an
   incremental Xcode build can skip, leaving a 0-byte file that hides the
   plugin from hosts that read `moduleinfo`. Regenerate it when missing or
   empty.

**Why it lands.** These are install-correctness bugs, all of them silent
(the plugin appears installed and does nothing), and the fixes are additive
— upstream's default path keeps working. #1 is the strongest of the three
because "the AU never registers" is an expensive thing to debug.

### `591ad14` — DROPPED, fork-only (verified upstream 2026-11-20)

**Do not file this.** Verified against `chab/oxo_synth2` @ `2b2c5e2`: upstream's
`PatchLibrary::Json()` emits only

```json
{"root":…,"banks":[{"name":…,"source":…,"readOnly":…,"slots":[128 names]}]}
```

— **no `favs` key, no tags, no colours.** That whole payload is a *fork*
feature (`87be25a`, `1c114d4`, `328b…`), so the `[Bool]`-vs-numbers mismatch
was introduced by the fork and cannot occur upstream. There is nothing for the
maintainer to fix.

Checked and also fine upstream: `JsonString` escapes `"`, `\` and control
characters and runs `Utf8Clean` on every string, and bank names go through
`Utf8Clean(LegacyToUtf8(…), '_')`, so the payload cannot be malformed. The
`try? … else { return }` swallow the entry describes is real (fork
`SynthModel.swift:456`) but stays unreachable without the fork's typed fields —
not worth an issue on its own.

**Keep the lesson for the fork:** the fork's own JSON contract test and the
`libraryError` surface are what stop this recurring; see AGENTS.md.

<details><summary>Original (wrong) entry, kept for history</summary>
 The engine emitted each bank's
favourites as `"favs":[1,0,…]` — numbers — while the Swift model declared
that key `[Bool]`. A type mismatch is a hard error for the **whole** JSON
document, not just that key, so `JSONDecoder` threw. `loadLibrary()` then
returned through `try? … else { return }`, so nothing was reported. Symptom:
the browser showed "No banks" over a library that was on disk and correctly
scanned.

**Fix shape, both sides on purpose.** The engine emits real booleans with a
test pinning the encoded shape; Swift accepts `Bool`, `0`/`1` and a missing
key so an older payload still loads; a decode error now records
`libraryError` and is flashed, and the empty state shows the reason instead
of a cheerful "No banks".

**Note on why it survived so long:** the snapshot tool's mock JSON always
emitted booleans, so rendering tests never reproduced it. Worth saying in the
issue — it explains why the bug is real and why a mock-based test could not
have caught it.

**Why it lands.** The `try?`-swaps-a-bug-for-a-mystery pattern and the typed
payload are both in scope, and the guard is small. If the maintainer prefers
less, offer the two-line part alone (tolerate `0`/`1`, report the error) and
leave the encoder tidy-up as a follow-up.

</details>

### `98f6138` — DROPPED, upstream already does this (verified 2026-11-20)

**Do not file this.** Upstream `2b2c5e2` already has the whole apparatus the
entry says is missing: `StartRescan` / `PollRescan` / `Scanning()`,
`PatchNameCache` (path + size + mtime), the `generation_` UI-thread-wins
guard, and "Loading…" in the browser. Measured on a synthetic 150-bank ×
128-slot library (19,200 patches): cold 2210 ms, warm 112 ms, 85 ms, and
`Import()` → synchronous `Rescan()` at **57 ms** warm. A cold first scan is
the only slow case, and it already shows "Loading…".

The sole real gap is that the list is published once at the end instead of
streaming — and a publish sink plus a progress counter is new surface area,
which the acceptance filter excludes. There is no defect for the maintainer to
fix, only a feature to want.

<details><summary>Original entry, kept for history</summary>

#### `98f6138` — a big library's browser is blank, then full

`EngineCore/PatchLibrary.hpp` (+122), `SynthModel.swift` (+23), the bridge,
the library view, tests.

**Root cause.** `StartRescan` built a private `BackgroundScan` and did
`scan_ = std::move(s)` only when the whole scan finished, so the browser had
two states — nothing, then everything — and on a big library the first one
lasted seconds with no indication anything was happening.

**Fix shape.** Clear the list up front; give the scan a publish sink
(`PatchLibrary::SetPublishSink`) so each finished bank is handed to the
worker's queue; `PollRescan` drains on the UI thread at the editor's 30 Hz
poll. Banks publish in scan order, so a partial list is always a valid
prefix; a UI-thread mutation still wins through the existing `generation_`
guard. A `libraryScanProgress` hook (banks streamed / their patches / banks
expected) drives a header "N/M banks - P patches", and the on-screen bank is
kept by **id** across a partial list.

**Why it lands.** It is a responsiveness defect in code that already has a
background thread, background scan adoption and a generation guard — the
fix threads a sink through machinery that exists rather than adding a
subsystem. Offer the sink + progress numbers even to a maintainer who wants
nothing else; the header wording is the only cosmetic part.

</details>

### `d80194b` — import reports nothing at all (SHIPPED: #26 → `e1c4341`)

`EngineCore/PatchLibrary.hpp` (+61), `SynthModel.swift` (+87), plus the
library view, hooks, harness and snapshot updates.

**Root cause.** `ImportItems` returned only the folders it created, and the
editor flashed a bare count. Three different outcomes therefore looked
identical from the user's seat — it worked, the target bank was full (a
refusal), or the picked items were not importable — which is what makes this
a defect rather than a wish for nicer messages.

**Fix shape.** `ImportResult` carries folders created, patches written per
folder, and the per-item refusals with reasons; the payload gains
`patches=N` and `!<path>: <reason>` lines while staying backward compatible
(the Swift side still accepts a bare folder list from an older host); the
outcome shows for 5 s in the header — not the LCD, which is behind an open
browser — and an active filter is cleared so the new bank is visible.

**Why it lands.** Same class as `591ad14`: a silent failure in the library
path, fixed by reporting instead of guessing.

**Carry-along.** `0f3801e` documents the payload typing and the import
destination in `AGENTS.md`; include it with the code change.

## Debatable

### `7304dad` — the editor scales geometrically, so text stays crisp

`Shared/` ~370 lines. Upstream scales the whole panel with
`.scaleEffect(scale, anchor: .topLeading)` (`SynthPanelView.swift:109`),
which rasterises the drawn panel and softens every label at non-100 % UI
sizes. The fork instead lays the panel out at the scaled metrics, so text is
rendered at its final size.

**Verdict.** It is a genuine rendering defect — the maintainer's own
"faithful clone for modern computers" goal includes the readout being legible
at the sizes his menu offers — but a 370-line SwiftUI restructure is a large
thing to accept from a stranger, and it collides with the RENDER COST rules
in `AGENTS.md` (layer counts) that he has documented carefully.

**How to offer it.** As an issue with a screenshot pair at a non-100 % size
and an explanation of why `.scaleEffect` cannot be made crisp, **not** as a
PR. Let him decide the shape. Expect the answer to be "yes, the defect is
real, but I'll do it my way" — which is still a win, and costs one screenshot.

## Features — fork only

Do not propose these as fixes; the rejected PR #8 settled the question.
Their value here is the opposite direction: they are what makes the fork a
fork, and the inventory should list them so an issue about a defect is not
confused with a request to take the feature.

| Commits | Feature |
|---|---|
| `87be25a`, `1c114d4`, `ebbae61`, `253ceba`, `047026b`, `6dcd39b` | Patch categories, favourites, tags, type/star filtering |
| `327b23e` | Patch colours — **negotiable**, the maintainer said Synth1 had them |
| `2d88776` | Random patch selection (borrowed from Synth1 Librarian) |
| `16edbba` | Duplicate finder |
| `77d8875` | Hide filtered patches, all-patches view |
| `3310a6e` | AGENTS.md note on the Canvas widget vocabulary |

`3310a6e` is documentation of the geometric-scaling work; treat it as part of
`7304dad`, not a separate offer.

## Superseded hashes

`contribute/patch-search` carries earlier versions of two of the welcome
fixes. The predecessor of `95b70a0` is `b261ff5`; the predecessor of
`7304dad` is `14ed4e7`. Do not cite them — they are against an older
`upstream/master` and will not apply cleanly.
