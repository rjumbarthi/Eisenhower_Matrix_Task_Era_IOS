import '../../l10n/languages.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../blocker/blocker_provider.dart';
import '../../data/providers/app_version_provider.dart';
import '../../data/providers/announcements_provider.dart';
import '../../data/providers/database_provider.dart';
import '../../data/providers/dtn_provider.dart';
import '../../data/providers/feature_flags_provider.dart';
import '../../data/providers/tasks_provider.dart';
import '../../data/providers/integrations_provider.dart';
import '../../services/apple_notes_service.dart';
import '../../services/dtn_widget_bridge.dart';
import '../../services/notification_service.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/providers/ai_access_provider.dart';
import '../../services/ad_service.dart';
import '../../services/purchase_service.dart';
import '../../routing/routes.dart';
import '../../settings/app_launch_prefs.dart';
import '../../settings/kaal_settings.dart';
import '../../settings/prefs_provider.dart';
import '../../widgets/kaal_toggle.dart';
import '../../widgets/appearance_controls.dart';
import '../../widgets/apple_notes_sheet.dart';
import '../../widgets/google_access_sheet.dart';
import '../../widgets/guided_tour.dart';
import '../../widgets/support_chat_panel.dart';
import '../../l10n/app_l10n.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/quad_names.dart';
import '../../l10n/now.dart';

// ── SVG icon strings ──────────────────────────────────────────────────────────

const _svgMonitor = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round"><rect x="2" y="3" width="18" height="14" rx="2"/><path d="M8 21h6M12 17v4"/></svg>';
const _svgCheck   = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round"><polyline points="9 11 12 14 22 4"/><path d="M21 12v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11"/></svg>';
const _svgStar    = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg>';
const _svgStarFill= '<svg width="22" height="22" viewBox="0 0 22 22" fill="white" stroke="none"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg>';
const _svgCal     = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round"><rect x="3" y="4" width="16" height="16" rx="2"/><path d="M16 2v4M8 2v4M3 10h16"/></svg>';
const _svgLink    = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="white" stroke-width="1.6" stroke-linecap="round"><path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/></svg>';
const _svgSync    = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round"><polyline points="1 4 1 10 7 10"/><polyline points="23 20 23 14 17 14"/><path d="M20.49 9A9 9 0 0 0 5.64 5.64L1 10M23 14l-4.64 4.36A9 9 0 0 1 3.51 13"/></svg>';
const _svgBell    = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>';
const _svgTabs    = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round"><rect x="2" y="3" width="18" height="16" rx="2"/><path d="M2 9h18M7 9v10"/></svg>';
const _svgChat    = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M19 13a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2z"/></svg>';
const _svgBag     = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5 7h12l-1 13H6L5 7z"/><path d="M8 7V5a3 3 0 0 1 6 0v2"/></svg>';
const _svgInfo    ='<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round"><circle cx="11" cy="11" r="9"/><path d="M11 10v5M11 7h.01"/></svg>';
const _svgGlobe   = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round"><circle cx="11" cy="11" r="9"/><path d="M2 11h18M11 2a15.3 15.3 0 0 1 4 9 15.3 15.3 0 0 1-4 9 15.3 15.3 0 0 1-4-9 15.3 15.3 0 0 1 4-9z"/></svg>';
const _svgGrid    = '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--c)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="2" width="8" height="8" rx="1.5"/><rect x="12" y="2" width="8" height="8" rx="1.5"/><rect x="2" y="12" width="8" height="8" rx="1.5"/><rect x="12" y="12" width="8" height="8" rx="1.5"/></svg>';

// ── Integration service icon SVGs ─────────────────────────────────────────────

const _icoNotion =
    '<svg width="11" height="11" viewBox="0 0 100 100" fill="white">'
    '<path d="M12 18.6c2 2.4 2.7 2.2 6.4 2L82 16.7c1.3 0 1.4-.6.7-1.2L71.5 7.3c-2.1-1.7-3.1-2-6.3-1.7L8.5 9.7C7.2 9.9 7 10.6 7.5 11.3L12 18.6zM14.7 31.8v54.2c0 3 1.5 4.1 5 3.8l67.5-3.8c3.4-.2 3.8-2 3.8-4.5V28.3c0-2.4-.9-3.7-3-3.5l-70 4c-2.3.2-3.3 1.3-3.3 3zm66.3.7l.1 52-60.5 3.4-.1-52 60.5-3.4zM28.4 46.9c-2.4.1-2.9-1.6-.7-2.5l34-4.2c2.1-.2 2.3 1.1.8 1.8l-34.1 4.9zM27.3 59l-.1-2.1L63 53.8c2.2-.2 2.5 1.4.3 2.4L29.2 59.5l-1.9-.5z"/>'
    '</svg>';

const _icoTodoist =
    '<svg width="11" height="11" viewBox="0 0 24 24" fill="white">'
    '<path d="M21.2 0H2.8C1.3 0 0 1.3 0 2.8v18.4C0 22.7 1.3 24 2.8 24h18.4c1.5 0 2.8-1.3 2.8-2.8V2.8C24 1.3 22.7 0 21.2 0zM5.8 17.9l-2-1.1 5.7-3.3 2 1.1-5.7 3.3zm0-4.8l-2-1.1 5.7-3.3 2 1.1-5.7 3.3zm0-4.8l-2-1.1 5.7-3.3 2 1.1-5.7 3.3zm12.8 8.3l-7.4-4.3 7.4-4.3v8.6zm0-9.6l-7.4-4.3 7.4-4.3v8.6z"/>'
    '</svg>';

const _icoApple =
    '<svg width="11" height="11" viewBox="0 0 22 22" fill="none" stroke="white" stroke-width="1.6" stroke-linecap="round">'
    '<circle cx="11" cy="11" r="9"/><path d="M11 7v4l3 2"/>'
    '</svg>';

const _icoSlack =
    '<svg width="11" height="11" viewBox="0 0 54 54" fill="white">'
    '<path d="M19.712.133a5.381 5.381 0 0 0-5.376 5.387 5.381 5.381 0 0 0 5.376 5.386h5.376V5.52A5.381 5.381 0 0 0 19.712.133m0 14.365H5.376A5.381 5.381 0 0 0 0 19.884a5.381 5.381 0 0 0 5.376 5.387h14.336a5.381 5.381 0 0 0 5.376-5.387 5.381 5.381 0 0 0-5.376-5.386"/>'
    '<path d="M53.76 19.884a5.381 5.381 0 0 0-5.376-5.386 5.381 5.381 0 0 0-5.376 5.386v5.387h5.376a5.381 5.381 0 0 0 5.376-5.387m-14.336 0V5.52A5.381 5.381 0 0 0 34.048.133a5.381 5.381 0 0 0-5.376 5.387v14.364a5.381 5.381 0 0 0 5.376 5.387 5.381 5.381 0 0 0 5.376-5.387"/>'
    '<path d="M34.048 54a5.381 5.381 0 0 0 5.376-5.387 5.381 5.381 0 0 0-5.376-5.386h-5.376v5.386A5.381 5.381 0 0 0 34.048 54m0-14.365h14.336a5.381 5.381 0 0 0 5.376-5.386 5.381 5.381 0 0 0-5.376-5.387H34.048a5.381 5.381 0 0 0-5.376 5.387 5.381 5.381 0 0 0 5.376 5.386"/>'
    '<path d="M0 34.249a5.381 5.381 0 0 0 5.376 5.386 5.381 5.381 0 0 0 5.376-5.386v-5.387H5.376A5.381 5.381 0 0 0 0 34.249m14.336 0v14.364A5.381 5.381 0 0 0 19.712 54a5.381 5.381 0 0 0 5.376-5.387V34.249a5.381 5.381 0 0 0-5.376-5.387 5.381 5.381 0 0 0-5.376 5.387"/>'
    '</svg>';

const _icoJira =
    '<svg width="11" height="11" viewBox="0 0 32 32" fill="white">'
    '<path d="M15.999 0C7.163 0 0 7.163 0 16s7.163 16 15.999 16C24.837 32 32 24.837 32 16S24.837 0 15.999 0zm.001 6l5.758 9.685L16 24 10.242 15.685 16 6z"/>'
    '</svg>';

const _icoAsana =
    '<svg width="11" height="11" viewBox="0 0 32 32" fill="white">'
    '<circle cx="16" cy="10" r="6"/><circle cx="7" cy="23" r="6"/><circle cx="25" cy="23" r="6"/>'
    '</svg>';

const _icoLinear =
    '<svg width="11" height="11" viewBox="0 0 100 100" fill="white">'
    '<path d="M1.22 61.15a54.75 54.75 0 0 0 37.63 37.63L1.22 61.15zM0 49.11l50.89 50.89A55.13 55.13 0 0 0 61.1 98.8L1.2 38.9A55.13 55.13 0 0 0 0 49.11zM6.3 26.63 73.37 93.7a54.9 54.9 0 0 0 11.14-7.02L13.32 15.49A54.9 54.9 0 0 0 6.3 26.63zM19.63 10.96 89.04 80.37a54.84 54.84 0 0 0 7.87-10.25L29.88 3.09a54.84 54.84 0 0 0-10.25 7.87zM37.31 2.08 97.92 62.69A55 55 0 0 0 100 49.94V49A50 50 0 0 0 51 0h-.94A55 55 0 0 0 37.31 2.08z"/>'
    '</svg>';

const _icoTeams =
    '<svg width="11" height="11" viewBox="0 0 24 24" fill="white">'
    '<path d="M20 4.6a2.4 2.4 0 1 1-4.8 0 2.4 2.4 0 0 1 4.8 0zM14 8h6v8h-2v-6h-4V8zM9.5 5.5a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0zM0 9h13v9.5H9.5V12H3.5v6.5H0V9z"/>'
    '</svg>';

const _icoGitHub =
    '<svg width="11" height="11" viewBox="0 0 24 24" fill="white">'
    '<path d="M12 0C5.37 0 0 5.37 0 12c0 5.3 3.44 9.8 8.2 11.38.6.11.82-.26.82-.58v-2.03c-3.34.73-4.04-1.61-4.04-1.61-.54-1.38-1.33-1.75-1.33-1.75-1.09-.74.08-.73.08-.73 1.2.08 1.84 1.24 1.84 1.24 1.07 1.83 2.8 1.3 3.48.99.11-.78.42-1.3.76-1.6-2.66-.3-5.47-1.33-5.47-5.93 0-1.31.47-2.38 1.24-3.22-.12-.3-.54-1.52.12-3.18 0 0 1.01-.32 3.3 1.23a11.5 11.5 0 0 1 3-.4c1.02.004 2.04.14 3 .4 2.28-1.55 3.29-1.23 3.29-1.23.66 1.66.24 2.88.12 3.18.77.84 1.24 1.91 1.24 3.22 0 4.61-2.81 5.63-5.48 5.92.43.37.82 1.1.82 2.22v3.29c0 .32.22.7.83.58C20.57 21.8 24 17.3 24 12c0-6.63-5.37-12-12-12z"/>'
    '</svg>';

