import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path[:0] = [str(ROOT / "tools")]

import play  # noqa: E402
import ui_test  # noqa: E402


def has_pair(cmd, flag, value):
    return any(cmd[i] == flag and cmd[i + 1] == value for i in range(len(cmd) - 1))


class QuietLaunch(unittest.TestCase):
    """Dev and test launches are silent and off-screen (#640); the owner's play.py is unchanged."""

    def test_play_dev_is_silent_and_off_screen(self):
        cmd = play.launch_command("godot", ["--dev"])
        self.assertTrue(has_pair(cmd, "--audio-driver", "Dummy"))
        self.assertIn("--windowed", cmd)
        self.assertTrue(has_pair(cmd, "--position", "-20000,-20000"))
        self.assertNotIn("--fullscreen", cmd)
        self.assertNotIn("--dev", cmd)

    def test_plain_play_is_unchanged(self):
        cmd = play.launch_command("godot", [])
        self.assertEqual(cmd, ["godot", "--path", str(ROOT), "--fullscreen"])

    def test_ui_test_is_always_silent(self):
        for window in (False, True):
            cmd = ui_test.launch_command("godot", window, "o", "s")
            self.assertTrue(has_pair(cmd, "--audio-driver", "Dummy"), window)
        self.assertTrue(has_pair(ui_test.launch_command("godot", True, "o", "s"), "--position", "-20000,-20000"))
        self.assertIn("--headless", ui_test.launch_command("godot", False, "o", "s"))


if __name__ == "__main__":
    unittest.main()
