# Repo facts and this machine's layout

Read this once per session before acting. Everything here was verified on this
machine; it exists so a run doesn't spend ten minutes rediscovering it.

## Contents

- Remotes and branch topology
- Identity and versioning
- Install layout (and the exFAT trap)
- The worktrees, and the one that owns `master`
- Build traps
- Commit rules
- Measurements worth knowing

## Remotes and branch topology

```
origin    https://github.com/tulitheprogrammer/tuli_synth2.git   (the fork)
upstream  https://github.com/chab/oxo_synth2.git                 (the source)
```

**There is no upstream mirror branch in the fork.** `origin/master` is the
fork's own mainline and a strict **superset** of `upstream/master`: it
contains every upstream commit *plus* the fork's work. Verified 2026-11-29 —
`git merge-base --is-ancestor upstream/master origin/master` passes, and
`git rev-list --count upstream/master..origin/master` = 33. Do not describe
`origin/master` as "normally identical to upstream/master": it has not been
for a long time.

Consequences that actually change what you do:

- **Never** subscribe to the old "push `upstream/master` onto `master`"
  move. `git push origin upstream/master:refs/heads/master` is **rejected**
  ("tip is behind its remote counterpart") precisely because it would throw
  the fork's work away. That rejection is correct behaviour, not a problem
  to work around.
- After a sync, `master` moves **forward to the merged feature branch**:
  `git push origin HEAD:refs/heads/master`. This is what the `sync`
  subcommand's step 2 should do; treat any instruction to force `master`
  back to `upstream/master` as wrong.
- The feature work lives on `origin/<feature-branch>` (recently
  `tulitheprogrammer-literate-invention`, and
  `tulitheprogrammer-upstream-contributions-skill`). Feature branches are
  merged into `master`, never the other way round.
- To see what the fork adds over upstream: `git log --oneline
  upstream/master..origin/master`. To see what is still missing:
  `git log --oneline origin/master..upstream/master` (empty = in sync).

Re-check the topology before trusting this section, because it has been
wrong before:

```bash
git fetch origin upstream
git merge-base --is-ancestor upstream/master origin/master && echo superset
git rev-list --left-right --count upstream/master...origin/master  # 0  N = in sync
```