const _icoGCal =
    '<svg width="11" height="11" viewBox="0 0 24 24">'
    '<rect x="2" y="2" width="20" height="20" rx="2" fill="#4285F4"/>'
    '<rect x="2" y="8" width="20" height="14" fill="white"/>'
    '<rect x="2" y="8" width="20" height="3" fill="#4285F4"/>'
    '<text x="12" y="19" font-size="7" text-anchor="middle" fill="#4285F4" font-weight="bold">31</text>'
    '</svg>';

const _icoOutlook =
    '<svg width="11" height="11" viewBox="0 0 24 24" fill="white">'
    '<path d="M14 2v8h8L14 2zM13 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8h-7V2zM8 10h8v1H8v-1zm0 3h8v1H8v-1zm0 3h5v1H8v-1z"/>'
    '</svg>';

const _icoGmail =
    '<svg width="11" height="11" viewBox="0 0 24 24">'
    '<path fill="white" d="M24 5.457v13.909c0 .904-.732 1.636-1.636 1.636h-3.819V11.73L12 16.64l-6.545-4.91v9.273H1.636A1.636 1.636 0 0 1 0 19.366V5.457c0-2.023 2.309-3.178 3.927-1.964L5.455 4.64 12 9.548l6.545-4.91 1.528-1.145C21.69 2.28 24 3.434 24 5.457z"/>'
    '</svg>';

const _icoChatGPT =
    '<svg width="11" height="11" viewBox="0 0 24 24" fill="white">'
    '<path d="M22.28 9.28a6 6 0 0 0-.52-4.92 6.06 6.06 0 0 0-6.5-2.9A6 6 0 0 0 10.76 0a6.06 6.06 0 0 0-5.77 4.19 6 6 0 0 0-4 2.9 6.06 6.06 0 0 0 .74 7.1 6 6 0 0 0 .52 4.93 6.06 6.06 0 0 0 6.5 2.9A6 6 0 0 0 13.24 24a6.06 6.06 0 0 0 5.77-4.19 6 6 0 0 0 4-2.9 6.06 6.06 0 0 0-.73-7.63zM13.24 22.5a4.5 4.5 0 0 1-2.89-1.05l.14-.08 4.8-2.77a.8.8 0 0 0 .4-.68v-6.77l2.03 1.17a.07.07 0 0 1 .04.06v5.6a4.51 4.51 0 0 1-4.52 4.52zm-9.7-4.14a4.5 4.5 0 0 1-.54-3.02l.14.09 4.8 2.77a.77.77 0 0 0 .78 0l5.86-3.38v2.34a.08.08 0 0 1-.03.07l-4.85 2.8a4.51 4.51 0 0 1-6.16-1.67zm-1.26-9.9a4.49 4.49 0 0 1 2.35-1.98v5.7a.77.77 0 0 0 .39.67l5.84 3.37-2.03 1.17a.08.08 0 0 1-.07 0l-4.85-2.8a4.51 4.51 0 0 1-1.63-6.13zm16.68 3.87l-5.86-3.38 2.03-1.17a.08.08 0 0 1 .07 0l4.85 2.8a4.5 4.5 0 0 1-.7 8.12v-5.7a.78.78 0 0 0-.39-.67zm2.02-3.04l-.14-.08-4.8-2.77a.78.78 0 0 0-.78 0L9.4 10.83V8.49a.07.07 0 0 1 .03-.07l4.85-2.79a4.5 4.5 0 0 1 6.7 4.66zm-12.7 4.18l-2.03-1.17a.07.07 0 0 1-.04-.06v-5.6a4.5 4.5 0 0 1 7.38-3.46l-.14.08-4.8 2.77a.79.79 0 0 0-.39.68v6.76zm1.1-2.37L12 9.75l2.34 1.35v2.7L12 15.15l-2.34-1.35V11.1z"/>'
    '</svg>';


const _icoICloud =
    '<svg width="13" height="13" viewBox="0 0 24 24" fill="white">'
    '<path d="M18.5 10.5a5.5 5.5 0 0 0-10.9-1A4 4 0 0 0 4 13.5 4 4 0 0 0 8 17.5h10a3.5 3.5 0 0 0 .5-7z"/>'
    '</svg>';

// ── Integration data model ────────────────────────────────────────────────────

enum _IntStatus { connected, active, connect, comingSoon }

class _IntService {
  final String name;
  final String sub;
  final Color iconBg;
  final String iconSvg;
  final _IntStatus status;
  const _IntService(this.name, this.sub, this.iconBg, this.iconSvg, this.status);
}

final _intProductivity = [
  _IntService('Notion', 'Sync pages as tasks · auto-capture action items',
      const Color(0xFF1A1A1A), _icoNotion, _IntStatus.connect),
  _IntService('Todoist', 'Import existing tasks · two-way sync',
      const Color(0xFFDB4035), _icoTodoist, _IntStatus.connect),
  _IntService('Apple Reminders', 'Sync iOS reminders as TaskEra tasks',
      const Color(0xE6FF453A), _icoApple, _IntStatus.connect),
];

final _intWork = [
  _IntService('Slack', 'Capture tasks from messages · /taskera command',
      const Color(0xFF4A154B), _icoSlack, _IntStatus.connect),
  _IntService('Jira', 'Sync issues assigned to you → Q1/Q2 auto-sort',
      const Color(0xFF0052CC), _icoJira, _IntStatus.connect),
  _IntService('Asana', 'Import My Tasks · due dates preserved',
      const Color(0xFFF06A6A), _icoAsana, _IntStatus.connect),
  _IntService('Linear', 'Engineering issues → tasks with sprint context',
      const Color(0xFF5E6AD2), _icoLinear, _IntStatus.connect),
  _IntService('Microsoft Teams', 'Action items from meetings → auto-captured',
      const Color(0xFF6264A7), _icoTeams, _IntStatus.connect),
  _IntService('GitHub', 'Issues & PRs assigned to you → tasks',
      const Color(0xFF24292E), _icoGitHub, _IntStatus.connect),
];

final _intCalEmail = [
  _IntService('Google Calendar', 'Events → tasks · read-only',
      const Color(0xFF4285F4), _icoGCal, _IntStatus.connected),
  _IntService('Gmail', 'Emails parsed on-device · TaskEra suggestions',
      const Color(0xFFEA4335), _icoGmail, _IntStatus.active),
  _IntService('Outlook / Hotmail', 'Calendar & email · corporate SSO',
      const Color(0xFF0078D4), _icoOutlook, _IntStatus.comingSoon),
  _IntService('iCloud Mail', 'Apple Mail · IMAP sign-in',
      const Color(0xFF3693F3), _icoICloud, _IntStatus.comingSoon),
];

const _icoClaude =
    '<svg width="11" height="11" viewBox="0 0 24 24" fill="white">'
    '<path d="M12 2l1.8 6.2L20 10l-6.2 1.8L12 18l-1.8-6.2L4 10l6.2-1.8z"/>'
    '</svg>';

final _intAi = [
  _IntService('ChatGPT / OpenAI', 'Use your own OpenAI key for all AI features',
      const Color(0xFF10A37F), _icoChatGPT, _IntStatus.connect),
  _IntService('Claude (Anthropic)', 'Use your own Claude key for all AI features',
      const Color(0xFFD97757), _icoClaude, _IntStatus.connect),
];

// ── Screen ────────────────────────────────────────────────────────────────────

class SettingsScreen extends ConsumerStatefulWidget {
  /// A group to show opened and scrolled into view (from Search).
  final int? open;
  const SettingsScreen({super.key, this.open});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int? _open;
  final _target = GlobalKey();

  Widget _at(int id, Widget group) =>
      widget.open == id ? KeyedSubtree(key: _target, child: group) : group;

  // Preset end-of-day reflection times (shown on app exit at/after this hour).
  static const _eodHourOptions = [17, 18, 20, 21, 22];
  static const _eodHourLabels  = ['5 PM', '6 PM', '8 PM', '9 PM', '10 PM'];
  late int _eodHour;

