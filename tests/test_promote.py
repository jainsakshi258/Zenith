import tempfile
import unittest
from pathlib import Path

from scripts.promote import promote


class PromoteTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary_directory.name)
        self.overlay = self.root / "deploy" / "k8s" / "overlays" / "staging"
        self.overlay.mkdir(parents=True)
        (self.overlay / "kustomization.yaml").write_text(
            "images:\n"
            "  - name: checkout\n"
            "    newName: 000000000000.dkr.ecr.us-east-1.amazonaws.com/zenith-checkout\n"
            "    digest: sha256:" + ("0" * 64) + "\n",
            encoding="utf-8",
        )

    def tearDown(self) -> None:
        self.temporary_directory.cleanup()

    def test_promotes_an_immutable_digest(self) -> None:
        image_uri = "123456789012.dkr.ecr.us-east-1.amazonaws.com/zenith-checkout"
        digest = "sha256:" + ("a" * 64)
        path = promote("staging", image_uri, digest, self.root)
        content = path.read_text(encoding="utf-8")
        self.assertIn(f"newName: {image_uri}", content)
        self.assertIn(f"digest: {digest}", content)

    def test_rejects_invalid_digest_without_changing_manifest(self) -> None:
        path = self.overlay / "kustomization.yaml"
        before = path.read_text(encoding="utf-8")
        with self.assertRaises(SystemExit):
            promote(
                "staging",
                "123456789012.dkr.ecr.us-east-1.amazonaws.com/zenith-checkout",
                "latest",
                self.root,
            )
        self.assertEqual(path.read_text(encoding="utf-8"), before)
