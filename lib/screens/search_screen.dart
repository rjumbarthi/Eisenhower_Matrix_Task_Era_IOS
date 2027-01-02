import 'package:flutter/material.dart';
import '../widgets/swipe_nav.dart';
import '../l10n/app_l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../blocker/blocker_provider.dart';
import '../data/database.dart' show Task, Note, Habit, KaalDatabase, DbRow, DbProperty;
import '../data/models/note_block.dart';
import '../data/models/db_models.dart';
import '../data/providers/tasks_provider.dart';
import '../data/providers/notes_provider.dart';
import '../data/providers/habits_provider.dart';
import '../data/providers/databases_provider.dart';
import '../routing/routes.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import '../util/input_limits.dart';
import '../widgets/add_back_button.dart';
import '../widgets/quick_capture_bar.dart';
import '../l10n/now.dart';

// ── Result model ──────────────────────────────────────────────────────────────

class _Result {
  const _Result({
    required this.kind,
    required this.title,
    required this.sub,
    required this.route,
  });
  final String kind;   // 'Task' | 'Note' | 'Habit' | 'DB' | 'Setting'
  final String title;
  final String sub;
  final String route;
}

// ── Screen ────────────────────────────────────────────────────────────────────

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _ctrl = TextEditingController();
  int _filter = 0;
  String _query = '';

  static const _filters = ['All', 'Tasks', 'Notes', 'Habits', 'Databases', 'Settings'];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<_Result> _buildResults(
    List<Task> tasks,
    List<Note> notes,
    List<Habit> habits,
    List<KaalDatabase> databases,
    List<DbRow> dbRows,
    List<DbProperty> dbProps,
  ) {
    final q = _query.toLowerCase();
    final results = <_Result>[];

    if (_filter == 0 || _filter == 1) {
      for (final t in tasks) {
        if (t.title.toLowerCase().contains(q)) {
          results.add(_Result(
            kind: 'Task',
            title: t.title,
            sub: 'Q${t.quadrant}${t.isDone ? ' · Done' : ''}',
            route: KaalRoutes.tasks,
          ));
        }
      }
    }

    if (_filter == 0 || _filter == 2) {
      for (final n in notes) {
        final plain = BlockDocument.plainTextOf(n.body).replaceAll('\n', ' ');
        if (n.title.toLowerCase().contains(q) ||
            plain.toLowerCase().contains(q)) {
          results.add(_Result(
            kind: 'Note',
            title: n.title,
            sub: plain.length > 60 ? '${plain.substring(0, 60)}…' : plain,
            route: '${KaalRoutes.notesEditor}/${n.id}',
          ));
        }
      }
    }

    if (_filter == 0 || _filter == 3) {
      for (final h in habits) {
        if (h.name.toLowerCase().contains(q)) {
          results.add(_Result(
            kind: 'Habit',
            title: '${h.emoji} ${h.name}',
            sub: h.frequencyLabel,
            route: KaalRoutes.habits,
          ));
        }
      }
    }

    if (_filter == 0 || _filter == 4) {
      // Resolve each database's name and its title property (lowest sortOrder).
      final dbName = {for (final d in databases) d.id: d.name};
      final titleProp = <int, DbProperty>{};
      for (final p in dbProps) {
        final cur = titleProp[p.databaseId];
        if (cur == null || p.sortOrder < cur.sortOrder) titleProp[p.databaseId] = p;
      }
      for (final row in dbRows) {
        final cells = decodeCells(row);
        // Search across all cell values plus the row's title.
        final haystack = cells.values.map((v) => v.toString()).join(' ').toLowerCase();
        final tp = titleProp[row.databaseId];
        final title = tp == null ? '' : cellDisplay(cells[tp.id], propTypeOf(tp));
        if (haystack.contains(q) || title.toLowerCase().contains(q)) {
          results.add(_Result(
            kind: 'DB',
            title: title.isEmpty ? 'Untitled' : title,
            sub: trfNow('in {name}', {'name': dbName[row.databaseId] ?? trNow('database')}),
            route: '${KaalRoutes.databases}/${row.databaseId}',
          ));
        }
      }
    }

    return results;
  }

  // Every setting by name, under the group that holds it. Matches the name as
  // shown and, for those written in English here, the English one too.
  List<_Result> _settingResults() {
    final q = _query.toLowerCase();
    final l = AppL10n.of(context);
    final t = context.tr;
    (String, String) en(String s) => (t(s), s);
    (String, String) own(String s) => (s, s);
    String section(int n) => '${KaalRoutes.settings}?open=$n';

    final groups = <(String, (String, String), List<(String, String)>)>[
      (section(20), own(l.languageLabel), []),
      (section(1), own(l.display), [
        own(l.themeAndAppearance), own(l.fontStyle),
        own(l.fontSizeLabel), own(l.lineSpacing), en('Wallpaper'), en('Wallpaper dim'),
        en('Glass opacity'), en('Glass effect'), en('Slides background'),
        en('Text contrast'), en('Text style'), en('Brightness'),
      ]),
      (section(3), own(l.tabsLabel), [
        en('Show tab titles'), en('Show tab icons'), en('Handedness (checkbox side)'),
      ]),
      (section(2), own(l.tasks), [
        own(l.layoutLabel), own(l.quadrantNames), own(l.quadBgColors), own(l.showMyChecklists),
      ]),
      (section(5), own(l.calendarAndInbox), [
        en('Apple Notes'), own(l.calendarSync), own(l.inboxLabel), own(l.gmailSync),
        own(l.suggestTasksInbox),
      ]),
      (section(4), own(l.featuresAndSmart), [
        own(l.scoreRec), own(l.quoteSplash), own(l.eodReflect), own(l.eodReflectTime),
        own(l.peakCard), own(l.brainDumpCard),
      ]),
      (section(8), own(l.notificationsLabel), [
        en('Task reminders'), en('Habit reminders'), en('Goal check-ins'),
        en('Calendar alerts'), en('Inbox digest'), en('Focus & Pomodoro'),
        own(l.q1UrgentAlerts), own(l.q2DailyNudge), own(l.q1OverloadWarning),
        own(l.q2NeglectNudge), en('Ongoing "Do The Next" card'), en('Show on lock screen'),
        en('Check off from notifications'),
      ]),
      (section(6), own(l.integrationsLabel), [en('Connect AI'), en('AI Assistants')]),
      (section(21), en('Home screen widgets'), [
        en('Preferred widget size'), en('Widget style'), en('Widget opacity'),
      ]),
      (section(7), own(l.syncAndData), [
        own(l.realTimeSync), own(l.cloudSync), own(l.connectedDevices), own(l.backUpNow),
        own(l.exportJson), own(l.activityLog), own(l.studentMode),
      ]),
      (section(10), en('Support & Help'), [
        en('Message from Founder to you'), en('Message the team'), en('Help & Info'),
      ]),
      (section(9), en('About & Legal'), [
        en('Guided tour'), en('Report a bug · Request a feature'), en('Terms of Service'),
        en('Privacy Policy'), en('Copyright & Licenses'), en('Data, Permissions & Ads'),
        en('Ad privacy choices'), en('Share usage analytics'), en('Account & data deletion'),
      ]),
      (KaalRoutes.rewards, en('Marketplace'), []),
      if (ref.watch(blockerVisibleProvider)) (KaalRoutes.blocker, en('App blocker'), []),
    ];

    bool hit((String, String) name) =>
        name.$1.toLowerCase().contains(q) || name.$2.toLowerCase().contains(q);
    return [
      for (final (route, group, rows) in groups) ...[
        if (hit(group)) _Result(kind: 'Setting', title: group.$1, sub: l.settings, route: route),
        // With nothing typed, only the groups are listed.
        if (q.isNotEmpty)
          for (final row in rows)
            if (hit(row)) _Result(kind: 'Setting', title: row.$1, sub: group.$1, route: route),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors  = KaalTheme.of(context).colors;
    final tasks   = ref.watch(allTasksProvider).value ?? [];
    final notes   = ref.watch(notesProvider).value ?? [];
    final habits  = ref.watch(habitsProvider).value ?? [];
    final dbs     = ref.watch(databasesProvider).value ?? [];
    final dbRows  = ref.watch(allDbRowsProvider).value ?? [];
    final dbProps = ref.watch(allDbPropertiesProvider).value ?? [];
    final results = [
      if (_query.isNotEmpty) ..._buildResults(tasks, notes, habits, dbs, dbRows, dbProps),
      // The Settings chip lists its groups before anything is typed.
      if (_filter == 5 || (_filter == 0 && _query.isNotEmpty)) ..._settingResults(),
    ];

    return TabSwipe(
      index: _filter,
      count: _filters.length,
      onIndex: (i) => setState(() => _filter = i),
      child: ListView(      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        const QuickCaptureBar(),
        const SizedBox(height: 12),
        Row(
          children: [
            AddBackButton(
              onTap: () =>
                  context.canPop() ? context.pop() : context.go(KaalRoutes.focus),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SearchInput(
                ctrl: _ctrl,
                query: _query,
                colors: colors,
                onChange: (v) => setState(() => _query = v),
                onClear: () {
                  _ctrl.clear();
                  setState(() => _query = '');
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _FilterRow(
          selected: _filter,
          colors: colors,
          onSelect: (i) => setState(() => _filter = i),
          filters: _filters,
        ),
        const SizedBox(height: 12),
        if (_query.isEmpty && _filter != 5)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Center(
              child: Text(
                trNow("Search tasks, notes, habits & databases"),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                    color: colors.ink3, height: 1.6),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else if (results.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Center(
              child: Text(
                trfNow("No results for \"{_query}\"", {'_query': _query}),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                    color: colors.ink3, height: 1.6),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          for (final r in results) ...[
            _ResultTile(result: r, colors: colors, onTap: () => context.push(r.route)),
            const SizedBox(height: 4),
          ],
      ],
      ),
    );
  }
}

// ── Search input ──────────────────────────────────────────────────────────────

class _SearchInput extends StatelessWidget {
  final TextEditingController ctrl;
  final String query;
  final KaalColors colors;
  final ValueChanged<String> onChange;
  final VoidCallback onClear;
  const _SearchInput({
    required this.ctrl,
    required this.query,
    required this.colors,
    required this.onChange,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(width: 0.5, color: const Color(0x4D0A84FF)),
      ),
      child: Row(
        children: [
          Icon(Icons.search, color: colors.ink3, size: 15),
          const SizedBox(width: 7),
          Expanded(
            child: TextField(
              controller: ctrl,
              autofocus: true,
              inputFormatters: maxLen(kMaxSearch),
              onChanged: onChange,
              style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, color: colors.ink, height: 1),
              decoration: InputDecoration(
                hintText: AppL10n.of(context).search,
                hintStyle: TextStyle(
                    fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, color: colors.ink3, height: 1),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (query.isNotEmpty)
            Semantics(button: true, child: GestureDetector(
              onTap: onClear,
              child: Text('×',
                  style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily, fontSize: 19, color: colors.ink3, height: 1)),
            )),
        ],
      ),
    );
  }
}

// ── Filter chips ──────────────────────────────────────────────────────────────

class _FilterRow extends StatelessWidget {
  final int selected;
  final KaalColors colors;
  final ValueChanged<int> onSelect;
  final List<String> filters;
  const _FilterRow({
    required this.selected,
    required this.colors,
    required this.onSelect,
    required this.filters,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = 0; i < filters.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Semantics(button: true, child: GestureDetector(
                onTap: () => onSelect(i),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(9, 4, 9, 4),
                  decoration: BoxDecoration(
                    color: selected == i ? KaalColors.acc : colors.surf2,
                    borderRadius: BorderRadius.circular(6),
                    border: selected == i
                        ? null
                        : Border.all(width: 0.5, color: colors.bdr0),
                  ),
                  child: Text(
                    context.tr(filters[i]),
                    style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: selected == i ? Colors.white : colors.ink3,
                      height: 1,
                    ),
                  ),
                ),
              )),
            ),
        ],
      ),
    );
  }
}

// ── Result tile ───────────────────────────────────────────────────────────────

class _ResultTile extends StatelessWidget {
  final _Result result;
  final KaalColors colors;
  final VoidCallback onTap;
  const _ResultTile({required this.result, required this.colors, required this.onTap});

  static const _kindColor = {
    'Task':  KaalColors.acc2,
    'Note':  Color(0xFF9FCD44),
    'Habit': KaalColors.q4,
    'DB':    Color(0xFFBF5AF2),
    'Setting': Color(0xFFFF9500),
  };

  @override
  Widget build(BuildContext context) {
    final kindColor = _kindColor[result.kind] ?? KaalColors.acc2;
    return Semantics(button: true, child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: colors.surf2,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(width: 0.5, color: colors.bdr0),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(5, 2, 5, 2),
              decoration: BoxDecoration(
                color: const Color(0x120A84FF),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(context.tr(result.kind),
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                      fontWeight: FontWeight.w700, color: colors.textOrPlain(kindColor), height: 1)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(result.title,
                      style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                          fontWeight: FontWeight.w600, color: colors.ink, height: 1.2),
                      overflow: TextOverflow.ellipsis),
                  if (result.sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(result.sub,
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                            color: colors.ink3, height: 1.3),
                        overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: colors.ink3, size: 16),
          ],
        ),
      ),
    ));
  }
}
