---
name: synth2-fork-maintenance
description: Sync the Oxo Synth2 / Synth1 fork with upstream (chab/oxo_synth2), build the VST3 + AUv2 with ./build_vst3.sh, and keep a CHANGELOG.md current. Use this skill whenever the user mentions syncing their fork, pulling upstream updates, "update from upstream", "catch up my fork", merging upstream into a feature branch, or asks to build/rebuild/install the Synth2 plugin, put the VST3 or AUv2 in ~/Library/Audio/Plug-Ins, run build_vst3.sh, or check what changed upstream since they last synced. Also use it for changelog and release-notes requests on this repo ("what's new", "update the changelog", "write release notes").
---

# Synth2 Fork Maintenance

Three jobs, one workflow: **sync** the fork with upstream, **build + install**
the plugin, and **update the changelog**. They're bundled because in practice
they always run together — you sync, you rebuild to prove the merge works, and
you write down what arrived.

Read `references/repo-facts.md` before your first run in a fresh session. It
holds the identity/versioning rules, the install layout for this machine, and
the traps that have actually bitten before (exFAT code seals, the worktree that
owns `master`, the pre-commit hook that always fails). Don't rediscover them.

## The short version

```bash
# everything: sync + build + install + changelog
.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh all

# just one part
.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh sync        # fetch upstream, merge into this branch, advance master to it
.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh build       # ./build_vst3.sh (builds AND installs), then verify
.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh changelog   # regenerate CHANGELOG.md from git history
```

`--dry-run` is honoured by `sync` and `all` and stops the chain at the sync
step, because a run that resolved a merge or installed a bundle is not dry
whatever the rest prints. `changelog --dry-run` prints the file instead of
writing it.

Every subcommand is **idempotent and safe to re-run**. None of them force-push,
rewrite history, or delete a branch without being asked. If a step needs a
decision the script can't make (a merge conflict), it stops and tells you the
exact files so you can resolve them by hand.

## Before you start: figure out what the user actually wants

The user often says one thing and needs the whole chain. "Sync my fork" usually
means *and make sure it still builds*. Ask yourself:

- **Sync** → which branch? The fork's `master` tracks upstream, but the work
  lives on a feature branch. Sync both: merge upstream into the feature
  branch, then advance `master` forward to the branch. Note `master` is NOT
  a mirror of upstream — it is the fork's mainline and already holds the
  fork's work on top of upstream, so it only ever moves forward; rewinding it
  to `upstream/master` would destroy that work (and the remote refuses it).
- **Build** → build *after* the merge, never before. A merge that compiles is
  the only evidence the sync didn't break anything.
- **Install** → only build without installing when the user explicitly says so
  or an installer build is in progress (`--no-install`).

If the user only asked for one, do that one well and mention the others are one
command away. Don't silently expand scope into a 10-minute build if they wanted
to know what changed.

## Sync

```bash
.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh sync
```

What it does, and why in that order:

1. **Fetch both remotes** (`origin` = the fork, `upstream` = `chab/oxo_synth2`).
   Fetch, don't pull — you want to see what arrived before anything moves.
2. **Merge `upstream/master` into the current working branch.** Merge, not
   rebase: the branch is already pushed, and rebasing a pushed branch forces a
   force-push and rewrites every commit the user reviewed. Merge also preserves
   the record of when upstream work landed, which the changelog reads later.
3. **Stop on conflict** and report the conflicting paths. Resolve them by hand,
   then re-run.
