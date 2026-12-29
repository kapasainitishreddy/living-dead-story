# Lantern Lane

A small street under the apartment, open from the coat by the apartment door or
from the pause menu. It is a repeatable evening beside the campaign, never a
gate in it: the campaign save is not read or written by anything here.

## An evening

| Activity | How it plays | Moments, once an evening |
| --- | --- | --- |
| Cook with Noor | choose a dish, rinse, chop, heat, stir, taste, decide who gets the bowl; Noor can do any part | 3 |
| Walk Biscuit | he follows you to three places to sniff, then home | 3 |
| Shelter | fill the water bowl; be approved of by Pepper or Lid | 1 + 1 |
| Listen | Rafi (work and money), Mira (leaving someone), the conductor (debt and pride): four parts each | 1 |
| Errand | carry one of eight things between two neighbours | 2 |
| Photograph | Mira's spare camera; recognises 16 subjects, keeps the last 12 on this device only | 1 |
| Jo's emergency | clear drains for paper-boat people, or give four lamps their light back | 4 |

Moments are fictional, buy scarves, jackets, things for the apartment, paprika
and small kindnesses, and cannot be bought. Nothing is random, timed, limited or
lost by staying away. An evening ends only when the player goes upstairs.
Weather, visitor, errand, quest and lines are derived from the evening number:
48 arrangements before one repeats.

## Code

`core/lane_model.gd` rules · `core/lane_store.gd` save (`lane_v1.json`, verified
before replacing, with backup) · `core/lane_runtime.gd` panels and flow ·
`world/lane_world.gd` the street · `world/lane_animal.gd` · `audio/lane_foley.gd`
· `data/lane.json` every authored word and price · `art/lane/` shaders.

Tests: `tests/lane_model.gd` (rules, economy, damaged saves) and
`tests/lane_flow.gd` (the real game: walking, collision, every activity, spend,
restart, pause, reduced motion, nine evenings), and `tests/interface_fit.gd`.

## Interface, focus and rendering pass

**Reading.** `ui/ui_scale.gd` enlarges the whole interface when the window is
physically small. At 844x390 the smallest words go from 8 px to 12 px, buttons
from 26-35 px to 48 px. Headings, prompts, notices and panels never share space,
from 800x450 to 1280x720 and at 200% text on a phone; when a phone runs out of
room, walking hints and the sound caption give way first. Held upright, a phone
still has small words and is asked to turn sideways.

**Focus.** Every enabled choice and every setting can be reached with the D-pad
(before, no setting could). Buying keeps your place, Settings returns to the row
it came from, prompts name whichever device was used last.

**Edges without a graphics card.** Multisampling was the one clear hotspot under
software rendering. There, on Medium, `paper_finish.gdshader` smooths edges
instead; real graphics cards and High keep multisampling. Medians at 800x450:

| Lantern Lane | Before | After |
| --- | --- | --- |
| Desktop, llvmpipe | 68 ms | 38 ms |
| Chromium, SwiftShader | 102 ms | 83 ms |

What remains is the street itself with no single costly part. No figure here
says anything about a real graphics card or phone; none was available.

**Resources.** Objects, nodes and resources stay level across repeated evenings.
The exit warnings seen earlier came from capture scripts that quit during a
music crossfade, not from the game.

`tests/interface_fit.gd` covers all of this except frame times and colour.

## Sound and saving in a browser

Measured on the exported ZIP in Chromium by recording what reaches the browser's
audio output and matching it against a native render of each cue. Nobody has
judged it by ear.

- Audio stays suspended until the first key or tap, then the rain starts.
- The run-time WAV cues play correctly as browser samples (match 0.996-1.000),
  so they do not need baking.
- The coin has its own player. It used to replace the purr, shutter or serving
  sound that earned it, in every build.
- Footsteps play but are quiet: peak 0.002, against 0.09-0.14 for other cues.
- The engine repeats looped ambience by restarting it, which left about 20-240 ms of
  silence every 24 seconds on a machine without a graphics card.
- Browser storage is written a little after the game saves: 1.9 s on that
  machine, 5.4 s before the unused web shader cache was turned off. Reloading
  sooner than that loses the latest change.

## References supplied for this milestone

Licences were read from each repository on 2026-12-29. No code was copied and no
plugin installed from any of them.

| Reference | Licence | Decision |
| --- | --- | --- |
| Godot | MIT | engine, unchanged at 4.6.3 |
| Kenney Starter Kit 3D Platformer | MIT | camera and player scripts read; this project's spring-arm, footsteps and turning already go further |
| Kenney Starter Kits City Builder, Racing | MIT | not needed: no building or racing here |
| Jolt Physics | MIT | ships inside Godot 4.6 as an option; one character on flat ground gains nothing from switching |
| Rapier | Apache-2.0 | same |
| Terrain3D, Scatter | MIT | for large terrain; the lane is flat and batches its own leaves and grass |
| Material Maker | MIT | not needed: ground and houses use small original shaders |
| three.js, PixiJS | MIT | other engines; no migration |
| Babylon.js | Apache-2.0 | other engine; no migration |
| gsplat, nerfstudio, InstantMesh | Apache-2.0 | need a GPU and captured or generated input; not used |
| Open3D-ML, TripoSR, TRELLIS | MIT | same |
| mcp-for-blender | GPL-3.0 | not used |
| LibreSprite | GPL-2.0 | not used |
| unity-mcp, godogen, threejs-game-rendering | MIT | not used |
| astra-3d-studio | none found | not usable without a licence |
| Kenney, Quaternius models | CC0 | used, listed in `game/ASSET_LICENSES.md` |
| Poly Haven | not reviewed | photoreal style would not match |
| Mixamo | not reviewed | needs an account; existing original clips kept |