  @override
  void initState() {
    super.initState();
    _eodHour = AppLaunchPrefs.eodHour(ref.read(sharedPreferencesProvider));
    _open = widget.open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(integrationsProvider.notifier).checkStatus();
      final target = _target.currentContext;
      if (target != null) Scrollable.ensureVisible(target);
    });
  }

  void _comingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(trfNow("{feature} — coming soon", {'feature': trNow(feature)}),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: Colors.white)),
        backgroundColor: const Color(0xFF1C1C1E),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _exportJson(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final db     = ref.read(appDatabaseProvider);
      final tasks  = await db.tasksDao.watchAll().first;
      final habits = await db.habitsDao.watchAll().first;
      final notes  = await db.notesDao.watchAll().first;
      final goals  = await db.goalsDao.watchAll().first;

      final payload = jsonEncode({
        'exported': DateTime.now().toIso8601String(),
        'tasks':  tasks.map((t) => {'id': t.id, 'title': t.title, 'quadrant': t.quadrant,
            'isDone': t.isDone, 'createdAt': t.createdAt.toIso8601String()}).toList(),
        'habits': habits.map((h) => {'id': h.id, 'name': h.name, 'emoji': h.emoji,
            'streakLabel': h.streakLabel, 'weeklyFilledCount': h.weeklyFilledCount}).toList(),
        'notes':  notes.map((n) => {'id': n.id, 'title': n.title, 'body': n.body,
            'isPinned': n.isPinned, 'updatedAt': n.updatedAt.toIso8601String()}).toList(),
        'goals':  goals.map((g) => {'id': g.id, 'title': g.title,
            'progressPct': g.progressPct, 'linkedLabel': g.linkedLabel}).toList(),
      });

      final dir  = await getApplicationDocumentsDirectory();
      final ts   = DateTime.now().toIso8601String().replaceAll(':', '-').substring(0, 19);
      final file = File('${dir.path}/kaal_export_$ts.json');
      await file.writeAsString(payload);

      messenger.showSnackBar(SnackBar(
        content: Text(trfNow("Exported to {path}", {'path': file.path}),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: Colors.white)),
        backgroundColor: const Color(0xFF1C1C1E),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(trfNow("Export failed: {e}", {'e': e}),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: Colors.white)),
        backgroundColor: const Color(0xFFFF453A),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Future<void> _rescheduleAfterToggle() async {
    if (!NotificationService.instance.isReady) return;
    final db = ref.read(appDatabaseProvider);
    final s  = ref.read(kaalSettingsProvider);
    try {
      final tasks  = await db.tasksDao.watchAll().first;
      final habits = await db.habitsDao.watchAll().first;
      final goals  = await db.goalsDao.watchAll().first;
      final events = await db.calendarDao.watchAll().first;
      await NotificationService.instance.rescheduleAll(
        tasks: tasks, habits: habits, goals: goals, events: events,
        notifToggles: s.toggles,
        dtnTaskId: ref.read(dtnTaskProvider)?.id,
      );
    } catch (_) {}
  }

  void _toggle(int i) {
    if (i == 6 && _open != 6) {
      ref.read(integrationsProvider.notifier).checkStatus();
    }
    setState(() => _open = _open == i ? null : i);
  }

  @override
  Widget build(BuildContext context) {
    final colors       = KaalTheme.of(context).colors;
    final settings     = ref.watch(kaalSettingsProvider);
    final notifier     = ref.read(kaalSettingsProvider.notifier);
    final integrations = ref.watch(integrationsProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 32),
      // Build every group, so the one asked for can be scrolled to.
      scrollCacheExtent: widget.open == null ? null : const ScrollCacheExtent.pixels(5000),
      children: [
        _at(20, _sgrpLanguage(colors, settings, notifier)),
        _at(1, _sgrpDisplay(colors, settings, notifier)),
        _at(3, _sgrpTabs(colors, settings, notifier)),
        _at(2, _sgrpTasks(colors, settings, notifier)),
        _at(5, _sgrpCalInbox(colors, settings, notifier, integrations)),
        _at(4, _sgrpFeatures(colors, settings, notifier)),
        if (ref.watch(blockerVisibleProvider)) _sgrpBlocker(),
        _at(8, _sgrpNotifications(colors, settings, notifier)),
        _at(6, _sgrpIntegrations(colors)),
        _at(21, _sgrpWidgets(colors, settings, notifier)),
        _at(7, _sgrpSyncData(colors)),
        _at(10, _sgrpSupport(colors)),
        _at(9, _sgrpAboutLegal(colors)),
        _sgrpMarketplace(colors),
        SizedBox(height: 12),
        Center(
          child: Text('TaskEra · ${ref.watch(appVersionProvider).valueOrNull ?? ''}',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3)),
        ),
        SizedBox(height: 8),
        _sgrpKaalPro(colors),
      ],
    );
  }

  // Marketplace — partner goods claimed with Coins; a Pro feature. Free and
  // Basic users see the offers locked (rewards_screen.dart).
  Widget _sgrpMarketplace(KaalColors colors) {
    return _Sgrp(
      isOpen: false,
      onToggle: () => context.push(KaalRoutes.rewards), // opens the page directly
      iconBg: const Color(0x1F34C759),
      iconSvg: _svgBag,
      iconColor: const Color(0xFF34C759),
      title: context.tr('Marketplace'),
      badge: _proBadge(context),
      body: const SizedBox.shrink(),
    );
  }

  Widget _sgrpBlocker() {
    return _Sgrp(
      isOpen: false,
      onToggle: () => context.push(KaalRoutes.blocker), // opens the page directly
      iconWidget: Container(
        width: 24, height: 24,
        decoration: BoxDecoration(color: const Color(0x1FFF453A), borderRadius: BorderRadius.circular(6)),
        child: const Icon(Icons.block, size: 14, color: Color(0xFFFF453A)),
      ),
      title: context.tr('App blocker'),
      body: const SizedBox.shrink(),
    );
  }

  // About & Legal — fully inlined here (no separate subscreen).

  Widget _sgrpAboutLegal(KaalColors colors) {
    return _Sgrp(
      isOpen: _open == 9,
      onToggle: () => _toggle(9),
      iconBg: const Color(0x1F8E8E93),
      iconSvg: _svgInfo,
      iconColor: const Color(0xFFAEAEB2),
      title: context.tr('About & Legal'),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _SetSec(context.tr('About TaskEra'), colors),
          _SetCard(colors: colors, children: [
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _AboutPara(context.tr('Execution OS for high performers.'), colors, strong: true),
                _AboutPara(context.tr('TaskEra organises everything you do into Covey’s four quadrants — Do Now, Schedule, Delegate, Eliminate — so your time goes to what truly matters. Tasks, habits, goals, calendar and notes, in one focused place.'), colors),
                _AboutPara('VERSION  ·  TaskEra ${ref.watch(appVersionProvider).valueOrNull ?? ''}', colors, strong: true),
                _AboutPara('CONTACT  ·  taskera_support@port443.llc', colors),
                _AboutPara(context.tr('TaskEra is a product of Port443 LLC.'), colors),
                _AboutPara('© 2026 Port443 LLC. All rights reserved.', colors),
              ]),
            ),
          ]),
          _SetSec(context.tr('Help & Info'), colors),
          _SetCard(colors: colors, children: [
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _AboutPara('THE FOUR QUADRANTS', colors, strong: true),
                _AboutPara('• Q1 Do Now — urgent & important\n• Q2 Schedule — important, not urgent (where you win)\n• Q3 Delegate — urgent, not important\n• Q4 Eliminate — neither', colors),
                _AboutPara('GETTING AROUND', colors, strong: true),
                _AboutPara('• Long-press (or right-click) any row for quick actions.\n• Pull down on Inbox or Calendar to refresh.\n• Tap a task for its score, time, subtasks and to start a focus session.', colors),
                _AboutPara('INBOX', colors, strong: true),
                _AboutPara('• Open an email — TaskEra reads it on your device and suggests tasks, habits, invites and notes to add in one tap. No AI or server is involved; your email content never leaves your device. (Gmail sync is coming in a later release.)', colors),
                _AboutPara('YOUR PROFILE', colors, strong: true),
                _AboutPara('• Stats, streaks, achievements and the weekly review update live as you work.', colors),
              ]),
            ),
          ]),
          _SetSec(context.tr('Feedback & Legal'), colors),
          _SetCard(colors: colors, children: [
            _NavRow(label: context.tr('Guided tour'), right: '›', rightColor: KaalColors.acc2,
                colors: colors, onTap: () => showGuidedTour(context)),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _NavRow(label: context.tr('Report a bug · Request a feature'), right: '›', rightColor: KaalColors.acc2,
                colors: colors, onTap: () => context.push(KaalRoutes.report)),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _NavRow(label: context.tr('Terms of Service'), right: '›', rightColor: colors.ink3,
                colors: colors, onTap: () => context.push(KaalRoutes.legal)),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _NavRow(label: context.tr('Privacy Policy'), right: '›', rightColor: colors.ink3,
                colors: colors, onTap: () => context.push('${KaalRoutes.legal}?tab=privacy')),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _NavRow(label: context.tr('Copyright & Licenses'), right: '›', rightColor: colors.ink3,
                colors: colors, onTap: () => context.push('${KaalRoutes.legal}?tab=copyright')),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _NavRow(label: context.tr('Data, Permissions & Ads'), right: '›', rightColor: colors.ink3,
                colors: colors, onTap: () => context.push('${KaalRoutes.legal}?tab=datainfo')),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            // EU/UK Free users must be able to reopen their ad-consent choices (UMP).
            FutureBuilder<bool>(
              future: AdService.instance.privacyOptionsRequired(),
              builder: (_, snap) => snap.data == true
                  ? Column(children: [
                      _NavRow(label: context.tr('Ad privacy choices'), right: '›', rightColor: colors.ink3,
                          colors: colors, onTap: AdService.instance.showPrivacyOptions),
                      Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
                    ])
                  : const SizedBox.shrink(),
            ),
            _SwRow(settingKey: 'analytics', label: context.tr('Share usage analytics'), colors: colors),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _NavRow(label: context.tr('Account & data deletion'), right: '›', rightColor: colors.ink3,
                colors: colors, onTap: () => context.push('${KaalRoutes.legal}?tab=deletion')),
          ]),
        ]),
      ),
    );
  }

  bool _chatOpen = false;

  // Support & Help — founder messages, team chat (expands inline) and help page.
  Widget _sgrpSupport(KaalColors colors) {
    // Only surface the founder row when there's actually something to show —
    // no empty "no messages" entry.
    final hasMsgs = (ref.watch(announcementsProvider).valueOrNull ?? const []).isNotEmpty;
    final unreadMsgs = ref.watch(unreadAnnouncementCountProvider);
    Widget divider() => Divider(height: 0.5, thickness: 0.5, color: colors.bdr);
    return _Sgrp(
      isOpen: _open == 10,
      onToggle: () => _toggle(10),
      iconBg: const Color(0x1F0A84FF),
      iconSvg: _svgChat,
      iconColor: KaalColors.acc2,
      title: context.tr('Support & Help'),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: _SetCard(colors: colors, children: [
          if (hasMsgs) ...[
            _NavRow(label: context.tr('Message from Founder to you'),
                right: unreadMsgs > 0 ? '$unreadMsgs new' : '›',
                rightColor: unreadMsgs > 0 ? KaalColors.acc2 : colors.ink3,
                colors: colors, onTap: () => context.push(KaalRoutes.messages)),
            divider(),
          ],
          _NavRow(label: context.tr('Message the team'), right: '›', rightColor: colors.ink3,
              colors: colors, onTap: () => setState(() => _chatOpen = !_chatOpen)),
          if (_chatOpen) const SupportChatPanel(),
          divider(),
          _NavRow(label: context.tr('Help & Info'), right: '›', rightColor: colors.ink3,
              colors: colors, onTap: () => context.push('${KaalRoutes.legal}?tab=support')),
        ]),
      ),
    );
  }

  // ── Section builders ──────────────────────────────────────────────────────

  Widget _sgrpKaalPro(KaalColors colors) {
    final isPro = ref.watch(isProProvider);
    return _Sgrp(
      isOpen: _open == 0,
      onToggle: () => _toggle(0),
      headerColor: const Color(0x145856D6),
      iconWidget: Container(
        width: 24, height: 24,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF5856D6), KaalColors.acc]),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(child: SvgPicture.string(_svgStarFill, width: 12, height: 12)),
      ),
      titleWidget: Text(context.tr('TaskEra Pro'),
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w600,
              color: colors.textOrPlain(KaalColors.acc2), height: 1)),
      // "✦ PRO" badge only for actual subscribers; free users see "Upgrade".
      badge: isPro
          ? _proBadge(context)
          : Container(
              padding: const EdgeInsets.fromLTRB(7, 2, 7, 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                border: Border.all(width: 0.5, color: KaalColors.acc2),
              ),
              child: Text(context.tr('Upgrade'),
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, fontWeight: FontWeight.w700,
                      color: colors.textOrPlain(KaalColors.acc2), height: 1)),
            ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: _SetCard(colors: colors, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: isPro
                  ? _proActiveChildren(context, colors)
                  : [
                Text(ref.watch(isAdFreeProvider) ? context.tr('TaskEra Basic — active') : AppL10n.of(context).freePlan,
                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w700,
                        color: colors.ink, height: 1.3)),
                SizedBox(height: 4),
                for (final s in ['✓ Tasks, Habits, Calendar, Notes',
                  '✓ AI with your own OpenAI / Claude key',
                  '✓ Basic widgets',
                  ref.watch(isAdFreeProvider) ? '✓ No ads' : '• Includes ads'])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(trNow(s), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1.4)),
                  ),
                SizedBox(height: 6),
                Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
                SizedBox(height: 8),
                Row(
                  children: [
                    Text(trNow("✦ TaskEra Pro"),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w700,
                            color: colors.textOrPlain(KaalColors.acc2), height: 1)),
                    const Spacer(),
                    Text(context.tr('Basic removes ads · Pro adds the rest'),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w600,
                            color: colors.ink3, height: 1)),
                  ],
                ),
                SizedBox(height: 6),
                for (final s in ['✦ No ads', '✦ Earn coins', '✦ Redeem coins for goods', '✦ Unlimited AI features', '✦ Home screen widget',
                  '✦ Export / share (PDF, image)', '✦ Pro badge + custom themes',
                  '✦ Gmail deep sync'])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(trNow(s), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                        color: colors.ink2, height: 1.4)),
                  ),
                SizedBox(height: 10),
                Semantics(button: true, child: GestureDetector(
                  onTap: () => context.push(KaalRoutes.paywall),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF5856D6), KaalColors.acc]),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: Text(AppL10n.of(context).upgrade,
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w700,
                            color: Colors.white, height: 1)),
                  ),
                )),
                if (ref.watch(isAdFreeProvider)) ...[
                  SizedBox(height: 6),
                  Semantics(button: true, child: GestureDetector(
                    onTap: _managePlaySubscription,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                          color: colors.surf2,
                          border: Border.all(width: 0.5, color: colors.bdr0),
                          borderRadius: BorderRadius.circular(11)),
                      alignment: Alignment.center,
                      child: Text(context.tr('Manage subscription'),
                          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                              fontWeight: FontWeight.w600, color: colors.textOrPlain(KaalColors.acc2), height: 1)),
                    ),
                  )),
                ],
                SizedBox(height: 6),
                Semantics(button: true, child: GestureDetector(
                  onTap: () => context.push(KaalRoutes.referral),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                        color: colors.surf2,
                        border: Border.all(width: 0.5, color: colors.bdr0),
                        borderRadius: BorderRadius.circular(11)),
                    alignment: Alignment.center,
                    child: Text(trNow("🎁 Invite → both get 1 month free"),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w600,
                            color: colors.textOrPlain(KaalColors.acc2), height: 1)),
                  ),
                )),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  // Shown in place of the upsell once the user is Pro — no paywall, just status
  // + manage/restore. Reacts live: isProProvider flips on purchase/entitlement.
  List<Widget> _proActiveChildren(BuildContext context, KaalColors colors) {
    Widget feature(String s) => Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(trNow(s), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink2, height: 1.4)),
        );
    return [
      Row(children: [
        Text(trNow("✦ TaskEra Pro — active"),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w700,
                color: colors.textOrPlain(KaalColors.acc2), height: 1.3)),
        const Spacer(),
        Text(context.tr('Thanks for your support'),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w600,
                color: KaalTheme.of(context).colors.textOrPlain(colors.successFg), height: 1)),
      ]),
      SizedBox(height: 8),
      for (final s in ['✦ No ads', '✦ Earn coins', '✦ Redeem coins for goods', '✦ Unlimited AI features',
        '✦ Home screen widget', '✦ Export / share (PDF, image)', '✦ Pro badge + custom themes', '✦ Gmail deep sync'])
        feature(s),
      SizedBox(height: 10),
      Semantics(button: true, child: GestureDetector(
        onTap: _managePlaySubscription,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF5856D6), KaalColors.acc]),
            borderRadius: BorderRadius.circular(11),
          ),
          alignment: Alignment.center,
          child: Text(context.tr('Manage subscription'),
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w700,
                  color: Colors.white, height: 1)),
        ),
      )),
      SizedBox(height: 6),
      Semantics(button: true, child: GestureDetector(
        onTap: _restorePurchase,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
              color: colors.surf2,
              border: Border.all(width: 0.5, color: colors.bdr0),
              borderRadius: BorderRadius.circular(11)),
          alignment: Alignment.center,
          child: Text(context.tr('Restore purchase'),
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w600,
                  color: colors.textOrPlain(KaalColors.acc2), height: 1)),
        ),
      )),
    ];
  }

  // Deep-links to the platform's own subscription management, per Guideline
  // 3.1.1 — Kaal must not offer a custom cancellation/payment mechanism.
  Future<void> _managePlaySubscription() async {
    final uri = Platform.isIOS
        ? Uri.parse('https://apps.apple.com/account/subscriptions')
        : Uri.parse('https://play.google.com/store/account/subscriptions'
            '?package=com.port443.kaal');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.tr('Could not open subscription settings.'))));
      }
    }
  }

  Future<void> _restorePurchase() async {
    try {
      await ref.read(purchaseServiceProvider).restore();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.tr('Checking for past purchases…'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.tr('Restore failed. Please try again.'))));
      }
    }
  }

  Widget _sgrpLanguage(KaalColors colors, KaalSettingsState s, KaalSettingsNotifier n) {
    return _Sgrp(
      isOpen: _open == 20,
      onToggle: () => _toggle(20),
      iconBg: const Color(0x1F34AADC),
      iconSvg: _svgGlobe,
      iconColor: const Color(0xFF34AADC),
      title: AppL10n.of(context).languageLabel,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _SetCard(colors: colors, children: [
            _LangRow(colors: colors, selected: s.lang, onTap: n.setLang),
          ]),
        ]),
      ),
    );
  }

  Future<void> _handleWidgetEnable(
    BuildContext context, {
    required String name,
    required String selectedSize,
    required bool androidPinSupported,
  }) async {
    final platform = Theme.of(context).platform;
    if (platform == TargetPlatform.iOS) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(trfNow("Add {name}", {'name': name})),
          content: Text(
            trfNow("On iPhone, hold an empty Home Screen area, tap +, choose TaskEra, select {selectedSize}, then tap Add Widget. iOS requires you to place it from the widget picker.", {'selectedSize': selectedSize}),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('OK')),
          ],
        ),
      );
      return;
    }

    if (platform == TargetPlatform.android && androidPinSupported) {
      final requested = await DtnWidgetBridge.requestPin();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(requested
            ? trfNow("Add request sent. Confirm in the launcher, then resize it to {selectedSize}.", {'selectedSize': selectedSize})
            : trNow("Your launcher could not start the add request.")),
        behavior: SnackBarBehavior.floating,
      ));
    } else if (platform == TargetPlatform.android) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(trNow("This widget is not available on Android yet.")),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Widget _sgrpWidgets(KaalColors colors, KaalSettingsState s, KaalSettingsNotifier n) {
    const widgets = <(List<String>, String, List<String>)>[
      (['wgt_activeFocus', 'wgt_activeFocusLg'], 'Active Focus', ['Small', 'Medium', 'Large', 'Lock Screen']),
      (['wgt_topTask'], 'Top Task', ['Small']),
      (['wgt_habitStreak'], 'Habit Streak', ['Small']),
      (['wgt_focusTimer'], 'Focus Timer', ['Small']),
      (['wgt_todayTasks'], 'Today Tasks', ['Medium']),
      (['wgt_goalsProgress'], 'Goals Progress', ['Medium']),
      (['wgt_quadSummary'], 'Quad Summary', ['Medium']),
      (['wgt_dailyQuote'], 'Daily Quote', ['Medium']),
      (['wgt_todayCommand'], 'Today Command', ['Large']),
      (['wgt_todayCard', 'wgt_todayCardLock'], 'Today Card', ['Large', 'Lock Screen']),
      (['wgt_doThisNow', 'wgt_doThisNowLock'], 'Do This Task Now', ['Small', 'Medium', 'Large', 'Lock Screen']),
      (['wgt_nextEvent'], 'Next Event', ['Small']),
      (['wgt_todaySchedule'], "Today's Schedule", ['Medium']),
      (['wgt_habitCheck'], 'Habit Check', ['Small']),
      (['wgt_habitsToday'], 'Habits Today', ['Medium']),
      (['wgt_lastNote'], 'Last Note', ['Small']),
      (['wgt_recentNotes'], 'Recent Notes', ['Medium']),
      (['wgt_inboxSmall', 'wgt_inboxMed'], 'Inbox', ['Small', 'Medium']),
      (['wgt_checklist'], 'Checklist', ['Medium']),
      (['wgt_lockInline'], 'Lock Screen', ['Inline']),
    ];
    const sizes = ['Small', 'Medium', 'Large'];
    final preferredSize = sizes[s.widgetSize.clamp(0, sizes.length - 1).toInt()];
    return _Sgrp(
      isOpen: _open == 21,
      onToggle: () => _toggle(21),
      iconBg: const Color(0x1FFF9500),
      iconSvg: _svgGrid,
      iconColor: const Color(0xFFFF9500),
      title: context.tr('Home screen widgets'),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _SetCard(colors: colors, children: [
            VtRow(
              label: context.tr('Preferred widget size'),
              options: sizes,
              selected: s.widgetSize.clamp(0, sizes.length - 1).toInt(),
              colors: colors,
              onTap: n.setWidgetSize,
            ),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            for (var i = 0; i < widgets.length; i++) ...[
              _WidgetSettingRow(
                settingKeys: widgets[i].$1,
                label: widgets[i].$2,
                sizes: widgets[i].$3,
                preferredSize: preferredSize,
                colors: colors,
                onEnabled: (ctx, ref, selectedSize) => _handleWidgetEnable(
                  ctx,
                  name: widgets[i].$2,
                  selectedSize: selectedSize,
                  androidPinSupported: widgets[i].$1.contains('wgt_doThisNow'),
                ),
              ),
              if (i < widgets.length - 1)
                Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Text(
                Theme.of(context).platform == TargetPlatform.iOS
                    ? trNow("The size control sets your preference. iOS still requires adding each widget from its Home Screen picker.")
                    : trNow("Do This Task Now can request an Android launcher add; other widget designs are iPhone-only."),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily,
                    fontSize: 11, color: colors.ink3, height: 1.4),
              ),
            ),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            VtRow(
              label: context.tr('Widget style'),
              options: const ['Glass', 'Solid'],
              selected: s.sw('widgetGlass') ? 0 : 1,
              colors: colors,
              onTap: (i) => n.toggle('widgetGlass', i == 0),
            ),
            if (s.sw('widgetGlass')) ...[
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              DimSliderRow(
                label: trNow("Widget opacity"),
                lowGlyph: '○', highGlyph: '◼',
                value: s.widgetOpacity, colors: colors, onChanged: n.setWidgetOpacity,
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Text(
                context.tr(s.sw('widgetGlass')
                    ? trNow("Glass follows your phone's wallpaper colors and light or dark mode.")
                    : trNow("Solid uses the app's theme.")),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1.3),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _sgrpDisplay(KaalColors colors, KaalSettingsState s, KaalSettingsNotifier n) {
    const fonts       = ['System', 'Serif', 'Rounded', 'Mono', 'Caveat Brush', 'Finger Paint'];
    const fontSizes   = ['Sm', 'Md', 'Lg', 'XL'];
    const lineSpacings = ['Compact', 'Normal', 'Relaxed'];

    return _Sgrp(
      isOpen: _open == 1,
      onToggle: () => _toggle(1),
      iconBg: const Color(0x1F0A84FF),
      iconSvg: _svgMonitor,
      iconColor: KaalColors.acc2,
      title: AppL10n.of(context).display,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SetSec(AppL10n.of(context).themeAndAppearance, colors),
            _SetCard(colors: colors, children: [
              VtRow(label: AppL10n.of(context).themeAndAppearance, options: kThemeOptions, selected: s.theme,
                  colors: colors, onTap: n.setTheme),
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              DimSliderRow(value: s.appBrightness, colors: colors, onChanged: n.setAppBrightness,
                  lowGlyph: '○', highGlyph: '☀'),
              // Wallpaper exists only on Glass; Dark and Light are solid.
              if (KaalTheme.of(context).mode == KaalThemeMode.glass) ...[
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
                WallpaperPicker(selected: s.wallpaperIndex, onTap: n.setWallpaper, colors: colors),
                DimSliderRow(label: trNow("Wallpaper dim"), value: s.wallpaperDim, colors: colors, onChanged: n.setWallpaperDim),
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
                DimSliderRow(label: trNow("Glass opacity"), lowGlyph: '○', highGlyph: '◼',
                    value: s.glassOpacity, colors: colors, onChanged: n.setGlassOpacity),
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
                VtRow(label: trNow("Glass effect"), options: const ['Clear', 'Frosted'],
                    selected: s.sw('glassBlur') ? 1 : 0, colors: colors, onTap: (i) => n.toggle('glassBlur', i == 1)),
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
                // Temporary: compare the intro slides' background with the wallpaper.
                _SwRow(settingKey: 'slidesBg', label: 'Slides background', colors: colors),
              ],
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              VtRow(label: trNow("Text contrast"), options: const ['Standard', 'High'],
                  selected: s.sw('contrastText') ? 1 : 0, colors: colors, onTap: (i) => n.toggle('contrastText', i == 1)),
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              AccentSwatches(selected: s.accent, onTap: n.setAccent, colors: colors),
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              VtRow(label: trNow("Text style"), options: const ['Colored text', 'Plain text'],
                  selected: s.sw('plainText') ? 1 : 0, colors: colors, onTap: (i) => n.toggle('plainText', i == 1)),
            ]),
            _SetSec(AppL10n.of(context).typography, colors),
            _SetCard(colors: colors, children: [
              // 6 options with long names ("Caveat Brush", "Finger Paint") would
              // overflow a single _VtRow (equal-width Expanded cells) — split
              // into two balanced rows of 3 instead.
              VtRow(label: AppL10n.of(context).fontStyle, options: fonts.sublist(0, 3),
                  selected: s.font < 3 ? s.font : -1, colors: colors, onTap: n.setFont),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  for (int i = 3; i < fonts.length; i++)
                    Expanded(
                      child: Semantics(button: true, child: GestureDetector(
                        onTap: () => n.setFont(i),
                        child: Container(
                          margin: EdgeInsets.only(right: i < fonts.length - 1 ? 3 : 0, bottom: 8),
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          decoration: BoxDecoration(
                            color: s.font == i ? KaalColors.accBg : colors.surf2,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(width: 0.5,
                                color: s.font == i ? const Color(0x4D0A84FF) : colors.bdr0),
                          ),
                          child: Text(fonts[i], textAlign: TextAlign.center,
                              // Match _VtRow's size/weight exactly (10/w500) —
                              // this row previously used 12/w600, making these
                              // three buttons look bold and oversized next to
                              // System/Serif/Rounded above.
                              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: s.font == i ? colors.textOrPlain(KaalColors.acc2) : colors.ink3)),
                        ),
                      )),
                    ),
                ]),
              ),
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              VtRow(label: AppL10n.of(context).fontSizeLabel, options: fontSizes, selected: s.fontSize, colors: colors,
                  onTap: n.setFontSize),
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              VtRow(label: AppL10n.of(context).lineSpacing, options: lineSpacings, selected: s.lineSpacing, colors: colors,
                  onTap: n.setLineSpacing),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _sgrpTasks(KaalColors colors, KaalSettingsState s, KaalSettingsNotifier n) {
    const layouts = ['≡ List view', '⊞ 2×2 Quad'];
    const qnames  = ['Covey', 'Eisenhower'];

    return _Sgrp(
      isOpen: _open == 2,
      onToggle: () => _toggle(2),
      iconBg: const Color(0x1FF25022),
      iconSvg: _svgCheck,
      iconColor: KaalColors.q1,
      title: AppL10n.of(context).tasks,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(children: [
          _SetSec(AppL10n.of(context).tasksView, colors),
          _SetCard(colors: colors, children: [
            VtRow(label: AppL10n.of(context).layoutLabel, options: layouts, selected: s.layout, colors: colors,
                onTap: n.setLayout),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            VtRow(label: AppL10n.of(context).quadrantNames, options: qnames, selected: s.qnames, colors: colors,
                onTap: n.setQnames),
            Semantics(button: true, child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showEditQuadNames(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Row(children: [
                  Expanded(
                    child: Text(context.tr('Edit quadrant names'),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink2, height: 1)),
                  ),
                  Icon(Icons.edit_outlined, size: 14, color: colors.ink3),
                ]),
              ),
            )),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _SwRow(settingKey: 'quadColors', label: AppL10n.of(context).quadBgColors, colors: colors),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _SwRow(settingKey: 'listsGrid', label: AppL10n.of(context).showMyChecklists, colors: colors),
          ]),
        ]),
      ),
    );
  }

  Widget _sgrpTabs(KaalColors colors, KaalSettingsState s, KaalSettingsNotifier n) {
    final l = AppL10n.of(context);
    final rows = <(String, String)>[
      ('habits',   l.habitsTracker),
      ('calendar', l.calendarTab),
      ('notes',    l.notesTab),
      ('inbox',    l.inboxLabel),
    ];

    return _Sgrp(
      isOpen: _open == 3,
      onToggle: () => _toggle(3),
      iconBg: const Color(0x1F00BCD4),
      iconSvg: _svgTabs,
      iconColor: const Color(0xFF00BCD4),
      title: AppL10n.of(context).tabsLabel,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: _SetCard(colors: colors, children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _SwRow(settingKey: rows[i].$1, label: rows[i].$2, colors: colors),
          ],
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _SwRow(settingKey: 'navLabels', label: context.tr('Show tab titles'), colors: colors),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _SwRow(settingKey: 'navIcons', label: context.tr('Show tab icons'), colors: colors),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          VtRow(
            label: trNow("Handedness (checkbox side)"),
            options: const ['Right', 'Left'],
            selected: s.sw('leftHanded') ? 1 : 0,
            colors: colors,
            onTap: (i) => n.toggle('leftHanded', i == 1),
          ),
          if (!s.sw('navLabels') && !s.sw('navIcons'))
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Text(
                trNow("Enable at least icons or titles — tabs are invisible when both are off."),
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 11,
                  color: const Color(0xFFFF9500),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _sgrpFeatures(KaalColors colors, KaalSettingsState s, KaalSettingsNotifier n) {
    final l = AppL10n.of(context);
    final rows = <(String, String)>[
      ('scoreRec',   l.scoreRec),
      ('quoteSplash', l.quoteSplash),
      ('eodReflect', l.eodReflect),
      ('focusPeak',  l.peakCard),
      ('focusBrain', l.brainDumpCard),
    ];

    return _Sgrp(
      isOpen: _open == 4,
      onToggle: () => _toggle(4),
      iconWidget: Container(
        width: 24, height: 24,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF5856D6), KaalColors.acc]),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(child: SvgPicture.string(_svgStar.replaceAll('var(--c)', 'white'), width: 12, height: 12)),
      ),
      title: AppL10n.of(context).featuresAndSmart,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: _SetCard(colors: colors, children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _SwRow(settingKey: rows[i].$1, label: rows[i].$2, colors: colors),
            // When the end-of-day reflection is enabled, let the user pick the
            // hour it may appear (it only shows on app exit at/after this time).
            if (rows[i].$1 == 'eodReflect' && s.sw('eodReflect')) ...[
              Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              VtRow(
                label: l.eodReflectTime,
                options: _eodHourLabels,
                selected: _eodHourOptions.indexOf(_eodHour).clamp(0, _eodHourOptions.length - 1),
                colors: colors,
                onTap: (idx) {
                  final h = _eodHourOptions[idx];
                  AppLaunchPrefs.setEodHour(ref.read(sharedPreferencesProvider), h);
                  setState(() => _eodHour = h);
                },
              ),
            ],
          ],
        ]),
      ),
    );
  }

  Widget _sgrpCalInbox(KaalColors colors, KaalSettingsState s, KaalSettingsNotifier n, IntegrationsState integrations) {
    final gmailEnabled = ref.watch(gmailEnabledProvider);
    final calendarEnabled = ref.watch(calendarEnabledProvider);
    final inboxCount = ref.watch(inboxTasksProvider).value?.length ?? 0;
    return _Sgrp(
      isOpen: _open == 5,
      onToggle: () => _toggle(5),
      iconBg: const Color(0x1F0A84FF),
      iconSvg: _svgCal,
      iconColor: KaalColors.acc2,
      title: AppL10n.of(context).calendarAndInbox,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: _SetCard(colors: colors, children: [
          _NavRow(
              label: AppL10n.of(context).calendarSync,
              right: !calendarEnabled
                  ? 'Soon'
                  : (integrations.googleCalendarConnected ? AppL10n.of(context).connected : ''),
              rightColor: calendarEnabled ? colors.successFg : KaalColors.acc2,
              sub: integrations.googleCalendarConnected ? integrations.calendarEmail : null,
              colors: colors, onTap: () => context.push(KaalRoutes.calSync)),
          if (appleNotesSupported) ...[
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _NavRow(label: trNow("Apple Notes"), right: ref.watch(appleNotesProvider) ? 'On' : '',
                rightColor: colors.successFg, colors: colors, onTap: () => showAppleNotesSheet(context)),
          ],
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _NavRow(label: AppL10n.of(context).inboxLabel,
              right: inboxCount > 0 ? '$inboxCount new' : '',
              rightColor: KaalColors.warn,
              colors: colors, onTap: () {
                final router = GoRouter.of(context);
                WidgetsBinding.instance.addPostFrameCallback((_) => router.go(KaalRoutes.inbox));
              }),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _NavRow(label: AppL10n.of(context).gmailSync, right: gmailEnabled ? '' : 'Soon', rightColor: KaalColors.acc2,
              sub: integrations.gmailConnected ? integrations.gmailEmail : null,
              colors: colors, onTap: () => context.push(KaalRoutes.calGmail)),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _SwRow(settingKey: 'suggestTasks', label: AppL10n.of(context).suggestTasksInbox, colors: colors),
        ]),
      ),
    );
  }

  // Shows an API-key entry dialog for OpenAI and triggers connect.
  Future<void> _connectOpenAi() async {
    final colors = KaalTheme.of(context).colors;
    String key = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(context.tr('OpenAI API key'),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15,
                fontWeight: FontWeight.w600, color: Colors.white)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.tr('Enter your secret API key (sk-…). It powers all of TaskEra’s AI.'),
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                  color: colors.labelMuted)),
          SizedBox(height: 12),
          TextField(
            autofocus: true,
            onChanged: (v) => key = v,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                color: Colors.white),
            decoration: InputDecoration(
              hintText: 'sk-…',
              hintStyle: TextStyle(color: Color(0x40FFFFFF)),
              filled: true,
              fillColor: colors.bdr0,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr('Cancel'),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, color: colors.labelMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('Connect'),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily,
                    // Fixed-dark dialog — never colors.textOrPlain (resolves to
                    // near-black ink on light theme and disappears here).
                    color: colors.plainText ? Colors.white : KaalColors.acc2, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (confirmed == true && key.trim().isNotEmpty) {
      final ok =
          await ref.read(integrationsProvider.notifier).connectOpenAi(key.trim());
      if (mounted && !ok) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.tr('Invalid API key — check and try again')),
          duration: Duration(seconds: 2),
        ));
      }
    }
  }

  // Shows an API-key entry dialog for Claude (Anthropic) and triggers connect.
  Future<void> _connectAnthropic() async {
    final colors = KaalTheme.of(context).colors;
    String key = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(context.tr('Claude (Anthropic) API key'),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15,
                fontWeight: FontWeight.w600, color: Colors.white)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.tr('Enter your secret API key (sk-ant-…). It powers all of TaskEra’s AI.'),
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                  color: colors.labelMuted)),
          SizedBox(height: 12),
          TextField(
            autofocus: true,
            onChanged: (v) => key = v,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: Colors.white),
            decoration: InputDecoration(
              hintText: 'sk-ant-…',
              hintStyle: TextStyle(color: Color(0x40FFFFFF)),
              filled: true,
              fillColor: colors.bdr0,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr('Cancel'),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, color: colors.labelMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('Connect'),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily,
                    // Fixed-dark dialog — never colors.textOrPlain here either.
                    color: colors.plainText ? Colors.white : KaalColors.acc2, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (confirmed == true && key.trim().isNotEmpty) {
      final ok =
          await ref.read(integrationsProvider.notifier).connectAnthropic(key.trim());
      if (mounted && !ok) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.tr('Invalid API key — check and try again')),
          duration: Duration(seconds: 2),
        ));
      }
    }
  }

  final _aiKeysAnchor = GlobalKey();

  // Connect AI pops 'keys' when the user wants the API key rows instead.
  Future<void> _openConnectAi() async {
    final result = await context.push<String>(KaalRoutes.connectAi);
    if (result != 'keys' || !mounted) return;
    if (_open != 6) _toggle(6);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = _aiKeysAnchor.currentContext;
      if (anchor != null) {
        Scrollable.ensureVisible(anchor, duration: const Duration(milliseconds: 250));
      }
    });
  }

  Widget _sgrpIntegrations(KaalColors colors) {
    final integrations = ref.watch(integrationsProvider);
    final notifier     = ref.read(integrationsProvider.notifier);
    final disabled     = integrations.loading;

    VoidCallback? tap(bool connected, Future<void> Function() disconnect,
            Future<bool> Function() connect) =>
        disabled
            ? null
            : () async {
                if (connected) {
                  await disconnect();
                } else {
                  final ok = await connect();
                  if (mounted && !ok) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(
                          trNow("Could not connect — credentials not configured or connection cancelled"),
                          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                              color: Colors.white)),
                      backgroundColor: Color(0xFF1C1C1E),
                      duration: Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ));
                  }
                }
              };

    // Remote flag per integration (default OFF → row shows "Soon", connect
    // blocked). Flip a key in the Supabase `app_flags` table to enable one.
    bool fe(String k) => ref.watch(featureEnabledProvider(k));
    // Force "coming soon" when the flag is off, else keep the real status/tap.
    List<_IntStatus> gateS(List<String> keys, List<_IntStatus> st) =>
        [for (var i = 0; i < st.length; i++) fe(keys[i]) ? st[i] : _IntStatus.comingSoon];
    List<VoidCallback?> gateT(List<String> keys, List<String> names, List<VoidCallback?> tp) =>
        [for (var i = 0; i < tp.length; i++) fe(keys[i]) ? tp[i] : (() => _comingSoon(context, names[i]))];

    // Productivity: Notion, Todoist, Apple Reminders
    const pKeys = ['notion', 'todoist', 'apple_reminders'];
    const pNames = ['Notion', 'Todoist', 'Apple Reminders'];
    final productivityStatuses = gateS(pKeys, [
      integrations.notionConnected   ? _IntStatus.connected : _IntStatus.connect,
      integrations.todoistConnected  ? _IntStatus.connected : _IntStatus.connect,
      _IntStatus.connect, // Apple Reminders — native, coming soon
    ]);
    final productivityTaps = gateT(pKeys, pNames, <VoidCallback?>[
      tap(integrations.notionConnected,
          notifier.disconnectNotion, notifier.connectNotion),
      tap(integrations.todoistConnected,
          notifier.disconnectTodoist, notifier.connectTodoist),
      () => _comingSoon(context, 'Apple Reminders'),
    ]);

    // Work & Corporate: Slack, Jira, Asana, Linear, Microsoft Teams, GitHub
    const wKeys = ['slack', 'jira', 'asana', 'linear', 'teams', 'github'];
    const wNames = ['Slack', 'Jira', 'Asana', 'Linear', 'Microsoft Teams', 'GitHub'];
    final workStatuses = gateS(wKeys, [
      integrations.slackConnected    ? _IntStatus.connected : _IntStatus.connect,
      integrations.jiraConnected     ? _IntStatus.connected : _IntStatus.connect,
      integrations.asanaConnected    ? _IntStatus.connected : _IntStatus.connect,
      integrations.linearConnected   ? _IntStatus.connected : _IntStatus.connect,
      integrations.microsoftConnected? _IntStatus.connected : _IntStatus.connect,
      integrations.githubConnected   ? _IntStatus.connected : _IntStatus.connect,
    ]);
    final workTaps = gateT(wKeys, wNames, <VoidCallback?>[
      tap(integrations.slackConnected,
          notifier.disconnectSlack,    notifier.connectSlack),
      tap(integrations.jiraConnected,
          notifier.disconnectJira,     notifier.connectJira),
      tap(integrations.asanaConnected,
          notifier.disconnectAsana,    notifier.connectAsana),
      tap(integrations.linearConnected,
          notifier.disconnectLinear,   notifier.connectLinear),
      tap(integrations.microsoftConnected,
          notifier.disconnectMicrosoft, notifier.connectMicrosoft),
      tap(integrations.githubConnected,
          notifier.disconnectGitHub,   notifier.connectGitHub),
    ]);

    // Calendar & Email: Google Calendar, Gmail · Outlook/iCloud (unbuilt)
    const cKeys = ['calendar', 'gmail', 'outlook', 'icloud'];
    const cNames = ['Google Calendar', 'Gmail', 'Outlook / Hotmail', 'iCloud Mail'];
    final calEmailStatuses = gateS(cKeys, [
      integrations.googleCalendarConnected ? _IntStatus.connected : _IntStatus.connect,
      integrations.gmailConnected          ? _IntStatus.active    : _IntStatus.connect,
      _IntStatus.comingSoon, // Outlook / Hotmail
      _IntStatus.comingSoon, // iCloud Mail
    ]);
    final calEmailTaps = gateT(cKeys, cNames, <VoidCallback?>[
      tap(integrations.googleCalendarConnected,
          notifier.disconnectCalendar,
          () async => await confirmGoogleAccess(context, GoogleAccess.calendar) &&
              await notifier.connectGoogleCalendar()),
      tap(integrations.gmailConnected,
          notifier.disconnectGmail,
          () async => await confirmGoogleAccess(context, GoogleAccess.gmail) &&
              await notifier.connectGmail()),
      () => _comingSoon(context, 'Outlook / Hotmail'),
      () => _comingSoon(context, 'iCloud Mail'),
    ]);

    // AI Assistants: ChatGPT/OpenAI, Claude/Anthropic (bring-your-own-key)
    const aiKeys = ['openai', 'anthropic'];
    const aiNames = ['ChatGPT / OpenAI', 'Claude / Anthropic'];
    final aiStatuses = gateS(aiKeys, [
      integrations.openAiConnected ? _IntStatus.connected : _IntStatus.connect,
      integrations.anthropicConnected ? _IntStatus.connected : _IntStatus.connect,
    ]);
    final aiTaps = gateT(aiKeys, aiNames, <VoidCallback?>[
      disabled
          ? null
          : integrations.openAiConnected
              ? () => notifier.disconnectOpenAi()
              : _connectOpenAi,
      disabled
          ? null
          : integrations.anthropicConnected
              ? () => notifier.disconnectAnthropic()
              : _connectAnthropic,
    ]);

    return _Sgrp(
      isOpen: _open == 6,
      onToggle: () => _toggle(6),
      iconWidget: Container(
        width: 24, height: 24,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF5856D6), KaalColors.acc]),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(child: SvgPicture.string(_svgLink, width: 12, height: 12)),
      ),
      title: AppL10n.of(context).integrationsLabel,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _IntStatusPill(colors: colors),
          SizedBox(height: 12),
          _IntSection(label: context.tr('Productivity'), services: _intProductivity, colors: colors,
              onTaps: productivityTaps, liveStatuses: productivityStatuses),
          SizedBox(height: 10),
          _IntSection(label: context.tr('Work & Corporate'), services: _intWork, colors: colors,
              onTaps: workTaps, liveStatuses: workStatuses),
          SizedBox(height: 10),
          _IntSection(label: context.tr('Calendar & Email'), services: _intCalEmail, colors: colors,
              onTaps: calEmailTaps, liveStatuses: calEmailStatuses),
          SizedBox(height: 10),
          KeyedSubtree(
            key: _aiKeysAnchor,
            child: _IntSection(label: trNow("AI Assistants"), services: _intAi, colors: colors,
                onTaps: aiTaps, liveStatuses: aiStatuses),
          ),
          SizedBox(height: 6),
          _SetCard(colors: colors, children: [
            _NavRow(label: trNow("Connect AI"), right: '›', rightColor: colors.ink3,
                colors: colors, onTap: _openConnectAi),
          ]),
          SizedBox(height: 10),
          _IntHowCard(colors: colors),
        ]),
      ),
    );
  }

  Widget _sgrpSyncData(KaalColors colors) {
    return _Sgrp(
      isOpen: _open == 7,
      onToggle: () => _toggle(7),
      iconBg: const Color(0x1F7FBA00),
      iconSvg: _svgSync,
      iconColor: colors.successFg,
      title: AppL10n.of(context).syncAndData,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: _SetCard(colors: colors, children: [
          _NavRow(label: AppL10n.of(context).realTimeSync, right: 'Soon', rightColor: colors.ink3,
              colors: colors, onTap: () => _comingSoon(context, 'Real-time sync details')),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _SwRow(settingKey: 'cloudSync', label: AppL10n.of(context).cloudSync, colors: colors),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _NavRow(label: AppL10n.of(context).connectedDevices, right: 'Soon', rightColor: colors.ink3,
              colors: colors, onTap: () => _comingSoon(context, 'Connected devices')),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _NavRow(label: AppL10n.of(context).backUpNow, right: 'Soon',
              rightColor: colors.ink3, colors: colors, onTap: () => _comingSoon(context, 'Backup')),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _NavRow(label: AppL10n.of(context).exportJson, right: '›', rightColor: colors.ink3,
              colors: colors, onTap: () => _exportJson(context)),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _NavRow(label: AppL10n.of(context).activityLog, right: '›', rightColor: colors.ink3,
              colors: colors, onTap: () => context.push(KaalRoutes.activityLogs)),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _NavRow(label: AppL10n.of(context).studentMode, right: '›', rightColor: colors.ink3,
              colors: colors, onTap: () => context.push(KaalRoutes.studentMode)),
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _NavRow(label: trNow("Connect AI"), right: '›', rightColor: colors.ink3,
              colors: colors, onTap: _openConnectAi),
        ]),
      ),
    );
  }

  Widget _sgrpNotifications(KaalColors colors, KaalSettingsState s, KaalSettingsNotifier n) {
    final l = AppL10n.of(context);

    final categories = <(String, String, String)>[
      ('notifTasks',    'Task reminders',         'Due dates · morning briefing · overdue digest'),
      ('notifHabits',   'Habit reminders',         'Daily check-in · streak at risk alert'),
      ('notifGoals',    'Goal check-ins',           'Weekly review · deadline warnings'),
      ('notifCalendar', 'Calendar alerts',          '15-min event reminders'),
      ('notifInbox',    'Inbox digest',             'Daily action items summary'),
      ('notifFocus',    'Focus & Pomodoro',         'Weekly review reminder'),
    ];

    final alerts = <(String, String)>[
      ('q1Alert',   l.q1UrgentAlerts),
      ('q2Nudge',   l.q2DailyNudge),
      ('reminders', l.taskReminders),
      ('overload',  l.q1OverloadWarning),
      ('q2Neglect', l.q2NeglectNudge),
    ];

    return _Sgrp(
      isOpen: _open == 8,
      onToggle: () => _toggle(8),
      iconBg: const Color(0x1FFF6B6B),
      iconSvg: _svgBell,
      iconColor: KaalColors.warn,
      title: AppL10n.of(context).notificationsLabel,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(children: [
          _SetSec(context.tr('Channels'), colors),
          _SetCard(colors: colors, children: [
            for (int i = 0; i < categories.length; i++) ...[
              if (i > 0) Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              _NotifSwRow(
                settingKey: categories[i].$1,
                label: categories[i].$2,
                sub: categories[i].$3,
                colors: colors,
                afterChange: _rescheduleAfterToggle,
              ),
            ],
          ]),
          _SetSec(context.tr('Smart Alerts'), colors),
          _SetCard(colors: colors, children: [
            for (int i = 0; i < alerts.length; i++) ...[
              if (i > 0) Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              _SwRow(settingKey: alerts[i].$1, label: alerts[i].$2, colors: colors),
            ],
          ]),
          _SetSec(context.tr('Do The Next'), colors),
          _SetCard(colors: colors, children: [
            _SwRow(settingKey: 'dtnNotif', label: context.tr('Ongoing "Do The Next" card'), colors: colors),
            Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
            _SwRow(settingKey: 'dtnLockScreen', label: context.tr('Show on lock screen'), colors: colors),
          ]),
          _SetSec(context.tr('Quick Actions'), colors),
          _SetCard(colors: colors, children: [
            _NotifSwRow(
              settingKey: 'notifQuickActions',
              label: context.tr('Check off from notifications'),
              sub: context.tr('Mark done / check in right from the notification — also works from a paired Apple Watch or Wear OS'),
              colors: colors,
              afterChange: _rescheduleAfterToggle,
            ),
          ]),
        ]),
      ),
    );
  }
}

