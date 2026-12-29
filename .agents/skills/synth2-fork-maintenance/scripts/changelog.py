#!/usr/bin/env python3
"""Generate CHANGELOG.md for the Synth2 repo from git history.

The repo has no hand-written changelog and upstream records releases only as
`Version X.Y.Z (build N)` commits that bump Identity.xcconfig. Deriving the
changelog from history is the only way it stays true, so this can always be
re-run safely.

Grouping rule: a version section spans the commits after one version bump up to
and including the next one. Everything after the last bump is "Unreleased".

Commit subjects are rewritten into user-facing lines, not pasted as-is: the
subject names the subsystem, the changelog line says what the user gets.
"""
from __future__ import annotations

import argparse
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

# --------------------------------------------------------------------- helpers

SEP = "\x1f"
REC = "\x1e"


def git(repo: Path, *args: str) -> str:
    res = subprocess.run(
        ["git", "--no-pager", *args], cwd=repo, capture_output=True, text=True
    )
    if res.returncode != 0:
        raise SystemExit(f"git {' '.join(args)} failed:\n{res.stderr.strip()}")
    return res.stdout


@dataclass
class Commit:
    sha: str
    subject: str
    date: str
    upstream: bool = False  # reachable from upstream/master = not fork-only


# ------------------------------------------------------------- version parsing

VERSION_SUBJECT = re.compile(r"^Version\s+([\d.]+)\s*\(build\s*(\d+)\)", re.I)


def identity_at(repo: Path, sha: str) -> tuple[str, str]:
    """MARKETING_VERSION / CURRENT_PROJECT_VERSION as they were at `sha`."""
    try:
        text = git(repo, "show", f"{sha}:Identity.xcconfig")
    except SystemExit:
        return "", ""
    vals = {}
    for line in text.splitlines():
        line = line.split("//")[0]
        if "=" not in line:
            continue
        k, v = line.split("=", 1)
        vals[k.strip()] = v.strip()
    return vals.get("MARKETING_VERSION", ""), vals.get("CURRENT_PROJECT_VERSION", "")


def is_version_bump(repo: Path, sha: str) -> tuple[bool, str, str]:
    """True when this commit changed Identity.xcconfig's build number."""
    parents = git(repo, "rev-list", "--parents", "-n1", sha).split()[1:]
    if not parents:
        return False, "", ""
    version, build = identity_at(repo, sha)
    prev_version, prev_build = identity_at(repo, parents[0])
    # A bump is a changelog boundary even when only the build number moves;
    # that is how upstream ships successive cuts of one version.
    bumped = bool(build) and (build != prev_build or version != prev_version)
    return bumped, version, build


# -------------------------------------------------------------- classification

INTERNAL = [
    r"\bREADME\b", r"\bAGENTS\.md\b", r"\bdocs?/", r"\.md\b", r"\bdocument",
    r"\bgithub actions?\b", r"\bCI\b", r"\bworkflow", r"\bcmake\b", r"\bmakefile\b",
    r"\bbuild\b", r"\bcompiler?\b", r"\bgcc\b", r"\bclang\b", r"\bmsvc\b",
    r"\brefactor", r"\brename", r"\bmove .* (to|into)\b", r"\bhygiene\b",
    r"\btypo\b", r"\btests?\b", r"\bbench", r"\bprofile\b", r"\btooling\b",
    r"\bprobe", r"\btemporary\b", r"\bsubmodule", r"\bversion [\d.]+\s*\(", 
    r"\bgitignore\b", r"\blicen[cs]e\b", r"\bclean ?up\b", r"\bnote\b",
]

FIXES = [
    r"\bfix(es|ed)?\b", r"\bno longer\b", r"\bnot? (?:longer )?(?:work|show|load|play|sound)",
    r"\bcrash", r"\bbroken\b", r"\bwrong\b", r"\bincorrect", r"\brestore",
    r"\bavoid\b", r"\bprevent", r"\bregression", r"\bleak\b", r"\bstuck\b",
    r"\bdead ?lock", r"\bmismatch", r"\bglitch", r"\bdrop(ped|ping)?\b",
    r"\bsilent(ly)?\b", r"\bignore[ds]?\b", r"\bskip(s|ped)?\b", r"\brather than\b",
    r"\binstead of\b", r"\bstale\b", r"\brace\b", r"\bdouble\b", r"\buser? ?said\b",
]


