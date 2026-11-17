import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/dual_pane.dart';

// One StateProvider per list→detail flow that supports dual-pane. Each
// list screen writes to its own provider when a hinge is detected instead of
// pushing a route; the screen reads it back to decide what's open on the right.
final taskPaneProvider  = StateProvider<PaneSelection>((ref) => PaneSelection.none);
final habitPaneProvider = StateProvider<PaneSelection>((ref) => PaneSelection.none);
final notePaneProvider  = StateProvider<PaneSelection>((ref) => PaneSelection.none);
final goalPaneProvider  = StateProvider<PaneSelection>((ref) => PaneSelection.none);