// ── Reusable section widgets ──────────────────────────────────────────────────

class _Sgrp extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onToggle;
  final Color? headerColor;
  final Color? iconBg;
  final String? iconSvg;
  final Color? iconColor;
  final Widget? iconWidget;
  final Widget? titleWidget;
  final String? title;
  final Widget? badge;
  final Widget body;

  const _Sgrp({
    required this.isOpen,
    required this.onToggle,
    required this.body,
    this.headerColor,
    this.iconBg,
    this.iconSvg,
    this.iconColor,
    this.iconWidget,
    this.titleWidget,
    this.title,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    Widget ico = iconWidget ?? Container(
      width: 24, height: 24,
      decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(6)),
      child: Center(
        child: SvgPicture.string(
          (iconSvg ?? '').replaceAll('var(--c)', _hexOf(iconColor ?? Colors.white)),
          width: 12, height: 12,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(button: true, child: GestureDetector(
          onTap: onToggle,
          child: Container(
            color: headerColor ?? Colors.transparent,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(children: [
              ico,
              SizedBox(width: 8),
              Expanded(
                child: titleWidget ?? Text(context.tr(title ?? ''),
                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                        fontWeight: FontWeight.w600, color: colors.ink, height: 1)),
              ),
              if (badge != null) ...[badge!, SizedBox(width: 6)],
              AnimatedRotation(
                turns: isOpen ? 0.25 : 0,
                duration: const Duration(milliseconds: 200),
                child: Text('›', style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 19,
                    color: colors.ink3, height: 1)),
              ),
            ]),
          ),
        )),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          child: isOpen ? body : const SizedBox.shrink(),
        ),
        Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
      ],
    );
  }

  String _hexOf(Color c) =>
      '#${(c.r * 255).round().toRadixString(16).padLeft(2, '0')}${(c.g * 255).round().toRadixString(16).padLeft(2, '0')}${(c.b * 255).round().toRadixString(16).padLeft(2, '0')}';
}

