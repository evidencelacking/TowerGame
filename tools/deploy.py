#!/usr/bin/env python3
"""Builds the release and copies it, with install.ps1, to <OneDrive>\\SkyTower\\ (#711).

  python tools/deploy.py

The OneDrive folder comes from the OneDrive environment variable. The folder keeps the newest 3 versioned zips
and a latest.txt naming the newest. On another PC, run install.ps1 from that folder (docs/deploy.md).
"""
import os
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import release  # noqa: E402

KEEP = 3
FOLDER = "SkyTower"
ZIP_NAME = re.compile(r"^SkyTower-(\d+(?:\.\d+)*)-windows\.zip$")


def onedrive_folder(env=None):
    """<OneDrive>/SkyTower from the environment, or None when OneDrive is not set."""
    env = os.environ if env is None else env
    root = env.get("OneDrive", "").strip()
    return Path(root) / FOLDER if root else None


def version_key(name):
    match = ZIP_NAME.match(name)
    return tuple(int(part) for part in match.group(1).split(".")) if match else ()


def publish(archive, install_script, dest, keep=KEEP):
    """Copies the zip and the script into dest, prunes old zips and writes latest.txt. Returns the zips kept."""
    dest.mkdir(parents=True, exist_ok=True)
    target = dest / archive.name
    partial = dest / (archive.name + ".part")
    shutil.copyfile(archive, partial)  # a half-copied zip must never carry the final name
    os.replace(partial, target)
    shutil.copyfile(install_script, dest / install_script.name)
    zips = sorted((p.name for p in dest.iterdir() if ZIP_NAME.match(p.name)), key=version_key, reverse=True)
    for old in zips[keep:]:
        (dest / old).unlink()
    (dest / "latest.txt").write_text(zips[0] + "\n", encoding="ascii")
    return zips[:keep]


def main():
    dest = onedrive_folder()
    if dest is None:
        print("The OneDrive environment variable is not set, so there is nowhere to deploy. "
              "Sign in to OneDrive on this PC and try again.")
        return 1
    if not dest.parent.is_dir():
        print(f"The OneDrive folder {dest.parent} does not exist.")
        return 1
    code = release.main()
    if code != 0:
        return code
    archive = release.ROOT / "build" / f"SkyTower-{release.project_version()}-windows.zip"
    kept = publish(archive, Path(__file__).resolve().parent / "install.ps1", dest)
    print(f"Deployed to {dest}: {', '.join(kept)}, install.ps1, latest.txt")
    return 0


if __name__ == "__main__":
    sys.exit(main())
