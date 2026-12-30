"""Turns a request into the plan of one run.

plan.py         reads the inputs of workflow_dispatch from INPUTS, or ci/request.json after a push, resolves every branch to a commit
                and prints the outputs of the job "plan"
plan.py env     prints the plan in PLAN as lines for GITHUB_ENV
"""
import hashlib
import json
import os
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).parent
SYSTEMS = {"linux": {"os": "ubuntu-24.04", "root": "/home/runner/w"}, "windows": {"os": "windows-2022", "root": "D:"}}
OFFICIAL = {"repo": "TelegramMessenger/telegram-macos", "loom_repo": "TelegramMessenger/Loom", "gpui_repo": "TelegramMessenger/gpui"}
# Jobs that share the pictures of all pages, for each system.
PARTS = 8
FORK = os.environ.get("GITHUB_REPOSITORY_OWNER", "KLFzx")
IOS, IOS_BRANCH = "TelegramMessenger/Telegram-iOS", "refs/heads/loom-macos-pin"
# Everything that changes what a build makes.
RECIPE = ("tools.sh", "sources.sh", "gpui.sh", "build.sh")


def resolve(repo, ref):
    if re.fullmatch(r"[0-9a-f]{40}", ref):
        return ref
    address = f"https://github.com/{repo}"
    for name in dict.fromkeys((ref, f"refs/heads/{ref}", f"refs/tags/{ref}")):
        if name.startswith("refs/"):
            found = subprocess.run(["git", "ls-remote", address, name], check=True, capture_output=True, text=True).stdout.split()
            if found:
                return found[0]
    request = urllib.request.Request(f"https://api.github.com/repos/{repo}/commits/{ref}", headers={"Accept": "application/vnd.github.sha", "Authorization": f"Bearer {os.environ['GITHUB_TOKEN']}"})
    try:
        with urllib.request.urlopen(request) as answer:
            return answer.read().decode().strip()
    except OSError as error:
        sys.exit(f"{repo} has no {ref}: {error}")


def make():
    given = json.loads(os.environ.get("INPUTS") or "null") or json.loads((HERE / "request.json").read_text(encoding="utf-8"))
    given = {key: str(value or "").strip() for key, value in given.items()}

    def words(key, pattern):
        found = [word for word in re.split(r"[\s,]+", given.get(key, "")) if word]
        for word in found:
            if not re.fullmatch(pattern, word):
                sys.exit(f"{key}: {word!r} is not allowed")
        return found

    def one(key, pattern):
        found = words(key, pattern)
        if len(found) > 1:
            sys.exit(f"{key} takes one value")
        return found[0] if found else ""

    def source(repo_key, ref_key):
        """A ref alone is looked up in the fork, nothing at all means the official code."""
        repo, ref = one(repo_key, r"[\w.-]+/[\w.-]+"), one(ref_key, r"[\w./-]+")
        if repo and not ref:
            sys.exit(f"{repo_key} needs {ref_key}")
        return (repo or f"{FORK}/{OFFICIAL[repo_key].split('/')[1]}", ref) if ref else None

    app, loom, gpui = source("repo", "ref"), source("loom_repo", "loom_ref"), source("gpui_repo", "gpui_ref")
    if given.get("keep_state", "").lower() not in ("", "true", "false") or (given.get("keep_state", "").lower() == "true" and (loom or gpui)):
        sys.exit("keep_state is true or false, and only for an app with its own Loom and gpui")
    is_base = given.get("keep_state", "").lower() == "true" or not (app or loom or gpui) or (app == (OFFICIAL["repo"], "loom") and not loom and not gpui)
    app = app or (OFFICIAL["repo"], "refs/heads/loom")
    plan = {"repo": app[0], "sha": resolve(*app), "loom_repo": "", "loom_sha": "", "gpui_repo": "", "gpui_sha": ""}
    if loom:
        plan |= {"loom_repo": loom[0], "loom_sha": resolve(*loom)}
    if gpui:
        plan |= {"gpui_repo": gpui[0], "gpui_sha": resolve(*gpui)}
    plan["ios_sha"] = resolve(IOS, one("ios_ref", r"[\w./-]+") or IOS_BRANCH)
    recipe = hashlib.sha256(b"".join((HERE / name).read_bytes() for name in RECIPE)).hexdigest()
    plan["app_key"] = hashlib.sha256(json.dumps([plan["sha"], plan["loom_sha"], plan["gpui_sha"], plan["ios_sha"], recipe]).encode()).hexdigest()[:20]
    plan["keep_state"] = "true" if is_base else "false"
    plan["cold"] = "true" if given.get("cold", "").lower() == "true" else "false"
    plan["open"] = words("open", r"[\w.-]+(@\d+)?")
    plan["steps"] = given.get("steps", "")
    plan["tests"] = words("tests", r"\w+(:[\w./]+)?")
    survey = given.get("survey") or "none"
    if survey not in ("none", "report", "pictures"):
        sys.exit(f"survey: {survey!r} is not none, report or pictures")
    plan["survey"] = survey
    systems = given.get("systems") or "both"
    if systems not in ("both", *SYSTEMS):
        sys.exit(f"systems: {systems!r} is not both, linux or windows")
    chosen = [{"system": name, **about} for name, about in SYSTEMS.items() if systems in ("both", name)]
    print(json.dumps(plan, indent=1), file=sys.stderr)
    print("plan=" + json.dumps(plan))
    print("systems=" + json.dumps(chosen))
    print("parts=" + json.dumps([{**system, "part": part + 1, "parts": PARTS} for system in chosen for part in range(PARTS)]))


def environment():
    plan = json.loads(os.environ["PLAN"])
    for key in ("repo", "sha", "loom_repo", "loom_sha", "gpui_repo", "gpui_sha", "ios_sha", "app_key", "keep_state", "cold"):
        print(f"T_{key.upper()}={plan[key]}")
    print(f"T_TESTS={' '.join(plan['tests'])}")


environment() if sys.argv[1:] == ["env"] else make()
