---
name: synth2-upstream-contributions
description: Decide which changes in the Oxo Synth2 fork (tulitheprogrammer/oxo_synth2_revisited) belong upstream at chab/oxo_synth2, and write the issue or pull request that gets them accepted. Use this skill whenever the user asks what they changed versus upstream, what upstream is still missing, which of their fixes the maintainer would take, whether something is fixed upstream yet, or wants an upstream issue / PR / bug report / contribution drafted for Synth2 or Synth1. Trigger it on mentions of chab/oxo_synth2, "upstream", "contributions", "send this upstream", "is this still broken in the released version", "what did I change", fork divergence, or the maintainer's contribution policy — even when the user does not say "upstream" explicitly but is clearly comparing their copy against the released plugin.
---

# Upstream contributions for Oxo Synth2

The fork exists because the user improved a plugin whose author is still
active. Some of those changes are things the author would merge with
thanks; others are features this repo's README explicitly sends to forks.
Telling them apart is the whole job. Getting it wrong is expensive in a
specific way: one rejected PR that ignored the stated policy makes the
next, good PR harder to land.

Read `references/inventory.md` for the per-commit record — every fix with
its root cause, the evidence it still does not exist upstream, and the
verdict. It is the authority on the current list; this file is the method.

## The filter

Quote the repo's own words, because the author decides by them. From
`README.md`, "Contributions to this repository":

- **Welcome:** bug fixes, fidelity fixes (sound / measurement corrections),
  build and packaging fixes, ports, documentation corrections.
- **Not welcome:** new features. The README says they belong in a fork.
- **One exception, offered by the author himself:** PR #8 was closed —
  patch categories, favourites, tags, filtering. He said in that thread
  that patch *colours* were negotiable because Synth1 had them. So a
  feature that restores an original Synth1 behaviour is a different
  argument than a feature that is new; say so if it applies.
- **Open an issue before a PR.** All of the welcome fixes were born as
  one-line or one-block corrections; none needs a design debate. A PR
  whose issue was never opened reads as a fait accompli.
- **Forks must rename.** The licence excludes the name and icons, and
  `Identity.xcconfig` is the single source for every product name. A fix
  that hardcodes "Oxo Synth2" or our bundle id is unusable upstream; a fix
  that reads the identity values is. Check this before offering anything —
  it is the most common reason a good fix cannot be merged as-is.

Two consequences worth internalising:

1. A fix that only matters because this fork renamed things (paths,
   bundle ids, our own defaults) is not a fix upstream. It is fork
   maintenance. Leave it out.
2. A fix that a fork *needs more than upstream* can still be worth
   upstream's time — a build that half-installs is worse for anyone
   changing the identity, which is exactly what every fork does. That
   argument usually has to be made explicitly.

**The filter is field-tested.** #16, #17, #20 and #21 were filed as issues,
turned into PRs #23–#26 and merged into 1.1.8 build 17 within two days —
while a features-laden PR (#8) had been closed earlier. What separated them
was not quality of code but *shape*: each was a defect with a root cause, no
new parameters, no new UI, and no fork identity in the diff. When the author
says he wants a PR, he is confirming there is a defect; what he merges is the
version that touches nothing else.

## Classifying a change

For each commit in the fork, ask in this order:

1. **Would the author's own users notice?** If the symptom needs our
   identity changes, our library folder, or our patches to appear, it is
   fork-only. If a stock upstream user sees it, it is upstream's bug.
2. **Does it change observable behaviour by design, or stop an
   accident?** Distortions, filters, envelopes, LFO laws: behaviour by
   design, fidelity work, welcome when measured against the original.
   A crash, a truncated file, a silent failure, a half-installed plugin:
   accidents, welcome unconditionally.
3. **Does it add surface area?** New parameter targets, new files in the
   library format, new UI the author would have to maintain: feature.
   Verbose diagnostics on an existing operation are not surface area —
   they are the operation doing what it claimed.

`references/inventory.md` has the current verdicts in a table at the top;
do not re-derive them from scratch every time. Re-derive the *evidence*
though, because the author ships releases and a fix may have landed:

```bash
.agents/skills/synth2-upstream-contributions/scripts/inventory.sh --probe
```

It lists the fork's commits upstream does not have (`git cherry`, not
`git log`, so a fix upstream made with a different message still counts as
present) and checks each known fix's marker in both trees. Anything that
reads "already upstream" gets deleted from the offer list — the maintainer
solving his own bug is the best outcome, and reopening it looks like you
never looked.

