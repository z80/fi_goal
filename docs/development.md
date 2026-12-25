# Development notes

FI Goal is made with Godot 4.8. Run the commands below in the project folder. How to use it is described in the [user guide](manual/README.md). The design is in [design.md](../design.md).

Run it from the editor, or export it with the presets "Windows" and "Android".
The app is portable: it keeps everything in the folder `data` next to the program and writes nothing to AppData.
Started from the editor it uses `data` in the project folder, which git ignores. On Android it uses the app's private folder.
Move the whole folder to move the app. Do not run two copies of it: the second copy would act as the same device.

## Tests

Replace `godot` with the path of the console executable and `<folder>` with any empty folder, so that your own data stays untouched.

```text
godot --headless --import --path .
godot --headless --path . --script res://tests/check_scripts.gd -- --data-dir <folder>
godot --headless --path . --script res://tests/run_tests.gd -- --data-dir <folder>
godot --path . res://tests/ui_run.tscn -- --data-dir <folder> --pictures <folder>
python tests/sync_test.py godot
```

`ui_run` expects imported data: first run `godot --headless --path . -- --data-dir <folder> --import-file <file>`.

## Pictures of the user guide

They show a made-up family. Take them again after changing a screen:

```text
godot --headless --path . -- --data-dir <folder> --import-file tests/sample_family.json
godot --path . res://tests/manual_pictures.tscn -- --data-dir <folder> --pictures docs/manual/images
```

## Android

Needs OpenJDK 17, the Android SDK and a keystore, set in Editor Settings > Export > Android.
Keep the release keystore safe: updates only install when they are signed with the same key.
