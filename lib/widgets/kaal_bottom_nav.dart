import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'app_shell.dart' show AppBackground;
import '../l10n/app_l10n.dart';
import '../routing/routes.dart';
import '../settings/prefs_provider.dart';
import 'guided_tour.dart' show kFocusVisitedKey, tourRunning;
import '../settings/kaal_settings.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_motion.dart';
import '../theme/kaal_theme.dart';
import '../l10n/now.dart';
import 'tracing_border.dart';

enum KaalTab { focus, tasks, habits, calendar, inbox, notes, search, settings, profile }

// ── Nav icon SVG strings — strokes/fills in white so ColorFilter.srcIn recolors them.

const _svgSearch =
    '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
    '<circle cx="11" cy="11" r="8" stroke="white" stroke-width="1.8" stroke-linecap="round"/>'
    '<path d="M21 21l-4.35-4.35" stroke="white" stroke-width="1.8" stroke-linecap="round"/>'
    '</svg>';

const _svgSettings =
    '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z" stroke="white" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
    '<path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83-2.83l.06-.06A1.65 1.65 0 0 0 4.68 15a1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 2.83-2.83l.06.06A1.65 1.65 0 0 0 9 4.68a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 2.83l-.06.06A1.65 1.65 0 0 0 19.4 9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z" stroke="white" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
    '</svg>';

const _svgProfile =
    '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2" stroke="white" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
    '<circle cx="12" cy="7" r="4" stroke="white" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
    '</svg>';

// Line version of the app icon: list, check, calendar and note tiles.
const _svgTasks =
    '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
    '<rect x="1.5" y="1.5" width="10" height="10" rx="2.8" stroke="white" stroke-width="1.4"/>'
    '<rect x="12.5" y="1.5" width="10" height="10" rx="2.8" stroke="white" stroke-width="1.4"/>'
    '<rect x="1.5" y="12.5" width="10" height="10" rx="2.8" stroke="white" stroke-width="1.4"/>'
    '<rect x="12.5" y="12.5" width="10" height="10" rx="2.8" stroke="white" stroke-width="1.4"/>'
    '<path d="M4.3 4.9h.01M6.4 4.9h2.4M4.3 8.1h.01M6.4 8.1h2.4" stroke="white" stroke-width="1.2" stroke-linecap="round" stroke-linejoin="round"/>'
    '<path d="M15.2 6.7l1.7 1.8 3.1-3.7" stroke="white" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>'
    '<path d="M1.8 16h9.4M4.4 19.2h.01M6.5 19.2h.01M8.6 19.2h.01" stroke="white" stroke-width="1.2" stroke-linecap="round" stroke-linejoin="round"/>'
    '<path d="M15 15.6h4M15 18h1.6M17.6 19.6l2.2-2.2" stroke="white" stroke-width="1.2" stroke-linecap="round" stroke-linejoin="round"/>'
    '</svg>';

const _svgHabits =
    '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z" fill="white"/>'
    '</svg>';

const _svgCalendar =
    '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
    '<rect x="3" y="4" width="18" height="18" rx="2" stroke="white" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
    '<line x1="16" y1="2" x2="16" y2="6" stroke="white" stroke-width="1.8" stroke-linecap="round"/>'
    '<line x1="8" y1="2" x2="8" y2="6" stroke="white" stroke-width="1.8" stroke-linecap="round"/>'
    '<line x1="3" y1="10" x2="21" y2="10" stroke="white" stroke-width="1.8" stroke-linecap="round"/>'
    '</svg>';

const _svgNotes =
    '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z" stroke="white" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
    '<polyline points="14 2 14 8 20 8" stroke="white" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
    '<line x1="8" y1="13" x2="16" y2="13" stroke="white" stroke-width="1.8" stroke-linecap="round"/>'
    '<line x1="8" y1="17" x2="13" y2="17" stroke="white" stroke-width="1.8" stroke-linecap="round"/>'
    '</svg>';

const _svgInbox =
    '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M4 4h16c1.1 0 2 .9 2 2v12c0 1.1-.9 2-2 2H4c-1.1 0-2-.9-2-2V6c0-1.1.9-2 2-2z" stroke="white" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
    '<polyline points="22,6 12,13 2,6" stroke="white" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
    '</svg>';

