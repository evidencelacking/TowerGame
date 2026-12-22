"""The deploy script (#711): folder from the environment, keeping 3 zips, latest.txt. Only temp folders are written."""
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import deploy  # noqa: E402
import release  # noqa: E402


class DeployTests(unittest.TestCase):
    def test_folder_comes_from_the_environment(self):
        self.assertIsNone(deploy.onedrive_folder({}))
        self.assertEqual(deploy.onedrive_folder({"OneDrive": "X:/Cloud"}), Path("X:/Cloud") / "SkyTower")

    def test_publish_keeps_three_and_names_the_newest(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            script = tmp / "install.ps1"
            script.write_text("x")
            dest = tmp / "SkyTower"
            for version in ["0.9.0", "0.9.1", "0.9.2", "0.9.10", "0.10.0"]:
                archive = tmp / f"SkyTower-{version}-windows.zip"
                archive.write_bytes(b"zip")
                deploy.publish(archive, script, dest)
            names = sorted(p.name for p in dest.iterdir())
            self.assertEqual(names, ["SkyTower-0.10.0-windows.zip", "SkyTower-0.9.10-windows.zip",
                                     "SkyTower-0.9.2-windows.zip", "install.ps1", "latest.txt"])
            self.assertEqual((dest / "latest.txt").read_text().strip(), "SkyTower-0.10.0-windows.zip")

    def test_preset_gets_the_project_version(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / "export_presets.cfg"
            cfg.write_text('application/file_version=""\napplication/product_version=""\n')
            self.assertEqual(release.sync_preset_version("0.9.0", cfg), "0.9.0.0")
            text = cfg.read_text()
            self.assertIn('application/file_version="0.9.0.0"', text)
            self.assertIn('application/product_version="0.9.0.0"', text)


if __name__ == "__main__":
    unittest.main()