class _SetSec extends StatelessWidget {
  final String label;
  final KaalColors colors;
  const _SetSec(this.label, this.colors);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 0, 4),
      child: Text(context.tr(label).toUpperCase(),
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
              fontWeight: FontWeight.w600, color: colors.ink3, letterSpacing: 0.5, height: 1)),
    );
  }
}

class _SetCard extends StatelessWidget {
  final KaalColors colors;
  final List<Widget> children;
  const _SetCard({required this.colors, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(width: 0.5, color: colors.bdr),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

// Paragraph text for the About & Legal group (mirrors the old subscreen style).
class _AboutPara extends StatelessWidget {
  final String text;
  final KaalColors colors;
  final bool strong;
  const _AboutPara(this.text, this.colors, {this.strong = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Text(trNow(text),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
                letterSpacing: strong ? 0.3 : 0,
                color: strong ? colors.ink2 : colors.ink3, height: 1.6)),
      );
}

class _WidgetSettingRow extends ConsumerWidget {
  final List<String> settingKeys;
  final String label;
  final List<String> sizes;
  final String preferredSize;
  final KaalColors colors;
  final Future<void> Function(BuildContext, WidgetRef, String)? onEnabled;

  const _WidgetSettingRow({
    required this.settingKeys,
    required this.label,
    required this.sizes,
    required this.preferredSize,
    required this.colors,
    this.onEnabled,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(kaalSettingsProvider);
    final enabled = settingKeys.every(settings.sw);
    final appliesPreferred = sizes.contains(preferredSize);
    final selectedSize = appliesPreferred ? preferredSize : sizes.first;
    final sizeCaption = appliesPreferred
        ? trfNow('Sizes: {sizes}', {'sizes': sizes.map(trNow).join(' · ')})
        : '${trfNow('Sizes: {sizes}', {'sizes': sizes.map(trNow).join(' · ')})} · ${trfNow('Uses {size}', {'size': trNow(selectedSize)})}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(trNow(label),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily,
                    fontSize: 13, color: colors.ink, height: 1)),
            const SizedBox(height: 3),
            Text(trNow(sizeCaption),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily,
                    fontSize: 11, color: colors.ink3, height: 1.25)),
          ]),
        ),
        const SizedBox(width: 8),
        _Sw(
          value: enabled,
          onChanged: (value) {
            final notifier = ref.read(kaalSettingsProvider.notifier);
            for (final key in settingKeys) {
              notifier.toggle(key, value);
            }
            if (value) onEnabled?.call(context, ref, selectedSize);
          },
        ),
      ]),
    );
  }
}