def classify(subject: str) -> str:
    s = subject.lower()
    # A subject that says "fix"/"no longer" outranks a subsystem keyword: "Fix
    # README typo" is documentation, but "Editor: no longer lags in Logic" is a
    # user-visible fix.
    if re.search(r"\b(fix|crash|bug)\w*\b", s) or re.search(r"\bno longer\b", s):
        if re.search(r"\b(typo|readme|docs?|comment)\b", s):
            return "Internal"
        return "Fixes"
    for pat in INTERNAL:
        if re.search(pat, s, re.I):
            return "Internal"
    for pat in FIXES:
        if re.search(pat, s, re.I):
            return "Fixes"
    return "Features"


SUBSYSTEM = re.compile(r"^([A-Za-z][\w .\-/&]*?):\s+(.*)$")


def readify(subject: str) -> str:
    """Turn a commit subject into a changelog line.

    `Editor: draw knobs in one Canvas each` -> `Editor: draw knobs...`
    (subjects in this repo are already written as imperative sentences, so the
    honest transformation is lowercase the first letter after the subsystem and
    drop trailing noise).
    """
    s = subject.strip().rstrip(".")
    s = re.sub(r"\s*\(#\d+\)\s*$", "", s)
    m = SUBSYSTEM.match(s)
    if m:
        sub, rest = m.group(1), m.group(2).strip()
        # A few commits glue a whole list into one subject ("X: - a - b - c").
        # Split it back so the line reads as a sentence, not a run-on.
        if " - " in rest:
            parts = [p.strip(" -") for p in rest.split(" - ") if p.strip(" -")]
            if parts:
                rest = "; ".join(parts)
        rest = rest[:1].lower() + rest[1:] if rest else rest
        return f"**{sub}**: {rest}"
    return s[:1].lower() + s[1:] if s and s[1:2].islower() else s


# ---------------------------------------------------------------------- driving


def collect(repo: Path, limit: int | None) -> list[Commit]:
    fmt = SEP.join(["%H", "%s", "%ad", "%P"]) + REC
    raw = git(
        repo, "log", "--no-merges", "--date=short", f"--format={fmt}", "HEAD"
    )
    commits: list[Commit] = []
    for rec in raw.split(REC):
        rec = rec.strip("\n")
        if not rec:
            continue
        parts = rec.split(SEP)
        if len(parts) < 3:
            continue
        sha, subject, date = parts[0], parts[1], parts[2]
        commits.append(Commit(sha=sha, subject=subject, date=date))

    upstream = set()
    try:
        upstream = set(
            git(repo, "rev-list", "upstream/master").split()
        )
    except SystemExit:
        pass
    for c in commits:
        c.upstream = c.sha in upstream

    if limit:
        commits = commits[:limit]
    return commits


def build(changelog_commits: list[Commit], repo: Path) -> tuple[list, list]:
    """Return (released_sections, unreleased_commits).

    `changelog_commits` is newest-first, which is the order we want for output
    (newest release at the top).

    A release's section is the set of commits it shipped: everything reachable
    from its own bump but not from the *previous* bump. Slicing the flat log by
    position would be wrong here — this fork interleaves its own commits with
    upstream's, so `git log`'s date order interleaves the two and a positional
    split attributes commits to the wrong release. Ancestry ranges are immune to
    that, and they also keep merge commits out (they live in the map only if the
    log walk kept them, and it skips merges).

    The oldest detected bump took the version to its first number, so whatever
    came before it shipped in that release: its range is open-ended. Leaving it
    empty would drop real commits (the initial import included) from the file
    with no trace.
    """
    by_sha = {c.sha: c for c in changelog_commits}

    bumps: list[tuple[str, str, str]] = []  # (sha, version, build)
    for c in changelog_commits:
        bumped, version, build_no = is_version_bump(repo, c.sha)
        if bumped:
            bumps.append((c.sha, version, build_no))

    if not bumps:
        return [], list(changelog_commits)

    def between(include: str, exclude: str | None) -> list[Commit]:
        args = ["rev-list", include] + ([f"^{exclude}"] if exclude else [])
        # The bump commit itself delimits the range; the release's content is
        # what came before it, so it never appears as a bullet. Merges drop out
        # too, because the log walk that filled `by_sha` skipped them.
        return [
            by_sha[s]
            for s in git(repo, *args).split()
            if s in by_sha and s != include
        ]

    unreleased = between("HEAD", bumps[0][0])

    sections = []
    for n, (sha, version, build_no) in enumerate(bumps):
        previous = bumps[n + 1][0] if n + 1 < len(bumps) else None
        sections.append(
            {
                "version": version,
                "build": build_no,
                "date": by_sha[sha].date if sha in by_sha else "",
                "commits": between(sha, previous),
                "sha": sha,
            }
        )
    return sections, unreleased