- `upstream PR #8` (the patch-browser feature, +4042/−305) was **closed, not
  merged** — the maintainer declined it on principle ("that's what forks are
  for") and deferred patch colours with "Maybe later". Do not describe it as
  mergeable or pending. The work lives in the fork only.

## Identity and versioning

`Identity.xcconfig` at the repo root is the single source of truth. A
gitignored `Identity.local.xcconfig` overrides individual keys and **wins**.

Official (upstream) values:

| key | value |
| --- | --- |
| `OXO_PRODUCT_NAME` | `Oxo Synth2` |
| `OXO_BUNDLE_ID` | `com.oxo.music.oxosynth2` |
| `OXO_AU_SUBTYPE` / `OXO_AU_MANUFACTURER` | `OXS2` / `OXOM` |
| `OXO_UPDATE_PRODUCT` | `oxo_synth2` |

Fork override (only in `tulitheprogrammer-literate-invention/Identity.local.xcconfig`):

```ini
OXO_PRODUCT_NAME = Tuli Synth2
OXO_BUNDLE_ID = com.oxo.music.synth2-3
OXO_AU_SUBTYPE = S2S3
OXO_UPDATE_PRODUCT =            # empty = no "Check for updates" menu entry
MARKETING_VERSION = 2.3
CURRENT_PROJECT_VERSION = 1
```

Consequences:

- **Never hardcode a bundle name, folder, or AU identifier.** Parse the two
  xcconfig files. The same script run in two checkouts must produce two
  different bundle names and it does — as long as it reads the file.
- `CURRENT_PROJECT_VERSION` is the build number. Releases in this repo are
  **one commit = one build number = one version line**; there are **no git
  tags**, which is why a changelog cannot emit compare links.
- The bundle name on disk is `OXO_PRODUCT_NAME` with spaces removed:
  `Oxo Synth2` → `OxoSynth2.vst3`, `Tuli Synth2` → `TuliSynth2.vst3`.

## Install layout (and the exFAT trap)

```
/Library/Audio/Plug-Ins/VST3  ->  /Volumes/Mac_Archive/Library/Audio/Plug-Ins/VST3
```

That global folder is a **symlink onto an exFAT external volume**
(`/dev/disk6s2`, mounted `nodev nosuid noowners`). `~/Library/Audio/Plug-Ins/VST3`
exists but is essentially empty.

Two hard consequences:

1. **The VST3 belongs in the global folder** — that's where the user's DAW
   looks, and it's where the existing `OxoSynth2.vst3` / `TuliSynth2.vst3` live.
2. **The AUv2 belongs in the user folder**, `~/Library/Audio/Plug-Ins/Components`.
   `AudioComponentRegistrar` does **not** pick up `.component` bundles that sit
   on the exFAT volume. An AU installed only under `/Library` on this machine is
   silently invisible; `auval` then reports "component not found". This is
   exactly the split `build_vst3.sh --global` implements.

exFAT also writes `._*` AppleDouble files on copy, and `codesign` re-creates
`._CodeResources` after signing. Both break a bundle's code seal. The `--global`
path therefore purges `._*` before **and** after signing. AppleDouble files
cannot be prevented (`rsync --exclude` and `ditto --noextattr` cannot stop
them: they appear on write); they are unsigned and break the seal, so
`seal_bundle` purges, signs and purges again. A missed second purge shows up
as `file added: … ._Info.plist` from `codesign --verify`.

`moduleinfo.json` (in `Contents/Resources/`) is regenerated when it is
missing or 0 bytes: the SDK's post-build step writes it inside the bundle and
an incremental Xcode build can skip that.

## The worktrees, and the one that owns `master`

The main checkout usually holds `master` (use `git worktree list` to see the
current worktrees; the main checkout is the one that owns `master`).

The main checkout is stale and holds `master`, so **`git branch -f master`
fails** ("cannot force update the branch checked out at …") and
`git fetch . upstream/master:master` is refused for the same reason. Updating
the **remote** fork branch sidesteps both: `git push origin HEAD:refs/heads/master`
once the merge branch is current. It does not touch any worktree's checkout, so
no other worktree's uncommitted work is at risk.

Do **not** use `git push origin upstream/master:refs/heads/master` here. That
was the instruction for years and it is wrong now: `master` holds the fork's
own work on top of upstream, so this push is refused ("tip is behind its remote
counterpart"). The refusal is the remote protecting the fork, not an obstacle.
Mirror-upstream is no longer a branch the fork keeps.

The git dir is shared (`git rev-parse --git-common-dir`), and in a worktree
`.git` is a **file**, not a directory. Read hooks from the common dir, not
`./.git/hooks`.

## Build traps

- **`--global` exists only on the fork's `build_vst3.sh`**, which is on
  `origin/tulitheprogrammer-literate-invention`. Upstream's copy accepts only
  `--no-install` and exits with an error on any unknown option. Detect with
  `grep -q -- '--global' build_vst3.sh` and fall back to a user-folder install
  when it is absent. The script already does this check.
- **Never pipe a build through `grep`/`head`.** SIGPIPE kills the build
  mid-flight and the failure looks like a compile error. Let it finish, then
  grep the log.
- Logs land at `$BUILD_DIR.configure.log` and `$BUILD_DIR.build.log`.
- A fresh CMake cache has `SMTG_DISABLE_CODE_SIGNING=OFF` and expects an
  `Apple Development` identity. Without one the post-build `codesign` fails.
  Fix: configure with `-DSMTG_DISABLE_CODE_SIGNING=ON`.
- `third_party/` are submodules; a fresh clone needs `--recursive`.
- The AU's `Contents/Resources/plugin.vst3` is a **symlink** in the build tree.
  Installed as a symlink it breaks the code seal and dies when the checkout
  moves. It must become a real copy and be re-signed adhoc.
- Clearing a host's AU cache: `killall -9 AudioComponentRegistrar`, then
  `auval -v aumu <subtype> <manufacturer>`.

## Commit rules

From `AGENTS.md` (the repo's own rules override global defaults):

- Commit message = **subject + body**, conventional-ish prefixes. **No AI
  attribution trailers.** Do not add the Copilot-App `Co-authored-by:` trailer
  to commits in this repo.
- Every significant step gets its own commit.
- Filter build/test output when reporting; never dump a full log.
- **Assign yourself to every new PR** (`gh pr create ... --assignee @me`);
  `gh pr edit <n> --add-assignee @me` fixes one that was opened without it.
- The fork's `master` is protected, so a direct
  `git push origin HEAD:refs/heads/master` is rejected (`GH006: Changes must
  be made through a pull request`). Push the branch, open a PR against the
  fork, assign yourself, then merge it. Name `--repo
  tulitheprogrammer/tuli_synth2` explicitly or `gh` may choose `upstream`.
- The pre-commit hook runs `lat check` (installed by `ai-stack setup-lat`). In
  these worktrees it exits non-zero with
  `Error: managed Git cache must be outside the project`, so commits need
  `--no-verify`. It is an environment problem, not a content problem — say so
  rather than trying to fix the hook.

## Measurements worth knowing

Don't re-derive these; they cost real time the first time.

- Engine test suite: `make -C EngineCoreTests test` → **109 tests**.
- VST3 validator: `OxoSynth2VST3/build/bin/Release/validator <bundle>` →
  **47/47**. Run it with `HOME=$(mktemp -d)` so the user's library isn't
  touched.
- AU check: `auval -v aumu <OXO_AU_SUBTYPE> <OXO_AU_MANUFACTURER>`.
- Current upstream head, for orientation at time of writing: `2b2c5e2`
  (`1.1.7` build 14). Verify with `git log -1 upstream/master` rather than
  trusting this line.

## Changelog generation gotchas

- Release ranges must come from ancestry (`git rev-list <bump> ^<previous>`).
  `git log` here is date-ordered and interleaves the fork's commits with
  upstream's, so any positional slice misattributes commits. Verified on 198
  commits: ancestry gives 183 attributed, 0 duplicates, 0 orphans.
- `Version 1.1 (build 4)` (`e4a4d8d`) has **no** content commits between it and
  build 3 — a genuinely bump-only release. One `_No changes._` section is
  correct; more than one means the ranges are broken.
- `--limit` truncates the scan, so sections lose commits. It is preview-only;
  the script refuses to write a file when it is set.
