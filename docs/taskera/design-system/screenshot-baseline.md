# Screenshot Baseline

Harness: `integration_test/screenshots_test.dart` drives the real router to
every `KaalRoutes` path on the Windows embedder (real glass, blur, wallpapers,
variable fonts) and writes `<nn>_<name>.png`.

    flutter test integration_test/screenshots_test.dart -d windows \
      --dart-define=SHOT_DIR=<dir>

Existing baseline: `F:/Projects/taskera_app/screenshots/` (e.g. `10_focus.png`).
Protocol for each change: capture before → implement → capture after with the
same window size, theme (glass, default wallpaper) and seed data → compare
typography, colour, spacing, dimensions, alignment → report deviations.

Limitation: the Windows window renders the 480-wide centred column, not a
390×844 phone; phone/iPad framing needs a device or simulator run.
