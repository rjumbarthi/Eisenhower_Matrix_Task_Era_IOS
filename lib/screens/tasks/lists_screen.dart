import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import '../../l10n/app_l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database.dart';
import '../../data/providers/database_provider.dart';
import '../../data/providers/lists_provider.dart';
import '../../services/activity_log_service.dart';
import '../../settings/kaal_settings.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/add_back_button.dart';
import '../../widgets/kaal_sheet.dart';
import '../../widgets/wallpaper_background.dart';
import 'package:intl/intl.dart' show DateFormat;
import '../../l10n/now.dart';

// ── Helpers ───────────────────────────────────────────────────────────────────

String _fmtDate(DateTime dt) {
  return DateFormat.yMMMd().format(dt);
}

bool _datePassed(DateTime? d) =>
    d != null && d.isBefore(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day));

// ── List create / edit sheet ──────────────────────────────────────────────────

Future<void> _showListSheet(
  BuildContext context,
  WidgetRef ref, {
  CustomList? existing,
}) async {
  final colors = KaalTheme.of(context).colors;
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final emojiCtrl = TextEditingController(text: existing?.emoji ?? '📋');
  DateTime? selectedDate = existing?.dueDate;
  String? selectedRepeat = existing?.recurrenceLabel;

  const repeats = ['Weekly', 'Monthly', 'Quarterly', 'Yearly'];

  const templates = [
    ('🥦', 'Grocery Shopping'),
    ('🛒', 'Shopping'),
    ('💳', 'Pay Bills'),
    ('🛍️', 'Wish List'),
    ('🧳', 'Packing List'),
    ('✅', 'To-Do'),
  ];
  final savedLists = existing == null
      ? (ref.read(listsProvider).valueOrNull ?? const <CustomList>[])
      : const <CustomList>[];
  final suggestions = <(String, String)>[
    ...savedLists.map((list) => (list.emoji, list.title)),
    ...templates,
  ].where((item) => item.$2.trim().isNotEmpty).toList();

  await showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x99000000),
    isScrollControlled: true,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (_, setSS) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
        child: KaalSheetSurface(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: Container(
          margin: EdgeInsets.zero,
          decoration: BoxDecoration(
            color: colors.surf,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            border: Border.all(width: 0.5, color: colors.bdr),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(existing == null ? trNow("New Checklist") : trNow("Edit Checklist"),
                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, fontWeight: FontWeight.w700, color: colors.ink)),
                SizedBox(height: 10),

                // Saved checklist titles appear first, followed by starter choices.
                if (existing == null) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: suggestions.map((t) => Semantics(button: true, child: GestureDetector(
                        onTap: () { setSS(() { emojiCtrl.text = t.$1; titleCtrl.text = t.$2; }); },
                        child: Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                          decoration: BoxDecoration(
                            color: colors.glassChip,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(width: 0.5, color: colors.bdr),
                          ),
                          child: Text('${t.$1} ${t.$2}',
                              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink2, height: 1)),
                        ),
                      ))).toList(),
                    ),
                  ),
                  SizedBox(height: 12),
                ],

                // Emoji + Title
                Row(
                  children: [
                    Container(
                      width: 44, height: 44,
                      decoration: BoxDecoration(color: colors.glassChip, borderRadius: BorderRadius.circular(10)),
                      child: TextField(
                        controller: emojiCtrl,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 19),
                        decoration: const InputDecoration(border: InputBorder.none),
                        maxLength: 2,
                        buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                      ),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: titleCtrl,
                        autofocus: existing == null,
                        onChanged: (_) => setSS(() {}),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, color: colors.ink),
                        decoration: InputDecoration(
                          hintText: AppL10n.of(context).listNameHint,
                          hintStyle: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, color: colors.ink3),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: colors.bdr)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: colors.bdr)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: KaalColors.acc)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          filled: true,
                          fillColor: colors.glassChip,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 10),

                if (existing == null && titleCtrl.text.trim().isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(trNow("Add a title to show checklist options"),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3)),
                  ),

                // Date picker row
                if (existing != null || titleCtrl.text.trim().isNotEmpty)
                Row(
                  children: [
                    SizedBox(width: 96, child: Text(trNow("DUE DATE"),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w600, color: colors.ink3))),
                    Semantics(button: true, child: GestureDetector(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: sheetCtx,
                          initialDate: selectedDate ?? DateTime.now().add(const Duration(days: 1)),
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
                        );
                        if (picked != null) setSS(() => selectedDate = picked);
                      },
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
                        decoration: BoxDecoration(
                          color: selectedDate != null ? KaalColors.accBg : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(width: 0.5, color: selectedDate != null ? const Color(0x330A84FF) : colors.bdr),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.calendar_today_outlined, size: 12, color: selectedDate != null ? KaalColors.acc2 : colors.ink3),
                            SizedBox(width: 5),
                            Text(
                              selectedDate != null ? _fmtDate(selectedDate!) : trNow("Add date"),
                              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: selectedDate != null ? KaalColors.acc2 : colors.ink3),
                            ),
                          ],
                        ),
                      ),
                    )),
                    if (selectedDate != null) ...[
                      SizedBox(width: 6),
                      Semantics(button: true, child: GestureDetector(
                        onTap: () => setSS(() => selectedDate = null),
                        child: Text('×', style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 19, color: colors.ink3, height: 1)),
                      )),
                    ],
                  ],
                ),
                SizedBox(height: 10),

                // Repeat chips
                if (existing != null || titleCtrl.text.trim().isNotEmpty)
                Row(
                  children: [
                  SizedBox(width: 96, child: Text(trNow("REPEAT"),
                      style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w600, color: colors.ink3))),
                  Expanded(child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                    children: repeats.map((r) {
                      final active = selectedRepeat == r;
                      return Semantics(button: true, child: GestureDetector(
                        onTap: () => setSS(() => selectedRepeat = active ? null : r),
                        child: Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
                          decoration: BoxDecoration(
                            color: active ? KaalColors.accBg : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              width: 0.5,
                              color: active ? const Color(0x330A84FF) : colors.bdr,
                            ),
                          ),
                          child: Text(
                            '↻ ${trNow(r)}',
                            style: TextStyle(
                              fontFamily: KaalTheme.of(context).fontFamily,
                              fontSize: 13,
                              color: active ? KaalColors.acc2 : colors.ink3,
                              height: 1,
                            ),
                          ),
                        ),
                      ));
                    }).toList(),
                  ))),
                  ],
                ),
                SizedBox(height: 14),

                // Confirm button
                Semantics(button: true, child: GestureDetector(
                  onTap: existing != null || titleCtrl.text.trim().isNotEmpty
                      ? () async {
                    final t = titleCtrl.text.trim();
                    if (t.isEmpty) return;
                    if (existing == null) {
                      await ref.read(appDatabaseProvider).listsDao.createList(CustomListsCompanion(
                        title: Value(t),
                        emoji: Value(emojiCtrl.text.trim().isEmpty ? '📋' : emojiCtrl.text.trim()),
                        dueDate: Value(selectedDate),
                        recurrenceLabel: Value(selectedRepeat),
                      ));
                      ref.logActivity('Checklist "$t" created', type: 'checklist');
                    } else {
                      await ref.read(appDatabaseProvider).listsDao.updateList(
                        existing.id,
                        CustomListsCompanion(
                          title: Value(t),
                          emoji: Value(emojiCtrl.text.trim().isEmpty ? '📋' : emojiCtrl.text.trim()),
                          dueDate: Value(selectedDate),
                          recurrenceLabel: Value(selectedRepeat),
                        ),
                      );
                      ref.logActivity('Checklist "$t" updated', type: 'checklist');
                    }
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                        }
                      : null,
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      color: existing != null || titleCtrl.text.trim().isNotEmpty
                          ? KaalColors.acc
                          : colors.glassChip,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(existing == null ? trNow("Create Checklist") : trNow("Save Changes"),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, fontWeight: FontWeight.w700,
                            color: existing != null || titleCtrl.text.trim().isNotEmpty ? Colors.white : colors.ink3)),
                  ),
                )),
              ],
            ),
          ),
          ),
        ),
      ),
    ),
  );
}