4. **Advance the fork's `master` forward to the merged branch.** Only after the
   merge succeeded — `master` must never move backwards. `master` is the fork's
   mainline and a strict **superset** of `upstream/master` (verified:
   `git merge-base --is-ancestor upstream/master origin/master` passes, and
   `git rev-list --count upstream/master..origin/master` was 33 on 2026-11-29),
   not a mirror. So the old move — `git push origin upstream/master:refs/heads/master`
   — is **wrong** and is rejected by the remote ("tip is behind its remote
   counterpart"); that rejection is correct, because replaying upstream over
   `master` would throw the fork's work away. The correct move is forward,
   but the fork's `master` is protected: direct pushes are rejected with
   `GH006: Changes must be made through a pull request`. Push the branch and
   open a PR, assigning yourself:
   `gh pr create --repo tulitheprogrammer/tuli_synth2 --base master --head <branch> --assignee @me ...`,
   then merge the PR. Pass `--assignee @me` on every new PR so its assignee is
   the user, and name the repository explicitly because `gh` can otherwise
   guess `upstream` when both remotes are configured.

One trap: **`master` is usually checked out in a stale main worktree**, so
`git branch -f master` fails ("cannot force update the branch checked out
at …"). Updating the **remote** fork branch is the part that matters — the
fork on GitHub is what other people see and what the next sync builds on — and
that main checkout catches up on its own `git pull`. If the push is rejected,
someone else pushed to `master` and the user has to look before anything moves.

Verify the topology yourself before trusting it, because the docs have been
wrong here before:

```bash
git fetch origin upstream
git merge-base --is-ancestor upstream/master origin/master && echo superset
git rev-list --left-right --count upstream/master...origin/master   # 0 N = in sync
```

After syncing, **tell the user what arrived**. Read the upstream commits that
landed (`git log --oneline <old-mb>..upstream/master`) and summarize them in
the user's language: features, fixes, and any version bump. The changelog step
writes the durable version of this; the chat summary is what they read now.

## Build and install

```bash
.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh build            # user-folder install
.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh build --global   # this machine's layout
```

`build_vst3.sh` (repo root) is the only supported way to build. It resolves the
product name from `Identity.xcconfig` + `Identity.local.xcconfig`, configures
CMake with the Xcode generator, builds Release, and installs into
`~/Library/Audio/Plug-Ins/{VST3,Components}`. With `--global` the VST3 goes to
`/Library/Audio/Plug-Ins/VST3` while the AU stays in the user folder.

`--global` is an **enhancement on the fork's tip, not in upstream's script** —
upstream's `build_vst3.sh` accepts only `--no-install` and exits on anything
else. Check before passing it (`grep -q -- '--global' build_vst3.sh`); the
script does this itself and refuses with a clear message instead of failing
halfway. If the checkout predates the enhancement, either build without
`--global` (user-folder install, which still works for VST3 and AU) or port the
`--global` block over — it is a small, self-contained change (destination split,
AppleDouble purge, `moduleinfo.json` regeneration), not something to reimplement
from scratch.

**Never hardcode a bundle name.** A fork renames everything (`Tuli Synth2`,
`com.oxo.music.synth2-3`, AU subtype `S2S3`), and that fork's local
`Identity.local.xcconfig` is gitignored — the script reads the file, which is
correct for whichever checkout you're in. Reading a name from this document
would be wrong.

Install correctness, and why the script cares:

- rsync uses `--delete`: a removed resource must disappear from the installed
  bundle too, otherwise hosts load a stale factory bank.
- The AU's `Contents/Resources/plugin.vst3` is a **symlink** in the build tree.
  Copied as a symlink it breaks the moment the checkout moves, and it breaks
  the code seal. The script replaces it with a real copy and re-signs adhoc.
- On exFAT volumes (this machine's global folder is one) the driver writes
  `._*` AppleDouble files that break the seal. The script purges them after
  copying and again after signing.

If the build fails, the log is at `$BUILD_DIR.build.log` (and
`$BUILD_DIR.configure.log` for the configure step). Grep the log **after** the
build finishes — never pipe a build through `grep`/`head`, the SIGPIPE kills it.

### Verify, don't assume

A green build is not a working plug-in. After installing:

```bash
# VST3 validator — expect 47/47. Run isolated so the user's library is untouched.
HOME=$(mktemp -d) OxoSynth2VST3/build/bin/Release/validator <installed .vst3>

# AU registration + DSP smoke test
auval -v aumu <OXO_AU_SUBTYPE> <OXO_AU_MANUFACTURER>
```

And check the engine didn't regress, especially after a merge:

```bash
make -C EngineCoreTests test     # expect all 109 tests to pass
```

If `auval` says the component isn't found, the AU didn't register. That is the
exact symptom of installing the AU onto the exFAT volume — `AudioComponentRegistrar`
doesn't scan there. The fix is the `--global` mode's split: VST3 global, AU user.
Run `killall -9 AudioComponentRegistrar` (or reboot) after an AU install before
concluding it failed, then re-check with `auval`.

## Changelog

The repo has **no CHANGELOG.md** — upstream records releases only as
`Version X.Y.Z (build N)` commits that bump `Identity.xcconfig`. The fork
carries additional commits on top. The changelog is therefore *derived* from
git history, not hand-maintained: that is the only way it stays true, and it
means regenerating is always safe.

```bash
.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh changelog             # write CHANGELOG.md
.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh changelog --dry-run   # print it, write nothing
```

`--check` exits non-zero if the file on disk differs from the generated one, so
it works as a drift check in a hook or before a release.

This writes `CHANGELOG.md` at the repo root in Keep-a-Changelog shape:

- One section per release, newest first, headed by the version and build from
  `Identity.xcconfig` as it was at that commit (`## [1.1.7] - 2026-11-12 · build 14`).
- Under each section, the commits that landed **since the previous version
  bump**, grouped into Features / Fixes / Internal by their message prefix and
  keywords. Fork-only commits are listed too, marked as fork work, because the
  user cares about their own changes and upstream's in one place.
- The ranges come from git **ancestry** (`rev-list <bump> ^<previous bump>`),
  never from slicing `git log` by position. This fork interleaves its own
  commits with upstream's in date order, so a positional split silently
  attributes commits to the wrong release — a bug that shipped once. If you
  ever edit that code, keep the ancestry form and check that every commit in
  the log appears exactly once.
- An `## [Unreleased]` section at the top holding every commit since the last
  version bump, so work in progress is visible without inventing a version.

There are **no git tags** in this repo, so there are no compare links — the
heading carries version + build + date instead, which is what actually
distinguishes two releases (`1.1.5 build 9` and `1.1.5 build 10` are different
shipped builds of the same version).

Write entries as **user-facing consequences**, not commit subjects pasted in.
"Browser: filter patches by type and star" is a changelog line; "browser model:
filter, stars, tags" is a commit subject. If a commit's intent isn't clear from
its message, read the diff before writing the line — a changelog that
misdescribes a change is worse than no changelog.

Commit the changelog only if the user asked for a commit, or if it changed as a
side effect of a sync they asked you to complete. Commit messages in this repo
are **subject + body, with no AI attribution trailer** — the repo's own rule
overrides the global default.

## Reporting back

End with three short things, in this order:

1. **What came from upstream** — the version bump and the headline changes,
   linked to the commits.
2. **Build result** — what was built, where it was installed, and whether the
   validator and `auval` are clean.
3. **Anything the user must decide** — a conflict you couldn't resolve, a
   failing test, a branch you left alone.

Keep it tight. The user wants to know their plugin still works and what changed,
not a transcript of the commands.
