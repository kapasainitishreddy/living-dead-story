# Platform 6 Android playtest

This is a private debug APK, not a Play Store release. The package ID is
`com.syrava.platform6.playtest` so testing does not touch another app's data.
It uses the landscape Compatibility renderer and includes ARM64 (phone) and
x86-64 (emulator). The game does not require network access.

1. Install the Godot 4.6.3 export templates and configure Android SDK and Java
   paths following the [Godot Android export guide](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_android.html).
2. Import assets, then build to an absolute path in an existing local folder:

   ```sh
   godot --headless --editor --path platform6/game --import
   godot --headless --path platform6/game --export-debug "Android Playtest" /absolute/path/Platform6-Playtest.apk
   ```

3. Verify the APK signature and check that it includes the narrative JSON and
   license notices. Install only onto your chosen test device.

## Phone checks

- Start a new game. Move and look with two fingers, lift both, then interact
  and use the camera recenter control. Movement should stop when released.
- Open Pause → Play Holding Lightly. Choose either response, set down the bag,
  and look out. Verify the camera shot, readable choices and rail/bag audio.
- Force-close and relaunch from the app launcher. Continue the original game.
- At largest text size, scroll Passenger Stories on a completed-campaign save
  and verify that scrolling does not select a row and a deliberate tap does.

This preset is not a production signing, permissions or privacy review. Do
not reuse its debug key or package ID for a store release.