class KaalBottomNav extends ConsumerStatefulWidget {
  final KaalTab currentTab;
  final ValueChanged<KaalTab>? onTabChanged;

  const KaalBottomNav({
    super.key,
    required this.currentTab,
    this.onTabChanged,
  });

  // Share of the screen width: wide when moving between screens, narrow once
  // the user is working on one.
  static const expandedWidth = 0.90;
  static const compactWidth = 0.76;

  @override
  ConsumerState<KaalBottomNav> createState() => _KaalBottomNavState();

  // Tabs enabled in Settings → Tabs; disabled tabs are removed from the bar.
  static List<KaalTab> unlockedTabs(KaalSettingsState s) => [
        for (final t in KaalTab.values)
          if (t.index <= KaalTab.notes.index && _enabled(s, t)) t,
      ];

  static bool _enabled(KaalSettingsState s, KaalTab tab) => switch (tab) {
        KaalTab.habits   => s.sw('habits'),
        KaalTab.calendar => s.sw('calendar'),
        KaalTab.notes    => s.sw('notes'),
        KaalTab.inbox  => s.sw('inbox'),
        _                => true,
      };

  static String _tabName(KaalTab tab) => switch (tab) {
        KaalTab.habits   => 'Habits',
        KaalTab.calendar => 'Calendar',
        KaalTab.notes    => 'Notes',
        KaalTab.inbox  => 'Inbox',
        _                => '',
      };

}

class _KaalBottomNavState extends ConsumerState<KaalBottomNav> {
  final _pill = GlobalKey();
  bool _expanded = true;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    super.dispose();
  }

  // A touch on the bar expands it; a touch anywhere else is work on the screen.
  void _onPointer(PointerEvent e) {
    if (e is! PointerDownEvent) return;
    final box = _pill.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final onBar = (box.localToGlobal(Offset.zero) & box.size).contains(e.position);
    if (onBar != _expanded) setState(() => _expanded = onBar);
  }

  @override
  void didUpdateWidget(KaalBottomNav old) {
    super.didUpdateWidget(old);
    if (old.currentTab != widget.currentTab) _expanded = true;
  }

  void _showLockedMessage(BuildContext context, KaalTab tab) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
          trfNow("{_tabNametab} is locked. Enable it in Settings → Tabs, or it unlocks automatically in a few days.", {'_tabNametab': KaalBottomNav._tabName(tab)})),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final currentTab = widget.currentTab;
    final colors    = KaalTheme.of(context).colors;
    final settings  = ref.watch(kaalSettingsProvider);
    final showLabels = settings.sw('navLabels');
    final showIcons = settings.sw('navIcons');
    final l = AppL10n.of(context);

    // Focus is reached from the top title bar; other enabled tabs follow Settings.
    // Search, Settings and Profile are reached elsewhere.
    final visibleTabs = KaalTab.values
        .where((tab) => tab != KaalTab.focus &&
            tab.index <= KaalTab.notes.index && KaalBottomNav._enabled(settings, tab))
        .toList();

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2, // six labels share one row
      // The parent leaves 12px each side; the factors are of the full width.
      child: LayoutBuilder(builder: (context, box) => Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1,
      child: AnimatedContainer(
      key: _pill,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      width: math.min(box.maxWidth, (box.maxWidth + 24) *
          (_expanded ? KaalBottomNav.expandedWidth : KaalBottomNav.compactWidth)),
      child: _GlassPill(
      tab: currentTab,
      child: Row(
        children: [
          _FocusHint(key: const ValueKey('focusHint'), currentTab: currentTab,
              showIcon: showIcons, label: showLabels ? l.focus : null),
          for (final tab in visibleTabs)
            _NavItem(
              name: KaalBottomNav._tabName(tab),
              tab: tab,
              isActive: tab == currentTab,
              enabled: KaalBottomNav._enabled(settings, tab),
              showIcon: showIcons,
              label: showLabels ? switch (tab) {
                KaalTab.focus    => l.focus,
                KaalTab.tasks    => l.tasks,
                KaalTab.habits   => l.habits,
                KaalTab.calendar => l.calendar,
                KaalTab.notes    => l.notes,
                KaalTab.inbox    => l.inbox,
                _                   => null,
              } : null,
              colors: colors,
              onTap: () {
                if (KaalBottomNav._enabled(settings, tab)) {
                  widget.onTabChanged?.call(tab);
                } else {
                  _showLockedMessage(context, tab);
                }
              },
            ),
        ],
      ),
    )))));
  }
}