Watch the divergence line the script prints. If the fork is behind
upstream, a "missing" verdict may just be stale: sync first with the
maintenance skill, then re-run.

## Offering a fix

Write the issue as if the author has ten minutes and no context from this
fork. The structure that lands:

```
Title: <symptom a user would report>, not <file you changed>

What happens now: <the concrete wrong outcome, in user terms>
What should happen: <one sentence>
Why: <the mechanism, short enough to be checkable>
Reproduce: <smallest recipe, on a stock build>
Patch: <link to a branch or commit, rebased on current master>
```

Things that make the difference between merged and ignored:

- **Lead with the symptom.** "AUv2 shows the wrong version in
  AudioComponentRegistrar" gets read; "derive the plist version from
  MARKETING_VERSION" gets skimmed as refactoring.
- **Prove it against a stock build.** The user can usually do this, and it
  is what separates a bug report from a preference. The inventory notes
  record what was verified for each fix; use it.
- **Say why it is not a feature.** One sentence, in the author's terms:
  "the build succeeds but leaves the previous VST3 in place, so the
  installed plugin no longer matches the source."
- **Offer the commit, not a fork.** A branch rebased on current
  `upstream/master`, or the single commit if it stands alone. The user's
  history is organised around features that will not be sent; the author
  should not have to separate the wheat out.
- **Do not bundle.** One issue per fix. A PR carrying six unrelated
  corrections cannot be partially merged, and the weakest one poisons it.
- **Check the identity rule.** If the patch names the product, rewrite it
  to read `Identity.xcconfig` (or the generated identity header) before
  offering. The shipped fixes mostly already do this; a new one may not.

Two cases need a different move rather than a better argument:

- **A real defect with a large, opinionated fix.** The geometric editor
  scaling fix is the standing example: the crisp-text defect is genuine,
  but the change touches the panel's drawing rules that this repo measures
  and documents. Offer the examination, not the patch — an issue with a
  before/after screenshot pair, and let the author choose the shape. If he
  wants it, he will ask, and then the patch is welcome.
- **A fidelity claim without a measurement.** The author tuned this engine
  against the original by ear and by render. "Mine sounds more like
  Synth1" is not going to move him; a null test with numbers is. If the
  user has not measured, the honest offer is the measurement method, not
  a behaviour change.

## Working order

1. `.agents/skills/synth2-upstream-contributions/scripts/inventory.sh --probe` — what is still absent upstream.
2. Read the relevant entries in `references/inventory.md` for the root
   cause and the verification already done.
3. Classify with the filter above; drop anything fork-only.
4. Write one issue per surviving fix, in the shape above.
5. Only after the author has responded to the issue, prepare the branch.
   Rebasing one commit onto current `upstream/master` and confirming
   `./build_vst3.sh` plus `auval` clean is the bar; the maintenance skill
   has the commands. When opening the PR, assign yourself with
   `gh pr create ... --assignee @me` (and pass `--repo chab/oxo_synth2` for
   an upstream PR, since `gh` can guess the wrong remote).
6. Update `references/inventory.md` when a fix lands or gets rejected, so
   the next session does not relitigate it.

## Where the mechanics live

Build, install, sync, and validation commands are in the sibling
`synth2-fork-maintenance` skill
(`.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh sync` /
`build`, `.agents/skills/synth2-fork-maintenance/references/repo-facts.md` for
traps). Do not duplicate them
here; a fix offered upstream must pass the same build and `auval`/validator
checks as any fork change, and that skill owns how.

Notes on this repo that matter when preparing a patch:

- Commit messages: subject plus body, no attribution trailers. An upstream
  PR does not need the fork's changelog conventions.
- `build_vst3.sh` installs as well as builds; `--no-install` builds only.
  Reproducing an install-path bug needs the installing form.
- The AUv2 bundle nests the VST3; a VST3 that failed to install silently
  gives you an AUv2 wrapping a stale plugin. That is the reason several of
  the build fixes exist, and the reason "build succeeded" is not evidence.
