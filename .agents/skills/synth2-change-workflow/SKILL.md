---
name: synth2-change-workflow
description: Track every change in the Tuli Synth2 fork (tulitheprogrammer/tuli_synth2) through a GitHub issue and pull request. Use whenever making a code, documentation, build, or configuration change in this repo, before pushing commits or opening a PR.
---

# Synth2 change workflow

Every change in this repository starts as a GitHub issue and lands through a
pull request. `master` is protected; never push directly to it.

## Steps

1. **Issue first.** Create an issue with the "Change request" template
   (`.github/ISSUE_TEMPLATE/change.yml`):

   ```bash
   gh issue create --repo tulitheprogrammer/tuli_synth2 --assignee @me ...
   ```

   Title: a short summary (e.g. `fix: ...`). Body: context/problem
   (expected vs actual, reproduction), root cause when known, proposed fix
   (planned changes and affected files), and a verification plan. Record
   the issue number as `#<N>`.

2. **Branch.** Work on `fix/<issue-num>-<short-slug>` (or
   `chore/...` / `feature/...`). Never commit directly to `master`.

3. **Implement and verify.** Run the relevant checks:
   - `make -C EngineCoreTests test`
   - `lat check`
   - builds / snapshots when behaviour or UI changes.

4. **Open the PR.** Link the issue with `Closes #N`,  summarize the change
   and root cause, list the verification commands and results, and include
   an **AI Context / Docs Updated** line. The PR template
   (`.github/PULL_REQUEST_TEMPLATE.md`) is filled in.

   ```bash
   gh pr create --repo tulitheprogrammer/tuli_synth2 --base master \
     --head <branch> --assignee @me ...
   ```

5. **Merge.** Wait for checks to pass, then merge the PR and delete the
   branch. Sync the local default branch. Use a **merge commit**
   (`--merge`) for fork branches that carry upstream history
   (`upstream/master` merges): squashing them flattens upstream commits and
   breaks `upstream/master` ancestry on `master`. Ordinary fix branches may
   be squashed.

6. **Confirm.** Verify the issue closed; if not, close it and add a short
   closing comment with the merged PR link and verification status.

## AI / knowledge files

When a change uncovers a non-obvious gotcha, architectural constraint,
pattern, or debugging insight worth reusing, update the repo's context files
concisely (`AGENTS.md`, `lat.md`, `.agents/skills/...`) — whichever fits.
Do not add trivial noise. If no update is warranted, say so explicitly in
the PR description.

## Skill ownership

- Fork sync, build/install, and changelog mechanics live in
  `synth2-fork-maintenance`.
- Upstream contribution triage lives in `synth2-upstream-contributions`.
- Architecture contracts and measured engine facts live in `AGENTS.md`.
