"""Tests for scripts/bump-image.sh and scripts/check_promotion.py, on throwaway git repos."""

from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import check_promotion  # noqa: E402

OVERLAY = """apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ../../../base/{service}
# a comment that must survive the bump
images:
  - name: ghcr.io/acme/{service}
    newTag: {tag}
"""


def git(repo: Path, *args: str) -> None:
    subprocess.run(["git", *args], cwd=repo, check=True, capture_output=True)


class RepoTest(unittest.TestCase):
    def setUp(self) -> None:
        self.repo = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.repo)
        git(self.repo, "init", "-q", "-b", "main")
        git(self.repo, "config", "user.email", "test@example.com")
        git(self.repo, "config", "user.name", "test")
        git(self.repo, "config", "commit.gpgsign", "false")
        (self.repo / "scripts").mkdir()
        shutil.copy(ROOT / "scripts" / "bump-image.sh", self.repo / "scripts" / "bump-image.sh")

    def write(self, environment: str, service: str, tag: str) -> Path:
        path = self.repo / "gitops" / "overlays" / environment / service / "kustomization.yaml"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(OVERLAY.format(service=service, tag=tag))
        return path

    def commit(self, message: str) -> None:
        git(self.repo, "add", "-A")
        git(self.repo, "commit", "-q", "-m", message)


@unittest.skipUnless(shutil.which("yq"), "bump-image.sh needs yq")
class BumpImageTest(RepoTest):
    def bump(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["bash", str(self.repo / "scripts" / "bump-image.sh"), *args],
            capture_output=True,
            text=True,
        )

    def test_sets_the_tag_and_keeps_comments(self) -> None:
        path = self.write("staging", "api", "1.0.0")

        result = self.bump("staging", "api", "1.1.0")

        self.assertEqual(result.returncode, 0, result.stderr)
        text = path.read_text()
        self.assertIn("newTag: 1.1.0", text)
        self.assertIn("# a comment that must survive the bump", text)

    def test_unknown_service_fails(self) -> None:
        self.write("staging", "api", "1.0.0")
        result = self.bump("staging", "nope", "1.1.0")
        self.assertEqual(result.returncode, 1)
        self.assertIn("no overlay", result.stderr)

    def test_invalid_tag_fails(self) -> None:
        path = self.write("staging", "api", "1.0.0")
        result = self.bump("staging", "api", "1.1.0; rm -rf /")
        self.assertEqual(result.returncode, 1)
        self.assertIn("newTag: 1.0.0", path.read_text())

    def test_wrong_argument_count_fails(self) -> None:
        self.assertEqual(self.bump("staging", "api").returncode, 2)


class PromotionTest(RepoTest):
    def test_prod_tag_that_ran_in_staging_passes(self) -> None:
        self.write("staging", "api", "1.0.0")
        self.commit("staging 1.0.0")
        self.write("staging", "api", "1.1.0")
        self.commit("staging 1.1.0")
        self.write("prod", "api", "1.0.0")  # an older staging tag still counts
        self.commit("prod 1.0.0")

        self.assertEqual(check_promotion.main(self.repo), 0)

    def test_prod_tag_never_in_staging_fails(self) -> None:
        self.write("staging", "api", "1.0.0")
        self.write("prod", "api", "2.0.0")
        self.commit("skip staging")

        self.assertEqual(check_promotion.main(self.repo), 1)

    def test_prod_service_without_staging_fails(self) -> None:
        self.write("prod", "web", "1.0.0")
        self.commit("prod only")

        self.assertEqual(check_promotion.main(self.repo), 1)


class RealRepoTest(unittest.TestCase):
    def test_this_repository_passes_the_promotion_check(self) -> None:
        self.assertEqual(check_promotion.main(ROOT), 0)


if __name__ == "__main__":
    unittest.main()
