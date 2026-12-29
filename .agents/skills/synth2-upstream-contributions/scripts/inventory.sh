#!/usr/bin/env bash
# Inventory a fork's commits against upstream/chab/oxo_synth2.
#
#   scripts/inventory.sh [--fork <branch>] [--upstream <ref>] [--probe]
#
# Defaults: fork = the branch checked out here, upstream = upstream/master.
# Without --probe it prints the commit table. With --probe it also checks each
# known fix's marker in upstream and in the fork, so you can see which fixes
# are still missing upstream.
#
# Exit codes: 0 fine, 2 a ref could not be resolved, 3 fetch failed.

set -uo pipefail

FORK=""
UPSTREAM="upstream/master"
PROBE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --fork) FORK="${2:-}"; shift 2 ;;
    --upstream) UPSTREAM="${2:-}"; shift 2 ;;
    --probe) PROBE=1; shift ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 64 ;;
  esac
done

cd "$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "not in a git repository" >&2; exit 2; }

# Fresh upstream, but a missing remote is not fatal: the caller may be offline
# and already have the ref. Say so instead of failing the whole inventory.
if git remote get-url upstream >/dev/null 2>&1; then
  git fetch --quiet upstream || echo "warning: git fetch upstream failed; using the local ref" >&2
else
  echo "warning: no 'upstream' remote; using the local ref $UPSTREAM as is" >&2
fi

git rev-parse --verify --quiet "$UPSTREAM" >/dev/null || {
  echo "error: cannot resolve upstream ref '$UPSTREAM'" >&2
  echo "hint: git remote add upstream https://github.com/chab/oxo_synth2.git && git fetch upstream" >&2
  exit 2
}

FORK_DEFAULTED=0
if [[ -z "$FORK" ]]; then
  FORK="$(git rev-parse --abbrev-ref HEAD)"
  FORK_DEFAULTED=1
fi
git rev-parse --verify --quiet "$FORK" >/dev/null || {
  echo "error: cannot resolve fork branch '$FORK'" >&2
  exit 2
}

MERGE_BASE="$(git merge-base "$UPSTREAM" "$FORK")"
# --left-right --count A...B prints "<A-only> <B-only>".
read -r UP_ONLY FORK_ONLY <<<"$(git rev-list --left-right --count "$UPSTREAM...$FORK")"

echo "upstream : $UPSTREAM  ($(git log -1 --format='%h %s' "$UPSTREAM"))"
echo "fork     : $FORK  ($(git log -1 --format='%h %s' "$FORK"))"
echo "base     : $MERGE_BASE  ($(git log -1 --format='%h %s' "$MERGE_BASE"))"
echo "divergence: $FORK_ONLY fork commits not upstream, $UP_ONLY upstream commits not in the fork"
if [[ "$UP_ONLY" -gt 0 ]]; then
  echo "note: the fork is behind; run '.agents/skills/synth2-fork-maintenance/scripts/synth2_maintain.sh sync' first,"
  echo "      or a fix listed below may be one the maintainer has already made."
fi
# The checked-out branch is often a scratch / skill / release branch that
# carries none of the fork's work. Reporting "no commits" for it looks like the
# fork has no fixes, so say the default was a guess and name the busy branches.
if [[ "$FORK_DEFAULTED" -eq 1 && "$FORK_ONLY" -eq 0 ]]; then
  echo "WARNING: the checked-out branch '$FORK' carries no commits of its own, so this"
  echo "         inventory is empty by accident, not because there is nothing to send."
  echo "         Pass --fork explicitly. Branches that do carry work:"
  git for-each-ref --format='%(refname:short)' refs/heads/ | while read -r b; do
    n="$(git rev-list --count "$UPSTREAM..$b" 2>/dev/null)"
    [[ "${n:-0}" -gt 0 ]] && printf '           %-45s %s commits\n' "$b" "$n"
  done
  echo
  echo "refusing to print an empty table and 'not found in either' probes for a branch"
  echo "that is simply not the fork's work."
  exit 4
fi
echo