class _SwRow extends ConsumerWidget {
  final String settingKey;
  final String label;
  final KaalColors colors;
  const _SwRow({required this.settingKey, required this.label, required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(kaalSettingsProvider.select((s) => s.sw(settingKey)));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      child: Row(children: [
        Expanded(child: Text(context.tr(label),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink, height: 1))),
        _Sw(
          value: value,
          onChanged: (v) {
            ref.read(kaalSettingsProvider.notifier).toggle(settingKey, v);
          },
        ),
      ]),
    );
  }
}

class _NotifSwRow extends ConsumerWidget {
  final String settingKey;
  final String label;
  final String sub;
  final KaalColors colors;
  final Future<void> Function()? afterChange;
  const _NotifSwRow({
    required this.settingKey, required this.label, required this.sub,
    required this.colors, this.afterChange,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(kaalSettingsProvider.select((s) => s.sw(settingKey)));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr(label),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                    color: colors.ink, height: 1)),
            SizedBox(height: 3),
            Text(context.tr(sub),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                    color: colors.ink3, height: 1.3)),
          ]),
        ),
        SizedBox(width: 10),
        _Sw(
          value: value,
          onChanged: (v) {
            ref.read(kaalSettingsProvider.notifier).toggle(settingKey, v);
            afterChange?.call();
          },
        ),
      ]),
    );
  }
}

