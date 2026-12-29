# Platform 6 controls and animation pass

Windows controls: **WASD** moves, **mouse** looks, **E** interacts, **R** recenters, and **Esc** pauses. On a controller, use the left/right sticks, **A**, right-stick press, and **Menu**. Touch uses a move pad, look drag, and a dedicated Interact button.

- Recenter moves smoothly along the shortest camera arc. Move the mouse, drag to look, or use the right stick to take over instantly. With Reduced motion on, recenter stays instant.
- Story shelves support secondary-finger choice taps, and swiping a shelf row scrolls rather than selecting it. Only visible, unclipped choices can be tapped.
- While Rafi's window shot is moving, quick repeated Accept inputs cannot exit the episode. The next narrative choice receives focus once the camera settles. Deliberate navigation remains possible.
- The native test runner now exercises actual viewport-dispatched keyboard, controller events, and touch on the story shelf. Kitchen touch tests send positions in viewport coordinates; standalone player tests install the input actions they depend on. These fixture fixes are distinct from production changes.

## Try the complete campaign build

A portable Windows build can use the official Godot 4.6.3 Windows engine alongside the exported pack. Run the executable next to the same-named PCK (or pass the PCK explicitly with `--main-pack`). It opens the normal game with the campaign and Journey intact. The optional Holding Lightly episode is also accessible from the pause menu without completing the campaign.

The test runner and rendered desktop proof cover automated input. Physical gamepad, real touch hardware, audio-device testing, and release approval are separate gates.
