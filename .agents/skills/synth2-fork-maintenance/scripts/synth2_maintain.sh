#!/usr/bin/env bash
# Synth2 fork maintenance: sync, build + install, changelog.
# Run from anywhere; it locates the repo root itself.
set -euo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
usage: synth2_maintain.sh <command> [options]

commands:
  sync        fetch upstream + fork, merge upstream into the current branch,
              then advance fork master forward to it (master is a superset,
              never rewound to upstream). Stops on a conflict and lists
              the files, changing nothing
  build       ./build_vst3.sh (builds AND installs), then verify
  changelog   regenerate CHANGELOG.md from git history
  all         sync, then build, then changelog

options:
  --global    build: install the VST3 into /Library/Audio/Plug-Ins/VST3 and the
              AU into ~/Library/Audio/Plug-Ins/Components (this machine's layout:
              the global VST3 folder is an exFAT symlink and the component
              registrar ignores AUs living on that volume)
  --no-install  build: compile only, nothing copied to ~/Library
  --no-verify   build: skip the validator / auval / test run
  --skip-tests  build: skip the engine test suite only
  --dry-run     sync: show what would be merged, change nothing
  -h, --help  this text

Every command is idempotent. Nothing force-pushes or deletes a branch.
EOF
}

die() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "==> $*"; }

# ---------------------------------------------------------------- repo lookup
# The repo root is the nearest ancestor holding Identity.xcconfig: that file is
# the single source of identity and version, and it exists only at the root.
find_repo_root() {
  local d="$PWD"
  while [[ "$d" != "/" ]]; do
    [[ -f "$d/Identity.xcconfig" ]] && { echo "$d"; return 0; }
    d="$(dirname "$d")"
  done
  return 1
}

REPO="$(find_repo_root)" || die "not inside the Synth2 repo (no Identity.xcconfig above $PWD)"
cd "$REPO"

# ------------------------------------------------------------- identity parse
# Identity.xcconfig holds identity + version; the gitignored
# Identity.local.xcconfig overrides any key (a fork renames everything, and
# hardcoding a name here would silently install the wrong bundle).
ident() {
  local key="$1" f v=""
  for f in Identity.xcconfig Identity.local.xcconfig; do
    [[ -f "$f" ]] || continue
    local line
    line="$(grep -E "^[[:space:]]*${key}[[:space:]]*=" "$f" 2>/dev/null | tail -1 || true)"
    [[ -n "$line" ]] || continue
    v="${line#*=}"
    # `//` starts a comment in xcconfig; values never contain it.
    v="${v%%//*}"
    v="$(printf '%s' "$v" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  done
  printf '%s' "$v"
}

PRODUCT="$(ident OXO_PRODUCT_NAME)"
AU_SUBTYPE="$(ident OXO_AU_SUBTYPE)"
AU_MANUFACTURER="$(ident OXO_AU_MANUFACTURER)"
MARKETING_VERSION="$(ident MARKETING_VERSION)"
BUILD_NUMBER="$(ident CURRENT_PROJECT_VERSION)"
[[ -n "$PRODUCT" ]] || die "OXO_PRODUCT_NAME missing from Identity.xcconfig"
# The bundle name drops spaces: "Oxo Synth2" -> OxoSynth2.vst3
BUNDLE_NAME="${PRODUCT// /}"

