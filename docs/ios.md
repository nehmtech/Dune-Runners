# iOS (prepared, untested)

No Mac or Xcode was available while building this project, so **no iOS build has been produced or tested**. What exists: an `iOS` export preset in `game/export_presets.cfg` and a disabled CI job (`export-ios`, `if: false`) in `.github/workflows/ci.yml`.

## Steps on a Mac
1. Install Xcode, Godot 4.8 and the export templates (Editor -> Manage Export Templates).
2. In `game/export_presets.cfg` (or Project -> Export -> iOS) set `application/app_store_team_id`, bundle id (`org.nehmtech.dunerunners` by default - change to yours), and provisioning profiles.
3. Set `dune/api_base` in `game/project.godot` to your HTTPS backend.
4. `godot --headless --path game --export-release iOS ../build/ios/DuneRunners.ipa` (or export the Xcode project and archive from Xcode).
5. Test on a device: touch controls and safe-area insets (notch / home indicator) are the two things most likely to need tweaking. Record results with the template in `docs/android-test-report.md`.
6. To enable CI: set up a macOS runner, add signing secrets, and remove `if: false` from the job.