// ── Screen ────────────────────────────────────────────────────────────────────

class ListsScreen extends ConsumerStatefulWidget {
  // When set, the screen opens scrolled to this checklist (deep-link from the
  // Tasks list view) instead of resting at the top of the full list.
  final int? initialListId;
  /// When true (arrived via FAB+Checklist), open the create sheet immediately.
  final bool autoCreate;
  const ListsScreen({super.key, this.initialListId, this.autoCreate = false});

  @override
  ConsumerState<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends ConsumerState<ListsScreen> {
  final _scrollCtrl = ScrollController();
  final _cardKeys = <int, GlobalKey>{};
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoCreate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showListSheet(context, ref);
      });
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  // Once the cards are laid out, bring the deep-linked checklist into view.
  void _maybeScrollToTarget() {
    if (_scrolled || widget.initialListId == null) return;
    final ctx = _cardKeys[widget.initialListId]?.currentContext;
    if (ctx == null) return;
    _scrolled = true;
    Scrollable.ensureVisible(ctx,
        duration: const Duration(milliseconds: 350),
        alignment: 0.08, curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final lists  = ref.watch(listsProvider).valueOrNull ?? [];
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeScrollToTarget());

    return Stack(
      children: [
        const Positioned.fill(child: WallpaperBackground()),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: Row(
                children: [
                  AddBackButton(onTap: () => context.pop()),
                  SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(context.tr('Checklist'),
                            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontVariations: [FontVariation('wght', 600)], fontSize: 19, letterSpacing: -0.5, color: colors.ink, height: 1.1)),
                        Text(trfNow("{length} lists", {'length': lists.length}),
                            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1.2)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: lists.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('📋', style: TextStyle(fontSize: 40)),
                          SizedBox(height: 10),
                          Text(context.tr('No checklists yet'), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, color: colors.ink3)),
                          SizedBox(height: 4),
                          Text(context.tr('Tap + to create one'), textAlign: TextAlign.center,
                              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3)),
                        ],
                      ),
                    )
                  : ListView(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      children: [
                        for (final list in lists)
                          _ListCard(
                            key: _cardKeys.putIfAbsent(list.id, () => GlobalKey()),
                            list: list,
                            colors: colors,
                            onEdit: () => _showListSheet(context, ref, existing: list),
                            onDelete: () async {
                              await ref.read(appDatabaseProvider).listsDao.deleteList(list.id);
                              ref.logActivity('Checklist "${list.title}" deleted', type: 'checklist');
                            },
                          ),
                      ],
                    ),
            ),
          ],
        ),
        Positioned(
          bottom: 14 + MediaQuery.paddingOf(context).bottom,
          right: 16,
          child: Semantics(button: true, child: GestureDetector(
            onTap: () => _showListSheet(context, ref),
            child: Container(
              width: 38, height: 38,
              decoration: const BoxDecoration(
                color: KaalColors.acc,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x800A84FF), blurRadius: 14, offset: Offset(0, 4))],
              ),
              alignment: Alignment.center,
              child: Text('+', style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 23, color: Colors.white, fontWeight: FontWeight.w400, height: 1)),
            ),
          )),
        ),
      ],
    );
  }
}

