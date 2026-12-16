import fnmatch
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path[:0] = [str(ROOT / "tools")]

# Godot's all_resources export keeps only imported resources; plain data files (.txt, .cfg,
# .json, ...) ship only if include_filter matches them. Missing files break the release build only.
RESOURCE_EXTS = {".gd", ".tscn", ".tres", ".res", ".png", ".svg", ".jpg", ".wav", ".ogg", ".mp3",
                 ".ttf", ".otf", ".gdshader", ".import", ".uid", ".godot"}
PATH_RE = re.compile(r'res://([A-Za-z0-9_./-]+\.[A-Za-z0-9]+)')


def include_patterns():
    text = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
    match = re.search(r'^include_filter="([^"]*)"', text, re.M)
    return [p.strip() for p in match.group(1).split(",") if p.strip()] if match else []


def data_paths():
    found = set()
    for folder in ("scripts", "scenes"):
        for path in (ROOT / folder).rglob("*"):
            if path.suffix in (".gd", ".tscn", ".tres"):
                for rel in PATH_RE.findall(path.read_text(encoding="utf-8", errors="replace")):
                    if Path(rel).suffix not in RESOURCE_EXTS:
                        found.add(rel)
    return found


class ExportData(unittest.TestCase):
    def test_runtime_data_files_are_included_in_export(self):
        patterns = include_patterns()
        for rel in sorted(data_paths()):
            self.assertTrue(any(fnmatch.fnmatch(rel, p) for p in patterns),
                            f"res://{rel} is loaded at runtime but not matched by include_filter in export_presets.cfg")

    def test_rescue_fixture_is_covered(self):
        self.assertIn("data/scenarios/rescue.txt", data_paths())


if __name__ == "__main__":
    unittest.main()
