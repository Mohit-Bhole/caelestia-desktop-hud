#!/usr/bin/env python3
"""
github_activity.py — Fetch and cache GitHub profile, contribution calendar,
streak, commits, PRs, and issues via `gh api graphql`.
Preserves existing cache automatically when offline.
"""
import json
import os
import subprocess
import sys
import urllib.request
from datetime import datetime, timezone

CACHE_DIR = os.path.expanduser("~/.cache/caelestia")
CACHE_JSON = os.path.join(CACHE_DIR, "github_activity.json")
AVATAR_PNG = os.path.join(CACHE_DIR, "github_avatar.png")

GRAPHQL_QUERY = """
query {
  viewer {
    login
    name
    bio
    avatarUrl(size: 160)
    followers { totalCount }
    following { totalCount }
    repositories(first: 100, ownerAffiliations: OWNER) {
      totalCount
      nodes {
        stargazerCount
      }
    }
    recentRepos: repositories(first: 5, ownerAffiliations: OWNER, orderBy: {field: PUSHED_AT, direction: DESC}) {
      nodes {
        nameWithOwner
        isPrivate
        pushedAt
        defaultBranchRef {
          target {
            ... on Commit {
              history(first: 2) {
                nodes {
                  messageHeadline
                  committedDate
                }
              }
            }
          }
        }
      }
    }
    pullRequests(first: 4, orderBy: {field: UPDATED_AT, direction: DESC}) {
      nodes {
        title
        state
        updatedAt
        repository { nameWithOwner }
      }
    }
    issues(first: 4, orderBy: {field: UPDATED_AT, direction: DESC}) {
      nodes {
        title
        state
        updatedAt
        repository { nameWithOwner }
      }
    }
    contributionsCollection {
      totalCommitContributions
      totalPullRequestContributions
      totalIssueContributions
      restrictedContributionsCount
      contributionCalendar {
        totalContributions
        weeks {
          contributionDays {
            date
            contributionCount
            contributionLevel
          }
        }
      }
    }
  }
}
"""

LEVEL_MAP = {
    "NONE": 0,
    "FIRST_QUARTILE": 1,
    "SECOND_QUARTILE": 2,
    "THIRD_QUARTILE": 3,
    "FOURTH_QUARTILE": 4,
}


def compute_streaks(days: list) -> tuple[int, int]:
    """Compute current and longest streak from ordered contribution days."""
    if not days:
        return 0, 0
    longest = 0
    run = 0
    for d in days:
        if d["count"] > 0:
            run += 1
            if run > longest:
                longest = run
        else:
            run = 0

    # Current streak: allow today to be 0 if yesterday was active
    current = 0
    idx = len(days) - 1
    if idx >= 0 and days[idx]["count"] == 0:
        idx -= 1
    while idx >= 0 and days[idx]["count"] > 0:
        current += 1
        idx -= 1

    return current, longest


def refresh_avatar(url: str):
    if not url:
        return
    try:
        if os.path.isfile(AVATAR_PNG):
            age = datetime.now().timestamp() - os.path.getmtime(AVATAR_PNG)
            if age < 86400:
                return
        tmp = AVATAR_PNG + ".tmp"
        req = urllib.request.Request(url, headers={"User-Agent": "caelestia-github-widget"})
        with urllib.request.urlopen(req, timeout=25) as resp:
            with open(tmp, "wb") as f:
                f.write(resp.read())
        os.replace(tmp, AVATAR_PNG)
    except Exception:
        pass


