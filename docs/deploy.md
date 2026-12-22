# Deploy and install

The game is shared between the owner's PCs through a private OneDrive folder, not GitHub Releases.

## Deploy (the PC that builds)

```powershell
python tools/deploy.py
```

It builds the Windows zip (`tools/release.py`), then copies it and `tools/install.ps1` to
`<OneDrive>\SkyTower\`. The folder comes from the `OneDrive` environment variable; the script
stops with a message if it is not set. The folder keeps the newest 3 zips, and `latest.txt` names
the newest. The version comes from `config/version` in `project.godot`.

## Install or update (any PC)

Wait for OneDrive to finish syncing the `SkyTower` folder, then run:

```powershell
powershell -ExecutionPolicy Bypass -File "$env:OneDrive\SkyTower\install.ps1"
```

This installs the newest zip into `%LOCALAPPDATA%\Programs\SkyTower` and adds a Start-menu
shortcut called SkyTower. Run it again to update. It unpacks to a temporary folder first and swaps it
in only when that worked, so a failed run leaves the old install. Close the game before updating.
Saves and settings are never touched.

## Saves on more than one PC

Settings > Game > Save folder. Set it to `<OneDrive>\SkyTower\Saves` on each PC, and a tower
started on one PC continues on another. Settings and key bindings stay per PC. If the folder is
missing or cannot be written, the game uses its normal save folder and says so there.

Do not play the same save on two PCs at once: OneDrive keeps whichever copy was written last.

## Check a build

`SkyTower.exe --headless --audio-driver Dummy -- --self-check=out.txt --self-check-save=x.sav --self-check-days=1`
loads the save, advances a day and writes the result to `out.txt`. The same save must give the
same hashes in the editor build and the exe. Make a test save with `tools/self_check_save.gd`
(run it as a Godot script, with the output path after `--`).
