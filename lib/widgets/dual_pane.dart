import 'package:flutter/material.dart';

import '../util/platform_layout.dart';

/// Apple publishes no hinge/fold-detection API for iPhone Duo (confirmed via
/// developer.apple.com/iphone-duo/prepare/) — unfolding it just grows the
/// app's window/view bounds, the same mechanism as iPad multitasking or
/// Stage Manager. So instead of looking for a hinge, this reacts to available
/// width, same idea as the app's existing desktop/mobile breakpoint
/// (`isCenteredLayout`). It only applies on phones/tablets (`isMobile`) — on
/// desktop the app already has its own centered-column convention.
class DualPane {
  // Comfortably below the iPhone Duo's unfolded inner-display width
  // (~626–669pt by third-party measurement; Apple hasn't published an exact
  // figure) and above any phone in portrait, so it also activates on
  // Android tablets/foldables unfolded or rotated wide, which is correct —
  // Apple's own guidance is "respond to available width," not to one device.
  static const double _minWidthForSplit = 600;

  static bool isActive(BuildContext context) =>
      isMobile && MediaQuery.of(context).size.width >= _minWidthForSplit;

  /// Fraction (0.0–1.0) of the width given to the left/list pane when split.
  static const double leftFraction = 0.42;
}

/// What's currently open in a dual-pane flow's right-hand pane: nothing,
/// an existing item by id, or a freshly-created one (no id yet).
class PaneSelection {
  final bool active;
  final String? id;
  const PaneSelection._(this.active, this.id);
  static const none = PaneSelection._(false, null);
  const PaneSelection.item(String id) : this._(true, id);
  const PaneSelection.create() : this._(true, null);
}

/// Shows [left] alone on a normal phone-width screen. Once the available
/// width crosses [DualPane.isActive]'s threshold (iPhone Duo unfolded, a
/// tablet, a foldable rotated wide), splits into [left] and [right] side by
/// side — falling back to [emptyRight] when nothing is selected yet.
class DualPaneLayout extends StatelessWidget {
  final Widget left;
  final Widget? right;
  final WidgetBuilder? emptyRight;
  const DualPaneLayout({super.key, required this.left, this.right, this.emptyRight});

  @override
  Widget build(BuildContext context) {
    if (!DualPane.isActive(context)) return left;
    final leftFlex = (DualPane.leftFraction * 1000).round();
    return Row(
      children: [
        Expanded(flex: leftFlex, child: left),
        const VerticalDivider(width: 1, thickness: 1),
        Expanded(flex: 1000 - leftFlex, child: right ?? emptyRight?.call(context) ?? const SizedBox.shrink()),
      ],
    );
  }
}

/// Simple centered placeholder for an empty right pane.
class DualPaneEmpty extends StatelessWidget {
  final String label;
  final Color color;
  const DualPaneEmpty({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(label, style: TextStyle(fontSize: 13, color: color)),
    );
  }
}
