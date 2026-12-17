import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../l10n/app_l10n.dart';
import '../settings/app_launch_prefs.dart';
import '../settings/prefs_provider.dart';
import '../settings/kaal_settings.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_motion.dart';
import '../theme/kaal_theme.dart';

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

class KaalBottomNav extends ConsumerWidget {
  final KaalTab currentTab;
  final ValueChanged<KaalTab>? onTabChanged;

  const KaalBottomNav({
    super.key,
    required this.currentTab,
    this.onTabChanged,
  });

  // Whether a tab is currently unlocked. The four optional tabs unlock either
  // automatically by install age (see _applyTabUnlocks in main.dart) or manually
  // in Settings → Tabs. Locked tabs still show their icon (dimmed) so users know
  // what's coming; tapping one explains how to unlock it.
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

  void _showLockedMessage(BuildContext context, KaalTab tab) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
          '${_tabName(tab)} is locked. Enable it in Settings → Tabs, or it unlocks automatically in a few days.'),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors    = KaalTheme.of(context).colors;
    final settings  = ref.watch(kaalSettingsProvider);
    final showLabels = settings.sw('navLabels');
    final showIcons = settings.sw('navIcons');
    final l = AppL10n.of(context);

    // All four optional tabs are always shown (locked ones dimmed). Search,
    // Settings and Profile are reached elsewhere, never from the bottom nav.
    final visibleTabs = KaalTab.values.where((tab) => switch (tab) {
      KaalTab.focus    => false,
      KaalTab.tasks    => true,
      KaalTab.habits   => true,
      KaalTab.calendar => true,
      KaalTab.notes    => true,
      KaalTab.inbox  => true,
      KaalTab.search   => false,
      KaalTab.settings => false,
      KaalTab.profile  => false,
    }).toList();

    return _GlassPill(
      child: Row(
        children: [
          for (final tab in visibleTabs)
            _NavItem(
              tab: tab,
              isActive: tab == currentTab,
              enabled: _enabled(settings, tab),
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
                if (_enabled(settings, tab)) {
                  onTabChanged?.call(tab);
                } else {
                  _showLockedMessage(context, tab);
                }
              },
            ),
        ],
      ),
    );
  }
}

// Floating pill nav bar with glass backdrop blur.
class _GlassPill extends StatelessWidget {
  final Widget child;
  const _GlassPill({required this.child});

  static final _radius = BorderRadius.circular(28);

  @override
  Widget build(BuildContext context) {
    final isLight = KaalTheme.of(context).mode == KaalThemeMode.light;
    final pillColor = isLight ? const Color(0xD9F2F2F7) : const Color(0x8C080812);
    final borderCol = isLight ? const Color(0x33000000) : const Color(0x33FFFFFF);
    final shadowCol = isLight ? const Color(0x20000000) : const Color(0x40000000);

    return ClipRRect(
      borderRadius: _radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
        child: Container(
          decoration: BoxDecoration(
            color: pillColor,
            borderRadius: _radius,
            border: Border.fromBorderSide(BorderSide(width: 0.5, color: borderCol)),
            boxShadow: [BoxShadow(color: shadowCol, blurRadius: 20, spreadRadius: 2, offset: Offset.zero)],
          ),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
          child: child,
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

  const _NavItem({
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
  String get _svg => switch (widget.tab) {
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

  // Focus renders at 26px (slightly larger, matching prototype); others at 20px.
  Widget get _icon {
    final size   = switch (widget.tab) { KaalTab.focus => 26.0, KaalTab.tasks => 24.0, _ => 20.0 };
    final filter = ColorFilter.mode(_iconColor, BlendMode.srcIn);

    if (widget.tab == KaalTab.focus) {
      return SvgPicture.asset(
        'assets/icons/focus_nav.svg',
        width: size,
        height: size,
        colorFilter: filter,
      );
    }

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
                            fontSize: 9.5,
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
                              fontSize: 9.5,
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
    );
  }
}