# -------------------------------------------------------------------- commands
cmd_sync() {
  local dry=0
  for a in "$@"; do [[ "$a" == --dry-run ]] && dry=1; done

  local cur
  cur="$(git rev-parse --abbrev-ref HEAD)"

  log "Fetching upstream + origin"
  git fetch --prune upstream
  git fetch --prune origin

  # --- fork master = the fork's mainline, NOT an upstream mirror -------------
  # `origin/master` contains the fork's own work on top of upstream (it is a
  # strict superset). It must never be rewound to `upstream/master`: that push
  # is refused by the remote ("tip is behind its remote counterpart") and the
  # refusal is correct — replaying upstream over it would throw the fork's work
  # away. The only safe move is FORWARD, to the merged feature branch, so the
  # advance happens at the END of this subcommand, after the merge succeeds.
  if git merge-base --is-ancestor upstream/master origin/master; then
    log "origin/master contains upstream ($(git rev-list --count upstream/master..origin/master) fork commits on top)"
  else
    log "origin/master is behind upstream — it will be advanced with the merge below"
  fi

  # --- current branch absorbs upstream --------------------------------------
  if [[ "$cur" == "master" ]]; then
    log "On master: nothing to merge, master already contains the fork's work"
    return 0
  fi

  if git merge-base --is-ancestor upstream/master HEAD; then
    log "Branch '$cur' already contains upstream ($(git rev-parse --short upstream/master))"
    return 0
  fi

  log "Merging upstream/master into '$cur'"
  if [[ $dry -eq 1 ]]; then
    git --no-pager diff --stat "HEAD...upstream/master" | tail -20
    echo "    [dry-run] would merge $(git rev-parse --short upstream/master) into $cur"
    return 0
  fi

  local before
  before="$(git rev-parse --short HEAD)"
  if git merge --no-edit upstream/master; then
    log "Merged cleanly ($before -> $(git rev-parse --short HEAD))"
  else
    echo
    echo "CONFLICT — nothing is committed. Conflicting files:" >&2
    git --no-pager diff --name-only --diff-filter=U | sed 's/^/    /' >&2
    cat >&2 <<EOF

Resolve them, then finish the merge:
    git add <files> && git commit --no-edit -m "Merge remote-tracking branch 'upstream/master' into $cur"
or abandon it:
    git merge --abort

Then re-run: .agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh sync
EOF
    return 1
  fi

  # --- report what arrived --------------------------------------------------
  local mb
  mb="$(git merge-base "$before" upstream/master)"
  local n
  n="$(git rev-list --count "$mb..upstream/master" 2>/dev/null || echo 0)"
  if [[ "$n" -gt 0 ]]; then
    echo
    log "$n upstream commit(s) arrived:"
    git --no-pager log --oneline --no-merges "$mb..upstream/master" | sed 's/^/    /'
  fi
  echo
  log "Now $(git --no-pager log --oneline -1)"

  # --- advance the fork's mainline FORWARD to the merged branch --------------
  # `master` is not a mirror; it is the fork's mainline and already holds the
  # fork's work, so it moves forward to the branch just merged. Its local ref
  # is usually checked out in the stale main worktree, which is why the REMOTE
  # is updated here; that checkout catches up on its own `git pull`.
  if [[ $dry -eq 0 ]]; then
    local om
    om="$(git rev-parse --short origin/master)"
    if git merge-base --is-ancestor origin/master HEAD; then
      if [[ "$(git rev-parse origin/master)" == "$(git rev-parse HEAD)" ]]; then
        log "origin/master already at this branch"
      else
        log "Advancing origin/master -> $(git rev-parse --short HEAD) (was $om)"
        git push origin HEAD:refs/heads/master \
          || log "could NOT advance origin/master (someone pushed to it) — inspect: git log origin/master"
      fi
    else
      log "origin/master has commits not in this branch — left alone (it is the superset)"
    fi
  else
    log "[dry-run] would advance origin/master to $(git rev-parse --short HEAD)"
  fi

  log "Next: .agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh build"
}

cmd_build() {
  local flags=() verify=1 skip_tests=0
  for a in "$@"; do
    case "$a" in
      --global)     flags+=(--global) ;;
      --no-install) flags+=(--no-install) ;;
      --no-verify)  verify=0 ;;
      --skip-tests) skip_tests=1 ;;
      *) die "unknown build option: $a" ;;
    esac
  done

  [[ -x ./build_vst3.sh ]] || die "build_vst3.sh not executable in $REPO"

  # --global exists only on the fork's build script (it installs the VST3 into
  # /Library and keeps the AU in the user folder, which is what this machine
  # needs). Upstream's script rejects unknown options, so check before passing
  # it through rather than failing halfway.
  local want_global=0 f
  for f in "${flags[@]:-}"; do [[ "$f" == --global ]] && want_global=1; done
  if [[ $want_global -eq 1 ]] && ! grep -q -- '--global' ./build_vst3.sh; then
    die "this checkout's build_vst3.sh has no --global; run without it (user-folder install)"
  fi

  log "Building $PRODUCT $MARKETING_VERSION ($BUILD_NUMBER)${flags[*]:+ [${flags[*]}]}"
  # Pass through; the script prints its own progress and its logs stay on disk.
  ./build_vst3.sh "${flags[@]:-}"

  local installing=1
  for f in "${flags[@]:-}"; do [[ "$f" == --no-install ]] && installing=0; done

  if [[ $verify -eq 1 ]]; then
    verify_build $installing
  fi

  if [[ $skip_tests -eq 0 ]]; then
    log "Engine tests"
    if make -C EngineCoreTests test > /tmp/synth2_tests.log 2>&1; then
      grep -aoE "All .* tests passed|[0-9]+ tests? (passed|OK)|^ok .*" /tmp/synth2_tests.log | tail -3 | sed 's/^/    /' || true
      log "Tests passed"
    else
      echo "FAILED — last lines:" >&2
      tail -30 /tmp/synth2_tests.log >&2
      return 1
    fi
  fi
}