/// Focus lives to the left of Tasks. It is in the bar while on Focus; on leaving,
/// it fades, shrinks and slides off to the left while the other tabs take its
/// place. Someone who has never opened it also sees that once on Tasks.
class _FocusHint extends ConsumerStatefulWidget {
  /// A tab's flex, fine-grained so this one can shrink smoothly.
  static const itemFlex = 1000;
  static bool _played = false;

  final KaalTab currentTab;
  final bool showIcon;
  final String? label;
  const _FocusHint(
      {super.key, required this.currentTab, required this.showIcon, required this.label});

  @override
  ConsumerState<_FocusHint> createState() => _FocusHintState();
}

class _FocusHintState extends ConsumerState<_FocusHint> with SingleTickerProviderStateMixin {
  // 1 is in place, 0 is gone.
  late final _width = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 1400),
      value: _onFocus ? 1 : 0);
  Timer? _timer;

  bool get _onFocus => widget.currentTab == KaalTab.focus;

  @override
  void initState() {
    super.initState();
    final visited = ref.read(sharedPreferencesProvider).getBool(kFocusVisitedKey) ?? false;
    if (!visited && !_FocusHint._played && widget.currentTab == KaalTab.tasks) _wait();
  }

  @override
  void didUpdateWidget(_FocusHint old) {
    super.didUpdateWidget(old);
    if (old.currentTab == widget.currentTab) return;
    _timer?.cancel();
    final still = MediaQuery.disableAnimationsOf(context);
    if (_onFocus) {
      still ? _width.value = 1 : _width.forward();
    } else if (old.currentTab == KaalTab.focus) {
      still ? _width.value = 0 : _width.reverse();
    } else {
      _width.value = 0;
    }
  }

  // Starts only once Tasks is really in view, not under the tour or a page.
  void _wait() {
    _timer = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      final top = GoRouter.maybeOf(context)
          ?.routerDelegate.currentConfiguration.last.matchedLocation;
      if (top != KaalRoutes.tasks || tourRunning) return _wait();
      _FocusHint._played = true;
      _width.value = 1;
      _timer = Timer(const Duration(milliseconds: 1800), () {
        if (!mounted) return;
        MediaQuery.disableAnimationsOf(context) ? _width.value = 0 : _width.reverse();
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _width.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _width,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_width.value);
        if (t == 0) return const SizedBox.shrink();
        return Expanded(
          flex: (t * _FocusHint.itemFlex).round().clamp(1, _FocusHint.itemFlex),
          child: ClipRect(
            child: Opacity(
              opacity: t,
              child: FractionalTranslation(
                translation: Offset(t - 1, 0),
                child: Transform.scale(scale: 0.5 + t / 2, child: child),
              ),
            ),
          ),
        );
      },
      child: Semantics(
        button: true,
        label: widget.label == null ? trNow('Focus') : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            ref.read(sharedPreferencesProvider).setBool(kFocusVisitedKey, true);
            context.go(KaalRoutes.focus);
          },
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (widget.showIcon)
              SizedBox(
                height: 26,
                child: Center(
                  child: SvgPicture.asset('assets/icons/focus_nav.svg', width: 24, height: 24,
                      colorFilter: const ColorFilter.mode(KaalColors.acc, BlendMode.srcIn)),
                ),
              ),
            if (widget.label != null) ...[
              const SizedBox(height: 2),
              Text(_onFocus ? widget.label! : '‹ ${widget.label!}',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: KaalTheme.of(context).fontFamily,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: KaalColors.acc,
                    decoration: TextDecoration.none,
                  )),
            ],
          ]),
        ),
      ),
    );
  }
}