class _NavRow extends StatelessWidget {
  final String label;
  final String right;
  final Color rightColor;
  final KaalColors colors;
  final VoidCallback onTap;
  final String? sub; // second line, e.g. the connected account
  const _NavRow({required this.label, required this.right, required this.rightColor,
    required this.colors, required this.onTap, this.sub});

  @override
  Widget build(BuildContext context) {
    return Semantics(button: true, child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr(label),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink, height: 1)),
            if (sub != null) Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1.2)),
            ),
          ])),
          Text(context.tr(right),
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: KaalTheme.of(context).colors.textOrPlain(rightColor), height: 1)),
          if (right != '›') ...[
            SizedBox(width: 4),
            Text('›', style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, color: colors.ink3, height: 1)),
          ],
        ]),
      ),
    ));
  }
}

class _LangRow extends StatefulWidget {
  final KaalColors colors;
  final int selected;
  final ValueChanged<int> onTap;
  const _LangRow({required this.colors, required this.selected, required this.onTap});

  @override
  State<_LangRow> createState() => _LangRowState();
}

class _LangRowState extends State<_LangRow> {
  Widget _chip(int idx, String label) {
    final sel = widget.selected == idx;
    return Semantics(button: true, child: GestureDetector(
      onTap: () => widget.onTap(idx),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        decoration: BoxDecoration(
          color: sel ? KaalColors.accBg : widget.colors.surf2,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(width: 0.5,
              color: sel ? const Color(0x4D0A84FF) : widget.colors.bdr0),
        ),
        child: Text(context.tr(label), style: TextStyle(
          fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w600,
          color: sel ? KaalColors.acc2 : widget.colors.ink3,
          height: 1,
        )),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Wrap(
        spacing: 4, runSpacing: 4,
        children: [
          for (int i = 0; i < kLanguages.length; i++) _chip(i, kLanguages[i].$2),
        ],
      ),
    );
  }
}

// ── Integration section widgets ───────────────────────────────────────────────

class _IntStatusPill extends ConsumerWidget {
  final KaalColors colors;
  const _IntStatusPill({required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(integrationsProvider);
    final count = (s.googleCalendarConnected ? 1 : 0) +
        (s.gmailConnected       ? 1 : 0) +
        (s.microsoftConnected   ? 1 : 0) +
        (s.notionConnected      ? 1 : 0) +
        (s.todoistConnected     ? 1 : 0) +
        (s.slackConnected       ? 1 : 0) +
        (s.jiraConnected        ? 1 : 0) +
        (s.asanaConnected       ? 1 : 0) +
        (s.linearConnected      ? 1 : 0) +
        (s.githubConnected      ? 1 : 0) +
        (s.openAiConnected      ? 1 : 0);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0x14159121),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(width: 0.5, color: const Color(0x409FCD44)),
      ),
      child: Row(children: [
        s.loading
            ? SizedBox(
                width: 18, height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: colors.successFg))
            : Icon(Icons.check_rounded, color: colors.successFg, size: 18),
        SizedBox(width: 8),
        Text(trNowN(count, "{n} integration active", "{n} integrations active"),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                fontWeight: FontWeight.w600, color: KaalTheme.of(context).colors.textOrPlain(colors.successFg), height: 1)),
        const Spacer(),
        Text(count == 0 ? trNow("None connected") : trNow("Syncing"),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3, height: 1)),
      ]),
    );
  }
}