# Verification derives the plugin paths from identity so a fork's bundle (e.g.
# Tuli Synth2 / subtype S2S3) is checked, not the official one.
verify_build() {
  local installing="$1"
  local vst3="$REPO/OxoSynth2VST3/build/VST3/Release/$BUNDLE_NAME.vst3"

  [[ -d "$vst3" ]] || die "built plugin not found at $vst3"

  local validator="$REPO/OxoSynth2VST3/build/bin/Release/validator"
  if [[ -x "$validator" ]]; then
    log "VST3 validator (isolated HOME — keeps your library out of it)"
    local out
    out="$(HOME="$(mktemp -d)" "$validator" "$vst3" 2>&1 || true)"
    local summary
    summary="$(printf '%s\n' "$out" | grep -aiE "tests? passed|[0-9]+/[0-9]+|result|fail" | tail -4)"
    printf '%s\n' "$summary" | sed 's/^/    /'
    if printf '%s\n' "$out" | grep -aqiE "^ *[0-9]+ *failed|failed tests"; then
      printf '%s\n' "$out" | grep -aiE "failed" | head -10 >&2
      return 1
    fi
  else
    log "validator not built — skipping (expected at $validator)"
  fi

  if [[ "$installing" -eq 0 ]]; then
    log "Built only (--no-install): nothing to register with the host"
    return 0
  fi

  # auval resolves AUs by component type/subtype/manufacturer, so a fork's
  # different codes are fine as long as they come from identity.
  if [[ -n "$AU_SUBTYPE" && -n "$AU_MANUFACTURER" ]]; then
    log "AU check: auval -v aumu $AU_SUBTYPE $AU_MANUFACTURER"
    # A freshly installed AU is invisible until the registrar rescans.
    killall -9 AudioComponentRegistrar 2>/dev/null || true
    sleep 1
    if auval -v aumu "$AU_SUBTYPE" "$AU_MANUFACTURER" > /tmp/synth2_auval.log 2>&1; then
      grep -aiE "AU VALIDATION (SUCCEEDED|FAILED)" /tmp/synth2_auval.log | sed 's/^/    /' || true
      log "AU passed"
    else
      echo "auval FAILED — the AU may not be registering. Log tail:" >&2
      tail -25 /tmp/synth2_auval.log >&2
      cat >&2 <<'EOF'

If the component is "not found", it did not register. This machine's global
folder is exFAT, and AudioComponentRegistrar ignores AUs on that volume: the AU
must be installed to ~/Library/Audio/Plug-Ins/Components (which is what
build_vst3.sh --global does). Re-run with --global, or check:
    auval -a | grep -i <subtype>
EOF
      return 1
    fi
  fi
}

cmd_changelog() {
  local gen="$SELF_DIR/changelog.py"
  [[ -f "$gen" ]] || die "changelog.py missing next to this script"
  # changelog.py has no --dry-run; for it "dry" means print instead of write.
  local args=() a
  for a in "$@"; do
    if [[ "$a" == --dry-run ]]; then args+=(--stdout); else args+=("$a"); fi
  done
  python3 "$gen" --repo "$REPO" "${args[@]:-}"
}

# ---------------------------------------------------------------------- main
[[ $# -gt 0 ]] || { usage; exit 2; }
CMD="$1"; shift
case "$CMD" in
  sync)      cmd_sync "$@" ;;
  build)     cmd_build "$@" ;;
  changelog) cmd_changelog "$@" ;;
  all)
    # --dry-run must reach sync (it is the only destructive step) and must stop
    # the chain there: a "dry" run that still merged and installed would be a
    # lie, and has bitten this script before.
    dry=""
    for a in "$@"; do [[ "$a" == --dry-run ]] && dry="--dry-run"; done
    cmd_sync $dry
    [[ -n "$dry" ]] && exit 0
    echo
    # Forward the build-only flags; sync has none.
    build_flags=()
    for a in "$@"; do
      case "$a" in --global|--no-install|--no-verify|--skip-tests) build_flags+=("$a") ;; esac
    done
    cmd_build "${build_flags[@]:-}"
    echo
    cmd_changelog
    ;;
  -h|--help|help) usage ;;
  *) die "unknown command: $CMD (try --help)" ;;
esac
