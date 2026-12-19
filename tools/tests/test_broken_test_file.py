import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path[:0] = [str(ROOT / "tools")]

import check  # noqa: E402


class BrokenTestFile(unittest.TestCase):
    """A test file that does not compile fails the run at once and names the file (#719)."""

    def test_broken_file_fails_fast_with_its_name(self):
        godot = check.find_godot()
        if not godot:
            self.skipTest("Godot not found")
        with tempfile.TemporaryDirectory() as folder:
            Path(folder, "test_broken_on_purpose.gd").write_text(
                "extends RefCounted\nstatic func run(check: Callable) -> void:\n\tvar x: int = \"a\" +\n",
                encoding="utf-8", newline="\n")
            env = dict(os.environ, TEST_DIR=Path(folder).as_posix() + "/")
            started = time.time()
            result = subprocess.run(
                [godot, "--headless", "--path", str(ROOT), "--script", "res://tests/run_tests.gd"],
                capture_output=True, text=True, encoding="utf-8", errors="replace", env=env, timeout=60,
            )
            took = time.time() - started
        self.assertIn("FAIL:", result.stdout)
        self.assertIn("test_broken_on_purpose.gd", result.stdout)
        self.assertIn("TESTS FINISHED failures=1", result.stdout)
        self.assertNotEqual(result.returncode, 0)
        self.assertLess(took, 30)


if __name__ == "__main__":
    unittest.main()
