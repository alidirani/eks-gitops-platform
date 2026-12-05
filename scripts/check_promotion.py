"""Fail if prod runs an image tag that never ran in staging.

For every service in gitops/overlays/prod, each newTag must appear in the current
staging overlay or anywhere in its git history. Run it in CI on pull requests that
touch prod (the checkout needs full history: fetch-depth 0).
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TAG = re.compile(r"^[+\- ]?\s*newTag:\s*['\"]?([^'\"\s#]+)", re.MULTILINE)


def tags(text: str) -> set[str]:
    return set(TAG.findall(text))


def staging_tags(root: Path, service: str) -> set[str]:
    path = Path("gitops/overlays/staging") / service / "kustomization.yaml"
    if not (root / path).exists():
        return set()
    # A repository with no commits yet has no history; only the current file counts.
    history = subprocess.run(
        ["git", "log", "-p", "--format=", "--", str(path)],
        cwd=root,
        capture_output=True,
        text=True,
        check=False,
    ).stdout
    return tags(history) | tags((root / path).read_text())


def main(root: Path = ROOT) -> int:
    problems = []
    for overlay in sorted((root / "gitops/overlays/prod").glob("*/kustomization.yaml")):
        service = overlay.parent.name
        seen = staging_tags(root, service)
        for tag in sorted(tags(overlay.read_text())):
            if tag not in seen:
                problems.append(f"{service}: prod uses {tag}, which never ran in staging")
    for problem in problems:
        print(problem, file=sys.stderr)
    if not problems:
        print("Every prod image tag ran in staging first.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT))