KEEP_A_CHANGELOG_HEADER = """# Changelog

All notable changes to this project. Entries are derived from git history:
each section is the set of commits that landed between two
`Version X.Y.Z (build N)` commits, so regenerating this file is always safe.

Commit messages name the subsystem; the lines here say what changed for the
person using the plug-in. Fork-only work is marked **(fork)** — it is not in
the upstream repository.

Versions repeat across builds (upstream ships 1.1.5 build 9, then 1.1.5 build
10), so each heading names both. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); there are no git
tags, so there are no compare links.
"""


def render(sections, unreleased, repo: Path, version: str, build_no: str) -> str:
    out = [KEEP_A_CHANGELOG_HEADER]

    def emit(title: str, commits: list[Commit]) -> None:
        buckets: dict[str, list[str]] = {"Features": [], "Fixes": [], "Internal": []}
        for c in commits:
            buckets[classify(c.subject)].append(
                readify(c.subject) + (" **(fork)**" if not c.upstream else "")
            )
        wrote = False
        for name in ("Features", "Fixes", "Internal"):
            items = buckets[name]
            if not items:
                continue
            if not wrote:
                out.append(f"\n## {title}\n")
                wrote = True
            out.append(f"### {name}\n")
            for it in items:
                out.append(f"- {it}")
            out.append("")
        if not wrote:
            out.append(f"\n## {title}\n")
            out.append("_No changes._\n")

    unreleased_title = (
        f"Unreleased (on top of {version} build {build_no})" if version else "Unreleased"
    )
    emit(unreleased_title, unreleased)

    for s in sections:
        emit(f"[{s['version']}] - {s['date']} · build {s['build']}", s["commits"])

    out.append("\n<!-- generated by synth2-fork-maintenance/scripts/changelog.py -->\n")
    return "\n".join(out).replace("\n\n\n", "\n\n")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--repo", default=".", help="repository root")
    ap.add_argument("--output", default=None, help="write here (default CHANGELOG.md)")
    ap.add_argument(
        "--limit",
        type=int,
        default=None,
        help="only the newest N commits (a debugging aid: sections are then "
        "truncated and must not be written over the real file)",
    )
    ap.add_argument(
        "--stdout", action="store_true", help="print instead of writing the file"
    )
    ap.add_argument(
        "--check",
        action="store_true",
        help="exit 1 if CHANGELOG.md differs from what would be generated",
    )
    args = ap.parse_args()

    repo = Path(args.repo).resolve()
    if not (repo / "Identity.xcconfig").exists():
        raise SystemExit(f"not a Synth2 repo: {repo}")

    version, build_no = identity_at(repo, "HEAD")

    commits = collect(repo, args.limit)
    if not commits:
        print("no commits to describe", file=sys.stderr)
        return 1
    sections, unreleased = build(commits, repo)
    text = render(sections, unreleased, repo, version, build_no)

    if args.stdout:
        sys.stdout.write(text)
        return 0

    if args.limit:
        print(
            "refusing to write a truncated changelog: --limit is for previews "
            "only (use --stdout)",
            file=sys.stderr,
        )
        return 2

    target = Path(args.output) if args.output else repo / "CHANGELOG.md"
    if args.check:
        if not target.exists():
            print(f"{target} is missing", file=sys.stderr)
            return 1
        if target.read_text(encoding="utf-8") != text:
            print(f"{target} is out of date — re-run changelog", file=sys.stderr)
            return 1
        print(f"{target} is up to date")
        return 0

    target.write_text(text, encoding="utf-8")

    n_rel = len(sections)
    n_ur = len(unreleased)
    n_fork = sum(1 for c in commits if not c.upstream)
    print(
        f"wrote {target.name}: {n_rel} release section(s), "
        f"{n_ur} unreleased commit(s), {n_fork} fork-only commit(s)"
    )
    if sections:
        newest = sections[0]
        print(f"newest release: {newest['version']} build {newest['build']} ({newest['date']})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
