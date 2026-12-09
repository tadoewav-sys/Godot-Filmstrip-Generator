# Filmstrip Studio

A desktop tool for generating UI sprite sheets. It runs locally with Godot 4.4 or later and uses the same vector artwork for previews and PNG export.

## Run

Open `project.godot` in Godot and press **F5**. From this directory you can also run:

```sh
godot --path .
```

## Make a filmstrip

1. Pick a knob, slider, fader, meter, button, or toggle in the control library.
2. Set the colors, frame width and height, and appearance options. Animated controls accept 2–256 frames. Buttons and toggles have two states.
3. Scrub the preview, select a thumbnail, or play the sequence.
4. Pick a vertical strip, horizontal strip, or compact grid. Choose transparency and frame direction, then select **Export PNG**.

Each cell uses the configured frame dimensions with no gutters. Vertical strips read top to bottom, horizontal strips left to right, and grids row by row starting in the upper-left corner. Unused grid cells are transparent. The footer shows the final sheet dimensions. Exports support up to 32,768 pixels on either axis and 32 mebipixels total.

## Customize layers

Open the **Layers** tab in the inspector. Each control starts with a stack of editable parts. The top of the list draws in front. Select a layer to rename it, hide it, override its color, or change its opacity, scale, position, and rotation. Use the arrows to change draw order or **Add** to insert a circle, rectangle, or line above the selection.

X/Y travel and extra rotation are added over the control's value range, so they also follow reverse frame order. Positive X moves right, positive Y moves down, and positive rotation turns clockwise. Each control keeps its own stack while the app is open. **Restore default layers** resets the selected control.

## Build a standalone executable

If you have the prebuilt Linux bundle, run `build/FilmstripStudio.x86_64` and keep `FilmstripStudio.pck` beside it.

Install the export templates for your Godot version using **Editor → Manage Export Templates**. The project includes Linux and Windows x86-64 presets.

```sh
mkdir -p build
godot --headless --path . --export-release "Linux x86_64" build/FilmstripStudio.x86_64
godot --headless --path . --export-release "Windows x86_64" build/FilmstripStudio.exe
```

Run the resulting executable directly. It contains the application resources.
