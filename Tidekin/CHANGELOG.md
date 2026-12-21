# Tidekin changelog

## Unreleased (1.0.1-dev1)

Fixes
- Fishing: the moving needle was anchored to the message banner instead of the window, so it was drawn far below the track and the game could not be played by sight. It now moves along the track, and the track itself is brighter.
- Saves from older versions, or any save missing a field, no longer crash the Shop and Journal tabs. Missing values are filled in at login and bad values (stats, coat) are repaired.
- Arcade games: running low on energy mid-round no longer locks every move. Energy is only checked when a round starts.
- Cuddles raise joy at most once every 30 seconds, so clicking Pip repeatedly no longer fills the joy bar.
- Warming an egg works once every 20 seconds, so four quick clicks no longer hatch it instantly. Egg timers read as minutes and seconds.

Look
- Pip now stands on the message banner instead of behind it, so the banner no longer covers Pip's legs. Hats and belts scale with Pip.
- The Back and More buttons and the message banner use a cut-out plaque (Plaque.blp) instead of a rectangle cropped from the scenery, which left dark boxes around them.

Under the hood
- Textures are BLP (DXT5 with mipmaps) instead of 32-bit TGA: 29 MB of art is now about 10 MB.
- Modules share the addon namespace instead of five global tables (TideLife, TideGames, TideWorld, TideHome, TideMini).
- Consistent 4-space indentation.
- Offline tests: tests/run.sh (fake WoW API, click fuzzer, save migration and rule checks); tools/render.py draws real screenshots of the addon from tests/shots.lua.
