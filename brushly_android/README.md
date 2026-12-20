# Brushly (Flutter Material 3 App)

Built directly on your exact live template from `https://github.com/madxmohiit-creator/brushly` (Flutter `>=3.47.0`, Dart `^3.14.3`, `material_ui: ^1.1.0`, Gradle `9.5.0`, AGP `9.3.1`, Kotlin `2.4.20`, `com.anshullabs.brushly`).

## Build & Run

```powershell
cd brushly_android
flutter pub get
flutter run -d RZ8NA0XPH7H
```

To build a release APK:

```powershell
flutter build apk --release
```

## Features Included
- **Canvases Library (no folders)**: Search, sort (Recent / Name / Size), multi-select Duplicate & Delete, Rename, Light/Dark Material 3 themes.
- **New Canvas Sheet**: Import Picture from Android Photos, Custom dimensions, Illustration presets, Print presets with 150/300/350 DPI scaling.
- **Direct Android Photos Export**: Native Kotlin `MethodChannel` (`com.brushly.app/gallery`) inside `com.anshullabs.brushly.MainActivity` writes PNG exports straight to `Pictures/Brushly` via `MediaStore`.
- **Full Studio Editor**: Undo/Redo, 15 tools, 30+ procedural brushes + custom brush tuner, Color Wheel / SV square / Hex / RGB / HSB / Alpha / Palette, Layers (reorder, opacity, 16 blend modes, clipping mask, alpha lock, background modes, flip, merge, import), Stabilizer & Fade, Shapes (11 modes) + Smart Shape recognition, Rulers (Straight, Circular, Elliptical, Radial), Symmetry (Mirror, Quad, Kaleidoscope, Perspective, Isometric), Grid & Manga guides, Draggable Reference Window, Selection & Marching Ants, FX Filters, Text Tool, Frame Divider, and Procedural Materials (All / Favorites / History).