# git cherry answers "is this commit's change already present upstream?" far
# better than reading subjects: a fix may land upstream with a different
# message. '-' = equivalent patch upstream, '+' = genuinely absent.
echo "=== commits only in the fork (oldest first) ==="
echo "    mark  commit   subject"
git log --reverse --no-merges --format='%h%x09%s' "$UPSTREAM..$FORK" | while IFS=$'\t' read -r sha subject; do
  mark="$(git cherry "$UPSTREAM" "$FORK" | awk -v s="$sha" '$2 == s || index($2, s) == 1 { print $1; exit }')"
  printf '    %-5s %-8s %s\n' "${mark:-?}" "$sha" "$subject"
done

echo
echo "=== size of each commit ==="
git log --reverse --no-merges --format='%h' "$UPSTREAM..$FORK" | while read -r sha; do
  printf '    %s %s\n' "$sha" "$(git show --shortstat --format='' "$sha" | tr -s ' ' | sed 's/^ //;s/ file/ file/')"
done

if [[ "$PROBE" -eq 1 ]]; then
  echo
  echo "=== is each known fix still missing upstream? ==="
  echo "    (up = occurrences in upstream, fork = occurrences in the fork)"
  # Some fixes ADD a marker the upstream file lacks, others REMOVE a pattern the
  # upstream file still carries. Third argument after the marker says which:
  # "add" (default) or "drop". A "drop" fix is still missing upstream when
  # upstream still contains the pattern.
  # "skip" = a marker of a change already JUDGED not to belong upstream (a
  # fork-only feature, or a defect the maintainer fixed himself). Its marker is
  # EXPECTED to be absent upstream, so "MISSING upstream" would be the wrong
  # reading and would tempt a future run into re-filing it.
  probe() {
    local label="$1" file="$2" marker="$3" kind="${4:-add}" up fork n_up n_fork verdict
    up="$(git show "$UPSTREAM:$file" 2>/dev/null | grep -c -- "$marker")"
    fork="$(git show "$FORK:$file" 2>/dev/null | grep -c -- "$marker")"
    n_up="${up:-0}"; n_fork="${fork:-0}"
    if [[ "$kind" == "skip" ]]; then
      verdict="judged fork-only / done - do NOT send"
    elif [[ "$kind" == "drop" ]]; then
      # The fix's signature is the pattern's ABSENCE in the fork.
      if [[ "$n_up" -gt 0 && "$n_fork" -eq 0 ]]; then verdict="MISSING upstream"
      elif [[ "$n_up" -eq 0 ]]; then verdict="already upstream - drop it"
      else verdict="unexpected: pattern still in the fork"; fi
    else
      if [[ "$n_up" -eq 0 && "$n_fork" -gt 0 ]]; then verdict="MISSING upstream"
      elif [[ "$n_up" -gt 0 ]]; then verdict="already upstream - drop it"
      else verdict="marker not found in either - check by hand"; fi
    fi
    printf '    %-26s %-42s %3s %5s  %s\n' "$label" "$file:$marker" "$n_up" "$n_fork" "$verdict"
  }
  probe "b7fd7e7 log grep" build_vst3.sh 'grep -a'
  probe "95b70a0 AU version derived" OxoSynth2VST3/CMakeLists.txt 'OXO_AU_VERSION'
  probe "6a1e9eb AU DSP bundle signed" build_vst3.sh 'codesign'
  probe "39aeeb9 moduleinfo guard" build_vst3.sh 'moduleinfo'
  probe "591ad14 library error surfaced" Shared/SynthModel.swift 'libraryError' skip
  probe "98f6138 scan streams" EngineCore/PatchLibrary.hpp 'SetPublishSink' skip
  probe "98f6138 scan progress hook" EditorCore/OxoSynth2Bridge.h 'libraryScanProgress' skip
  probe "d80194b import reports" EngineCore/PatchLibrary.hpp 'ImportPayload'
  probe "7304dad geometric scaling" Shared/SynthPanelView.swift 'scaleEffect' skip

  echo
  echo "A fix that reads 'already upstream - drop it' means the maintainer fixed it"
  echo "himself: delete it from the offer list rather than reopening it."
  echo "'judged fork-only / done - do NOT send' rows carry a marker of a change"
  echo "already ruled out upstream (a fork-only feature). Absence upstream is"
  echo "expected there - never read it as a gap to file."
fi