// Floating pill nav bar in "liquid glass": what is behind it is blurred and made
// more vivid, under a sheen and a rim that catches the light. The sheen and rim
// carry the look on the solid Light and Dark backgrounds.
class _GlassPill extends StatelessWidget {
  final Widget child;
  final KaalTab tab;
  final double radius;
  final EdgeInsets padding;
  /// Laid over the blur, under the sheen, where text needs a steadier ground.
  final Color? tint;
  const _GlassPill(
      {required this.tab,
      required this.child,
      this.radius = 28,
      this.padding = const EdgeInsets.fromLTRB(4, 6, 4, 6),
      this.tint});

  // Saturation 1.8.
  static const _vivid = ColorFilter.matrix([
    1.6299, -0.5722, -0.0578, 0, 0, //
    -0.1701, 1.2278, -0.0578, 0, 0, //
    -0.1701, -0.5722, 1.7422, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final isLight = KaalTheme.of(context).mode == KaalThemeMode.light;
    final round = BorderRadius.circular(radius);
    final sheen = isLight
        ? const [Color(0x99FFFFFF), Color(0x4DF2F2F7), Color(0x80FFFFFF)]
        : const [Color(0x33FFFFFF), Color(0x08FFFFFF), Color(0x1AFFFFFF)];
    final shadowCol = isLight ? const Color(0x24000000) : const Color(0x59000000);

    return DecoratedBox(
      // Outside the clip, or the shadow is cut away.
      decoration: BoxDecoration(
        borderRadius: round,
        boxShadow: [
          BoxShadow(color: shadowCol, blurRadius: 24, offset: const Offset(0, 6), blurStyle: BlurStyle.outer),
        ],
      ),
      child: ClipRRect(
        borderRadius: round,
        child: BackdropFilter(
          filter: ImageFilter.compose(outer: _vivid, inner: ImageFilter.blur(sigmaX: 10, sigmaY: 10)),
          // The four quadrant colours, drawn round the bar on each tab change.
          child: TracingBorder(
            colors: const [KaalColors.q1, KaalColors.q2, KaalColors.q3, KaalColors.q4],
            replay: tab,
            radius: radius - 0.6,
            width: 1.6,
            child: Container(
              color: tint,
              child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  // A tinted panel keeps the rim but not the milky sheen.
                  colors: tint == null ? sheen : [for (final c in sheen) c.withValues(alpha: c.a * 0.15)],
                  stops: const [0, 0.55, 1],
                ),
              ),
              constraints: const BoxConstraints(minHeight: 44),
              padding: padding,
              child: child,
            ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  final KaalTab tab;
  final bool isActive;
  final bool enabled;
  final bool showIcon;
  final String? label; // shown under the icon (first day only)
  final KaalColors colors;
  final VoidCallback onTap;

  final String name;
  const _NavItem({
    required this.name,
    required this.tab,
    required this.isActive,
    required this.enabled,
    this.showIcon = true,
    this.label,
    required this.colors,
    required this.onTap,
  });

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _pressed = false;

  // Focus tab uses an asset SVG (handled in _icon); this getter is only called for the other tabs.
  String get _svg => svgFor(widget.tab);

  static String svgFor(KaalTab tab) => switch (tab) {
        KaalTab.tasks    => _svgTasks,
        KaalTab.habits   => _svgHabits,
        KaalTab.calendar => _svgCalendar,
        KaalTab.notes    => _svgNotes,
        KaalTab.inbox  => _svgInbox,
        KaalTab.search   => _svgSearch,
        KaalTab.settings => _svgSettings,
        KaalTab.profile  => _svgProfile,
        KaalTab.focus    => '',
      };

  Color get _iconColor =>
      widget.isActive ? KaalColors.acc : widget.colors.ink2;

  Widget get _icon {
    final size   = switch (widget.tab) { KaalTab.tasks => 24.0, _ => 20.0 };
    final filter = ColorFilter.mode(_iconColor, BlendMode.srcIn);

    if (widget.tab == KaalTab.focus) return const SizedBox(height: 26);

    return SvgPicture.string(
      _svg,
      width: size,
      height: size,
      colorFilter: filter,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: _FocusHint.itemFlex,
      child: Semantics(
        button: true,
        selected: widget.isActive,
        label: widget.label == null ? widget.name : null,
        child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: _pressed ? 0.88 : 1.0,
          duration: KaalMotion.fastPress,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: widget.label == null ? 6 : 3),
            // Locked tabs render dimmed so they read as "not yet available".
            child: Opacity(
              opacity: widget.enabled ? 1.0 : 0.35,
              child: !widget.showIcon && widget.label != null
                  // icons-off: label only — fixed-height box matches the icon slot so
                  // Center gets a bounded constraint and doesn't expand to fill the screen.
                  ? SizedBox(
                      height: 26,
                      child: Center(
                        child: Text(
                          widget.label!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: KaalTheme.of(context).fontFamily,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: _iconColor,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    )
                  : widget.label == null
                      ? _icon
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                          SizedBox(height: 26, child: Center(child: _icon)), // align Focus (26) with 20px icons
                          const SizedBox(height: 2),
                          Text(
                            widget.label!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: KaalTheme.of(context).fontFamily,
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: _iconColor,
                              decoration: TextDecoration.none, // nav sits outside Material
                            ),
                          ),
                        ]),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// The desktop's side navigation, with [child] beside it.
class KaalDesktopFrame extends ConsumerWidget {
  static const width = 220.0;

  final KaalTab currentTab;
  final ValueChanged<KaalTab> onTabChanged;
  final Widget child;
  const KaalDesktopFrame(
      {super.key, required this.currentTab, required this.onTabChanged, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = KaalTheme.of(context);
    final colors = t.colors;
    final settings = ref.watch(kaalSettingsProvider);
    final l = AppL10n.of(context);
    final mq = MediaQuery.of(context);

    Widget item(KaalTab tab, String label) {
      final active = tab == currentTab;
      final color = active ? KaalColors.acc : colors.ink2;
      return Semantics(
        button: true,
        selected: active,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTabChanged(tab),
            child: Container(
              height: 38,
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: active ? KaalColors.accBg : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(children: [
                SizedBox(
                  width: 22,
                  child: Center(
                    child: tab == KaalTab.focus
                        ? SvgPicture.asset('assets/icons/focus_nav.svg',
                            width: 20, height: 20,
                            colorFilter: ColorFilter.mode(color, BlendMode.srcIn))
                        : SvgPicture.string(_NavItemState.svgFor(tab),
                            width: 20, height: 20,
                            colorFilter: ColorFilter.mode(color, BlendMode.srcIn)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: t.fontFamily,
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w600,
                        color: active ? KaalColors.acc : colors.ink,
                        decoration: TextDecoration.none,
                      )),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    final tabs = [
      (KaalTab.focus, l.focus),
      (KaalTab.tasks, l.tasks),
      (KaalTab.habits, l.habits),
      (KaalTab.calendar, l.calendar),
      (KaalTab.notes, l.notes),
      (KaalTab.inbox, l.inbox),
    ];

    return Stack(fit: StackFit.expand, children: [
      ColoredBox(color: colors.appBg),
      const AppBackground(),
      Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: width,
            padding: EdgeInsets.fromLTRB(10, mq.padding.top + 10, 0, 10),
            // The same liquid glass as the phone's nav bar.
            child: _GlassPill(
            tab: currentTab,
            radius: 20,
            padding: const EdgeInsets.symmetric(vertical: 12),
            tint: colors.appBg.withValues(alpha: 0.82),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Text('TaskEra',
                      style: TextStyle(
                        fontFamily: t.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                        decoration: TextDecoration.none,
                      )),
                ),
                for (final (tab, label) in tabs)
                  if (KaalBottomNav._enabled(settings, tab)) item(tab, label),
                const Spacer(),
                item(KaalTab.search, l.search),
                item(KaalTab.settings, l.settings),
              ],
            ),
          )),
          Expanded(
            child: ClipRect(
              child: MediaQuery(
                data: mq.copyWith(size: Size(mq.size.width - width, mq.size.height)),
                child: child,
              ),
            ),
          ),
        ],
      ),
    ]);
  }
}

