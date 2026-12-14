# Download

You need two things: the **Godot 4.6 editor** and **this project**. Nothing
else needs installing. The game runs from inside the editor for now; there is no
exported build yet.

## 1. Godot 4.6

The standard build, not .NET. The project is built and tested on 4.6-stable.

| System | Download |
| --- | --- |
| Windows (64-bit) | [Godot_v4.6-stable_win64.exe.zip](https://github.com/godotengine/godot/releases/download/4.6-stable/Godot_v4.6-stable_win64.exe.zip) |
| macOS (Intel and Apple silicon) | [Godot_v4.6-stable_macos.universal.zip](https://github.com/godotengine/godot/releases/download/4.6-stable/Godot_v4.6-stable_macos.universal.zip) |
| Linux (x86-64) | [Godot_v4.6-stable_linux.x86_64.zip](https://github.com/godotengine/godot/releases/download/4.6-stable/Godot_v4.6-stable_linux.x86_64.zip) |

Other systems and older versions are on the [Godot 4.6-stable release page](https://github.com/godotengine/godot/releases/tag/4.6-stable).
Godot needs no installer: unzip it and run it.

- **macOS**: if it says the app can't be opened, right-click it and choose
  **Open**, or run `xattr -dr com.apple.quarantine Godot.app`.
- **Linux**: `chmod +x Godot_v4.6-stable_linux.x86_64` if it won't start.

The game uses the Forward+ renderer, so it needs a graphics card with Vulkan
(Windows, Linux), Metal (macOS) or Direct3D 12. Most cards from the last
eight years are fine; very old or basic integrated graphics may not be.

## 2. The project

**[Download the project (zip of the main branch)](https://github.com/voidory/world/archive/refs/heads/main.zip)**

This is always the latest version. Unzip it anywhere. Or, with git:

```bash
git clone https://github.com/voidory/world.git
```

The zip includes folders the game doesn't need: `lookdev/` (art direction
studies), `tools/` (Blender and render scripts), `tests/` and `docs/`. They're
harmless to keep.

## 3. Run it

1. Start Godot. In the project manager, choose **Import**, pick
   `project.godot` in the unzipped folder, then **Import & Edit**.
2. The first time you open the project, Godot imports the models and textures.
   This takes a minute or two.
3. Then do one of these:
   - **The game**: press **F5**. You start in the region near Zijlmonde.
     Walk into the town to the town hall on the Dam and press **E** for
     the town board: commissions, houses to buy and sell, and taste that
     moves year by year. Out on the land, buy and work farmyards and
     travel by barge and cart as your name spreads.
   - **The career alone**: open `scenes/town_board.tscn` (double-click it
     in the FileSystem panel), then press **F6**.
   - **The first island**: `scenes/main.tscn` with **F6**. Walk, dig,
     raise, flatten and build.
   - **Single jobs**: `scenes/prototype.tscn` (furnish a room) or
     `scenes/renovation.tscn` (renovate a house), each with **F6**.

The controls are in the [README](README.md).

## Updating

Download the zip again and replace the folder, or run `git pull` in a clone.
A career in progress is saved outside the project folder, in Godot's user
data, so it survives an update. It may not load if the save format changed.