class _IntSection extends StatelessWidget {
  final String label;
  final List<_IntService> services;
  final KaalColors colors;
  final List<VoidCallback?>? onTaps;
  final List<_IntStatus?>? liveStatuses;
  const _IntSection({required this.label, required this.services, required this.colors,
      this.onTaps, this.liveStatuses});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 6, left: 2),
        child: Text(context.tr(label).toUpperCase(),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                fontWeight: FontWeight.w700, letterSpacing: 0.5,
                color: colors.ink3, height: 1)),
      ),
      Container(
        decoration: BoxDecoration(
          color: colors.surf2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(width: 0.5, color: colors.bdr),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int i = 0; i < services.length; i++) ...[
              if (i > 0) Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
              _IntServiceRow(
                service: services[i], colors: colors,
                isFirst: i == 0, isLast: i == services.length - 1,
                onTap: onTaps != null && i < onTaps!.length ? onTaps![i] : null,
                liveStatus: liveStatuses != null && i < liveStatuses!.length
                    ? liveStatuses![i]
                    : null,
              ),
            ],
          ],
        ),
      ),
    ]);
  }
}

class _IntServiceRow extends StatelessWidget {
  final _IntService service;
  final KaalColors colors;
  final bool isFirst;
  final bool isLast;
  final VoidCallback? onTap;
  final _IntStatus? liveStatus;
  const _IntServiceRow({required this.service, required this.colors,
      required this.isFirst, required this.isLast, this.onTap, this.liveStatus});

  @override
  Widget build(BuildContext context) {
    final effectiveStatus = liveStatus ?? service.status;
    final isHighlighted = effectiveStatus == _IntStatus.active;

    return Semantics(button: true, child: GestureDetector(
      onTap: onTap ?? () {},
      child: Container(
        decoration: BoxDecoration(
          color: isHighlighted ? KaalColors.accBg : Colors.transparent,
          borderRadius: BorderRadius.vertical(
            top: isFirst ? const Radius.circular(9) : Radius.zero,
            bottom: isLast ? const Radius.circular(9) : Radius.zero,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(children: [
          Container(
            width: 26, height: 26,
            decoration: BoxDecoration(
              color: service.name == 'Google Calendar'
                  ? Colors.white
                  : service.iconBg,
              borderRadius: BorderRadius.circular(6),
              border: service.name == 'Google Calendar'
                  ? Border.all(width: 0.5, color: colors.bdr0)
                  : null,
            ),
            child: Center(child: SvgPicture.string(service.iconSvg, width: 14, height: 14)),
          ),
          SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(service.name,
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                      color: isHighlighted ? KaalColors.acc2 : colors.ink, height: 1)),
              SizedBox(height: 3),
              Text(context.tr(service.sub),
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                      color: colors.ink3, height: 1.3)),
            ]),
          ),
          SizedBox(width: 8),
          _IntStatusBadge(status: effectiveStatus, colors: colors),
        ]),
      ),
    ));
  }
}

class _IntStatusBadge extends StatelessWidget {
  final _IntStatus status;
  final KaalColors colors;
  const _IntStatusBadge({required this.status, required this.colors});

  @override
  Widget build(BuildContext context) {
    if (status == _IntStatus.connected || status == _IntStatus.active) {
      return Container(
        padding: const EdgeInsets.fromLTRB(7, 3, 7, 3),
        decoration: BoxDecoration(
          color: const Color(0x1F9FCD44),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(status == _IntStatus.connected ? trNow("Connected") : trNow("Active"),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                fontWeight: FontWeight.w600, color: KaalTheme.of(context).colors.textOrPlain(colors.successFg), height: 1)),
      );
    }
    if (status == _IntStatus.comingSoon) {
      return Container(
        padding: const EdgeInsets.fromLTRB(7, 3, 7, 3),
        decoration: BoxDecoration(
          color: colors.surf2,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(context.tr('Soon'), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
            fontWeight: FontWeight.w600, color: colors.ink3, height: 1)),
      );
    }
    return Text('${AppL10n.of(context).connect} ›',
        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1));
  }
}

class _IntHowCard extends StatelessWidget {
  final KaalColors colors;
  _IntHowCard({required this.colors});

  @override
  Widget build(BuildContext context) {
    final steps = [
      trNow("Connect your work tool — TaskEra reads tasks/issues assigned to you"),
      'AI scores each item and suggests Q1/Q2/Q3/Q4 based on deadline + importance',
      trNow("You confirm — task lands in the right quadrant with full context from source"),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      decoration: BoxDecoration(
        color: KaalColors.accBg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(width: 0.5, color: const Color(0x330A84FF)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(trNow("✦ How integrations work"),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                fontWeight: FontWeight.w700, letterSpacing: 0.4,
                color: colors.textOrPlain(KaalColors.acc2), height: 1)),
        SizedBox(height: 10),
        for (int i = 0; i < steps.length; i++) ...[
          if (i > 0) SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 16, height: 16,
              decoration: const BoxDecoration(color: KaalColors.acc, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text('${i + 1}',
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                      fontWeight: FontWeight.w700, color: Colors.white, height: 1)),
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(trNow(steps[i]),
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                      color: colors.ink2, height: 1.5)),
            ),
          ]),
        ],
      ]),
    );
  }
}

// ── Custom toggle ─────────────────────────────────────────────────────────────

class _Sw extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  const _Sw({required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final sw = kaalSwitchColors(KaalTheme.of(context).colors, value);
    return Semantics(toggled: value, child: GestureDetector(
      onTap: () => onChanged?.call(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 32, height: 17,
        decoration: BoxDecoration(
          color: sw.track,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(width: 1, color: sw.border),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 13, height: 13,
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: sw.thumb,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    ));
  }
}

/// Gradient "✦ PRO" chip, shared by the Pro and Marketplace section headers.
Widget _proBadge(BuildContext context) => Container(
      padding: const EdgeInsets.fromLTRB(7, 2, 7, 2),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF5856D6), KaalColors.acc]),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(trNow("✦ PRO"),
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, fontWeight: FontWeight.w700,
              color: Colors.white, height: 1)),
    );