const _groceryItems = [
  'Milk', 'Eggs', 'Bread', 'Butter', 'Coffee',
  'Fruits', 'Vegetables', 'Rice', 'Juice', 'Cheese',
];

// Nothing from the grocery list.
const _shoppingItems = [
  'Clothes', 'Shoes', 'Phone charger', 'Headphones', 'Batteries',
  'Light bulbs', 'Towels', 'Bed sheets', 'Stationery', 'Gift',
];

/// Items offered under "Add item", going by the checklist's title.
List<String> listSuggestions(String title) {
  final t = title.toLowerCase();
  bool named(String name) => t.contains(trNow(name).toLowerCase());
  if (t.contains('grocer') || named('Grocery Shopping')) return _groceryItems;
  if (t.contains('shopping') || named('Shopping')) return _shoppingItems;
  return const [];
}

// ── List card ─────────────────────────────────────────────────────────────────

class _ListCard extends ConsumerStatefulWidget {
  final CustomList list;
  final KaalColors colors;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ListCard({
    super.key,
    required this.list,
    required this.colors,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  ConsumerState<_ListCard> createState() => _ListCardState();
}

class _ListCardState extends ConsumerState<_ListCard> {
  bool _isAdding = false;
  final _addCtrl = TextEditingController();

  @override
  void dispose() {
    _addCtrl.dispose();
    super.dispose();
  }

  Future<void> _addItem(String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    await ref.read(appDatabaseProvider).listsDao.addItem(
      CustomListItemsCompanion(listId: Value(widget.list.id), content: Value(t)),
    );
    ref.logActivity(trfNow("Checklist item \"{t}\" added", {'t': t}), type: 'checklist');
    _addCtrl.clear();
  }

  Future<void> _duplicate(List<CustomListItem> items) async {
    if (!mounted) return;
    final colors = widget.colors;

    // Ask for a new date via a bottom sheet
    DateTime? newDate;
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8C000000),
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (_, setSS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            decoration: BoxDecoration(
              color: colors.surf,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(width: 0.5, color: colors.bdr),
            ),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(trfNow("Duplicate \"{title}\"", {'title': widget.list.title}),
                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, fontWeight: FontWeight.w700, color: colors.ink)),
                SizedBox(height: 4),
                Text(context.tr('All items will be reset. Pick a date for the new list.'),
                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3)),
                SizedBox(height: 14),
                Semantics(button: true, child: GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: sheetCtx,
                      initialDate: DateTime.now().add(const Duration(days: 7)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
                    );
                    if (picked != null) setSS(() => newDate = picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: newDate != null ? KaalColors.accBg : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(width: 0.5, color: newDate != null ? const Color(0x330A84FF) : colors.bdr),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today_outlined, size: 14, color: newDate != null ? KaalColors.acc2 : colors.ink3),
                        SizedBox(width: 8),
                        Text(
                          newDate != null ? _fmtDate(newDate!) : trNow("Pick a date"),
                          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: newDate != null ? KaalColors.acc2 : colors.ink3),
                        ),
                      ],
                    ),
                  ),
                )),
                SizedBox(height: 14),
                Semantics(button: true, child: GestureDetector(
                  onTap: () async {
                    if (newDate == null) return;
                    final d = newDate!;
                    Navigator.pop(sheetCtx);
                    final newId = await ref.read(appDatabaseProvider).listsDao.createList(
                      CustomListsCompanion(
                        title: Value(widget.list.title),
                        emoji: Value(widget.list.emoji),
                        dueDate: Value(d),
                      ),
                    );
                    for (final item in items) {
                      await ref.read(appDatabaseProvider).listsDao.addItem(
                        CustomListItemsCompanion(listId: Value(newId), content: Value(item.content)),
                      );
                    }
                    ref.logActivity('Checklist "${widget.list.title}" duplicated', type: 'checklist');
                  },
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                          color: newDate != null ? KaalColors.acc : colors.glassChip,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(context.tr('Duplicate'),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, fontWeight: FontWeight.w700,
                            color: newDate != null ? Colors.white : colors.ink3)),
                  ),
                )),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors      = widget.colors;
    final list        = widget.list;
    final items       = ref.watch(listItemsProvider(list.id)).valueOrNull ?? [];
    final doneCount   = items.where((i) => i.isDone).length;
    final showDuplicate = doneCount > 0 || _datePassed(list.dueDate);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: colors.bdr),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(list.emoji, style: TextStyle(fontSize: 19)),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(trNow(list.title),
                          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, fontWeight: FontWeight.w600, color: colors.ink)),
                    ),
                    // Edit icon
                    Semantics(button: true, label: trNow('Edit'), child: GestureDetector(
                      onTap: widget.onEdit,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(Icons.edit_outlined, size: 14, color: colors.ink3),
                      ),
                    )),
                    SizedBox(width: 6),
                    if (items.isNotEmpty)
                      Text('$doneCount/${items.length}',
                          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3)),
                  ],
                ),
                SizedBox(height: 5),
                Row(
                  children: [
                    Icon(Icons.calendar_today_outlined, size: 11,
                        color: _datePassed(list.dueDate) ? KaalColors.warn : colors.ink3),
                    SizedBox(width: 4),
                    Text(
                      list.dueDate != null ? _fmtDate(list.dueDate!) : trNow("No date"),
                      style: TextStyle(
                        fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, height: 1,
                        color: _datePassed(list.dueDate) ? KaalColors.warn : colors.ink3,
                      ),
                    ),
                    const Spacer(),
                    if (showDuplicate)
                      Semantics(button: true, child: GestureDetector(
                        onTap: () => _duplicate(items),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.copy_outlined, size: 11, color: colors.successFg),
                            SizedBox(width: 3),
                            Text(context.tr('Duplicate'),
                                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: KaalTheme.of(context).colors.textOrPlain(colors.successFg), height: 1)),
                          ],
                        ),
                      )),
                  ],
                ),
              ],
            ),
          ),
          Container(height: 0.5, color: colors.bdr),

          // Item chips
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: items.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(context.tr('No items yet'),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3)),
                  )
                : Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: (List<CustomListItem>.from(items)..sort(_sortListItems)).map((item) => _ItemChip(
                          item: item,
                          colors: colors,
                          onToggle: () async {
                            final nowDone = !item.isDone;
                            await ref.read(appDatabaseProvider).listsDao.toggleItem(item.id, nowDone);
                            ref.logActivity(
                                nowDone ? trfNow("Checklist item \"{content}\" marked done", {'content': item.content})
                                        : trfNow("Checklist item \"{content}\" marked undone", {'content': item.content}),
                                type: 'checklist');
                          },
                          onDelete: () async {
                            await ref.read(appDatabaseProvider).listsDao.deleteItem(item.id);
                            ref.logActivity(trfNow("Checklist item \"{content}\" deleted", {'content': item.content}), type: 'checklist');
                          },
                        )).toList(),
                  ),
          ),

          // Inline add
          if (_isAdding) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(width: 0.5, color: colors.bdr2),
                    ),
                    child: Row(
                      children: [
                        SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _addCtrl,
                            autofocus: true,
                            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink),
                            decoration: InputDecoration(
                              hintText: AppL10n.of(context).typeItemOrTap,
                              hintStyle: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 9),
                            ),
                            onSubmitted: (v) async => _addItem(v),
                            textInputAction: TextInputAction.done,
                          ),
                        ),
                        Semantics(button: true, label: trNow('Send'), child: GestureDetector(
                          onTap: () async => _addItem(_addCtrl.text),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Icon(Icons.send_rounded, size: 14, color: KaalColors.acc2),
                          ),
                        )),
                        Semantics(button: true, child: GestureDetector(
                          onTap: () => setState(() { _isAdding = false; _addCtrl.clear(); }),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Text('×', style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 19, color: colors.ink3, height: 1)),
                          ),
                        )),
                      ],
                    ),
                  ),
                  SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      for (final s in listSuggestions(widget.list.title))
                        if (!items.any((i) => i.content == trNow(s))) trNow(s),
                    ].map((s) => Semantics(button: true, child: GestureDetector(
                      onTap: () => _addItem(s),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                        decoration: BoxDecoration(
                          color: colors.glassChip,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(width: 0.5, color: colors.bdr),
                        ),
                        child: Text(s, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1)),
                      ),
                    ))).toList(),
                  ),
                ],
              ),
            ),
          ],

          // Footer
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(
              children: [
                Semantics(button: true, child: GestureDetector(
                  onTap: () => setState(() => _isAdding = true),
                  child: Row(
                    children: [
                      Icon(Icons.add, size: 16, color: KaalColors.acc2),
                      SizedBox(width: 4),
                      Text(context.tr('Add item'), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.textOrPlain(KaalColors.acc2))),
                    ],
                  ),
                )),
                const Spacer(),
                Semantics(button: true, child: GestureDetector(
                  onTap: widget.onDelete,
                  child: Text(context.tr('Delete'), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3)),
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Item chip ─────────────────────────────────────────────────────────────────

// Category index for grocery-style grouping (unknown items → last).
int _groceryCategory(String s) {
  final t = s.toLowerCase();
  if (RegExp(r'milk|yoghurt|yogurt|cheese|butter|cream|ghee|paneer|curd|egg').hasMatch(t)) return 0;
  if (RegExp(r'chicken|beef|pork|lamb|mutton|fish|shrimp|prawn|turkey|bacon|sausage|salmon|meat|seafood').hasMatch(t)) return 1;
  if (RegExp(r'apple|banana|orange|mango|berry|grape|tomato|potato|carrot|onion|garlic|spinach|broccoli|lettuce|cucumber|pepper|zucchini|avocado|lemon|lime|fruit|vegetable|veggie|salad|herb').hasMatch(t)) return 2;
  if (RegExp(r'bread|bagel|muffin|cake|cookie|pastry|bun|roll|tortilla|wrap|bakery').hasMatch(t)) return 3;
  if (RegExp(r'rice|pasta|flour|sugar|salt|oil|vinegar|sauce|spice|seasoning|cereal|oat|grain|quinoa|lentil|bean|noodle|soup|stock|broth').hasMatch(t)) return 4;
  if (RegExp(r'juice|coffee|tea|soda|water|drink|beverage|wine|beer|smoothie').hasMatch(t)) return 5;
  if (RegExp(r'chip|cracker|nut|snack|chocolate|candy|bar|popcorn|biscuit').hasMatch(t)) return 6;
  if (RegExp(r'frozen|ice.?cream|pizza').hasMatch(t)) return 7;
  if (RegExp(r'shampoo|soap|detergent|toothpaste|tissue|toilet|cleaning|hygiene|beauty|lotion').hasMatch(t)) return 8;
  return 9;
}

int _sortListItems(CustomListItem a, CustomListItem b) {
  final ca = _groceryCategory(a.content), cb = _groceryCategory(b.content);
  if (ca != cb) return ca.compareTo(cb);
  if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
  return a.content.toLowerCase().compareTo(b.content.toLowerCase());
}

class _ItemChip extends ConsumerWidget {
  final CustomListItem item;
  final KaalColors colors;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _ItemChip({
    required this.item,
    required this.colors,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = item.isDone;
    return Semantics(button: true, child: GestureDetector(
      onTap: onToggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
        decoration: BoxDecoration(
          color: done ? const Color(0x3030D158) : colors.glassChip,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(width: 0.5, color: done ? const Color(0x4030D158) : colors.bdr),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: ref.watch(kaalSettingsProvider.select((s) => s.sw('leftHanded')))
                  ? TextDirection.ltr : TextDirection.rtl,
              children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 14, height: 14,
                decoration: BoxDecoration(
                  color: done ? const Color(0xFF30D158) : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(width: 1, color: done ? const Color(0xFF30D158) : colors.bdr2),
                ),
                child: done ? Icon(Icons.check, size: 9, color: Colors.white) : null,
              ),
              SizedBox(width: 6),
              Text(
                item.content,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, height: 1,
                  color: done ? colors.ink3 : colors.ink,
                  decoration: done ? TextDecoration.lineThrough : null,
                  decorationColor: colors.ink3,
                ),
              ),
              ],
            ),
            Semantics(button: true, label: trNow('Delete'), child: GestureDetector(
              onTap: onDelete,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(5, 2, 4, 2),
                child: Icon(Icons.close, size: 11, color: colors.ink3),
              ),
            )),
          ],
        ),
      ),
    ));
  }
}