def fetch_and_cache() -> int:
    os.makedirs(CACHE_DIR, exist_ok=True)
    raw = None
    last_err = None
    for _ in range(2):
        try:
            proc = subprocess.run(
                ["gh", "api", "graphql", "-f", f"query={GRAPHQL_QUERY}"],
                capture_output=True,
                text=True,
                timeout=45,
                check=True,
            )
            raw = json.loads(proc.stdout)
            break
        except Exception as e:
            last_err = e
    if raw is None:
        sys.stderr.write(f"[github_activity] Fetch failed (using cache if available): {last_err}\n")
        return 0 if os.path.isfile(CACHE_JSON) else 1
    v = raw["data"]["viewer"]

    refresh_avatar(v.get("avatarUrl", ""))

    cc = v["contributionsCollection"]
    cal = cc["contributionCalendar"]
    all_weeks = cal.get("weeks", [])

    flat_days = []
    for w in all_weeks:
        for d in w.get("contributionDays", []):
            flat_days.append({
                "date": d["date"],
                "count": d["contributionCount"],
                "level": LEVEL_MAP.get(d["contributionLevel"], 0),
            })

    current_streak, longest_streak = compute_streaks(flat_days)

    # Keep last 16 weeks for compact desktop heatmap
    recent_weeks = []
    for w in all_weeks[-16:]:
        recent_weeks.append([
            {
                "date": d["date"],
                "count": d["contributionCount"],
                "level": LEVEL_MAP.get(d["contributionLevel"], 0),
            }
            for d in w.get("contributionDays", [])
        ])

    # Collect recent commits from recently pushed repos
    commits = []
    for repo in v.get("recentRepos", {}).get("nodes", []):
        rname = repo.get("nameWithOwner", "")
        short_repo = rname.split("/")[-1] if "/" in rname else rname
        target = (repo.get("defaultBranchRef") or {}).get("target") or {}
        for c in (target.get("history") or {}).get("nodes", []):
            commits.append({
                "type": "commit",
                "repo": short_repo,
                "title": c.get("messageHeadline", ""),
                "date": c.get("committedDate", ""),
                "state": "COMMIT",
            })

    prs = []
    for pr in v.get("pullRequests", {}).get("nodes", []):
        rname = (pr.get("repository") or {}).get("nameWithOwner", "")
        short_repo = rname.split("/")[-1] if "/" in rname else rname
        prs.append({
            "type": "pr",
            "repo": short_repo,
            "title": pr.get("title", ""),
            "date": pr.get("updatedAt", ""),
            "state": pr.get("state", "OPEN"),
        })

    issues = []
    for iss in v.get("issues", {}).get("nodes", []):
        rname = (iss.get("repository") or {}).get("nameWithOwner", "")
        short_repo = rname.split("/")[-1] if "/" in rname else rname
        issues.append({
            "type": "issue",
            "repo": short_repo,
            "title": iss.get("title", ""),
            "date": iss.get("updatedAt", ""),
            "state": iss.get("state", "OPEN"),
        })

    activity = sorted(commits + prs + issues, key=lambda x: x.get("date", ""), reverse=True)[:5]
    total_stars = sum(n.get("stargazerCount", 0) for n in v.get("repositories", {}).get("nodes", []))

    payload = {
        "fetched_at": datetime.now(timezone.utc).isoformat(),
        "profile": {
            "login": v.get("login", ""),
            "name": v.get("name") or v.get("login", ""),
            "bio": v.get("bio") or "",
            "avatar_path": AVATAR_PNG if os.path.isfile(AVATAR_PNG) else "",
            "followers": v.get("followers", {}).get("totalCount", 0),
            "following": v.get("following", {}).get("totalCount", 0),
            "repos": v.get("repositories", {}).get("totalCount", 0),
            "stars": total_stars,
        },
        "stats": {
            "total_contributions": cal.get("totalContributions", 0),
            "commits": cc.get("totalCommitContributions", 0),
            "prs": cc.get("totalPullRequestContributions", 0),
            "issues": cc.get("totalIssueContributions", 0),
            "current_streak": current_streak,
            "longest_streak": longest_streak,
        },
        "weeks": recent_weeks,
        "activity": activity,
    }

    tmp_json = CACHE_JSON + ".tmp"
    with open(tmp_json, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2, ensure_ascii=False)
    os.replace(tmp_json, CACHE_JSON)
    return 0


if __name__ == "__main__":
    sys.exit(fetch_and_cache())
