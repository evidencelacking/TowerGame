import sys
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path[:0] = [str(ROOT / "tools")]

import check  # noqa: E402


class Shards(unittest.TestCase):
    """CI's parallel jobs (#571): each job runs one shard of the Godot test files."""

    def test_bad_shards_are_refused(self):
        for bad in ("0/3", "4/3", "1", "a/b", "1/0", "-1/3", "1/3/1"):
            problems = check.full(bad)
            self.assertEqual(len(problems), 1, bad)
            self.assertIn("Bad shard", problems[0])

    def test_later_shards_run_only_game_tests(self):
        with mock.patch.object(check, "run_game_tests", return_value=[]) as game, \
                mock.patch.object(check, "run_tool_tests") as tools:
            self.assertEqual(check.full("2/3"), [])
            game.assert_called_once_with("2/3")
            tools.assert_not_called()

    def test_first_shard_also_runs_the_other_checks(self):
        with mock.patch.object(check, "run_game_tests", return_value=[]) as game, \
                mock.patch.object(check, "run_ui_tests", return_value=[]), \
                mock.patch.object(check, "run_tool_tests", return_value=[]) as tools, \
                mock.patch.object(check, "lint_simulation", return_value=[]), \
                mock.patch.object(check, "clean_room_problems", return_value=[]), \
                mock.patch.object(check, "hooks_active", return_value=True):
            self.assertEqual(check.full("1/3"), [])
            game.assert_called_once_with("1/3")
            tools.assert_called_once()


if __name__ == "__main__":
    unittest.main()
