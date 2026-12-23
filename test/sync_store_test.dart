
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/data/sync_store.dart';

/// Same rules as sync_push in migration 008.
class Server {
  final rows = <String, (SyncItem, int)>{};
  int seq = 0;
  void push(List<SyncItem> items) {
    for (final i in items) {
      final old = rows[i.uid]?.$1;
      if (old != null && i.updatedAt < old.updatedAt) continue;
      rows[i.uid] =
          (SyncItem(i.uid, i.kind, {...?old?.data, ...i.data}, i.updatedAt, i.deleted), ++seq);
    }
  }
}

class Device {
  Device(this.server);
  final Server server;
  String owner = 'me';
  final db = AppDatabase(NativeDatabase.memory());
  late final store = SyncStore(db);

  Future<void> pull() async {
    final c = await store.cursor(owner);
    final news = server.rows.values.where((r) => r.$2 > c).toList()
      ..sort((a, b) => a.$2 - b.$2);
    if (news.isNotEmpty) await store.apply(owner, [for (final r in news) r.$1], news.last.$2);
  }

  Future<void> sync() async {
    await pull();
    final items = await store.changes(owner);
    server.push(items);
    await store.markPushed(owner, items);
    await pull();
  }

  Future<int> add(String title, {int q = 1}) =>
      db.tasksDao.insertTask(TasksCompanion(title: Value(title), quadrant: Value(q)));
  Future<List<String>> titles() async =>
      ([for (final t in await db.select(db.tasks).get()) t.title]..sort());
}

void main() {
  // Completing a habit awards coins, which live in SharedPreferences.
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://localhost', anonKey: 'test',
        authOptions: const FlutterAuthClientOptions(
            localStorage: EmptyLocalStorage(), detectSessionInUri: false, autoRefreshToken: false));
  });

  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Server server;
  late Device phone, mac;
  setUp(() {
    server = Server();
    phone = Device(server);
    mac = Device(server);
  });
  tearDown(() async {
    await phone.db.close();
    await mac.db.close();
  });

  test('same local id on two devices does not overwrite', () async {
    expect(await phone.add('from phone'), await mac.add('from mac'));
    await phone.sync();
    await mac.sync();
    await phone.sync();
    expect(await phone.titles(), ['from mac', 'from phone']);
    expect(await mac.titles(), ['from mac', 'from phone']);
  });

  test('inbox task, notes and children sync with parents remapped', () async {
    await mac.add('shifts ids');
    final t = await phone.add('parent', q: 0);
    await phone.db.tasksDao.updateTask(
        t, const TasksCompanion(notes: Value('n'), timeAllocatedMin: Value(45)));
    await phone.db.tasksDao
        .insertSubtask(SubtasksCompanion(taskId: Value(t), title: const Value('child')));
    await phone.sync();
    await mac.sync();
    final p = (await mac.db.select(mac.db.tasks).get()).firstWhere((x) => x.title == 'parent');
    expect((p.quadrant, p.notes, p.timeAllocatedMin), (0, 'n', 45));
    expect(p.id, isNot(t));
    expect((await mac.db.select(mac.db.subtasks).getSingle()).taskId, p.id);
  });

  test('deletes propagate and stay deleted', () async {
    final id = await phone.add('gone');
    await phone.sync();
    await mac.sync();
    await phone.db.tasksDao.deleteTask(id);
    await phone.sync();
    await mac.sync();
    await phone.sync();
    expect(await mac.titles(), isEmpty);
    expect(await phone.titles(), isEmpty);
  });

  test('newest offline edit wins everywhere; nothing left to send', () async {
    final id = await phone.add('v0');
    await phone.sync();
    await mac.sync();
    await phone.db.tasksDao.updateTask(id, const TasksCompanion(title: Value('older')));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final mid = (await mac.db.select(mac.db.tasks).getSingle()).id;
    await mac.db.tasksDao.updateTask(mid, const TasksCompanion(title: Value('newer')));
    await mac.sync();
    await phone.sync();
    await mac.sync();
    expect(await phone.titles(), ['newer']);
    expect(await mac.titles(), ['newer']);
    expect(await phone.store.changes('me'), isEmpty);
    expect(await mac.store.changes('me'), isEmpty);
  });

  test('same habit checked on both devices; uncheck and re-check survive', () async {
    final h = await phone.db.habitsDao.insertHabit(const HabitsCompanion(
        emoji: Value('x'),
        name: Value('run'),
        frequencyLabel: Value(''),
        streakLabel: Value(''),
        streakColorValue: Value(1),
        accentColorValue: Value(1)));
    await phone.sync();
    await mac.sync();
    final mh = (await mac.db.select(mac.db.habits).getSingle()).id;
    await phone.db.habitsDao.toggleCheckedToday(h, true, 1);
    await mac.db.habitsDao.toggleCheckedToday(mh, true, 1);
    await phone.sync();
    await mac.sync();
    await phone.db.habitsDao.toggleCheckedToday(h, false, 0);
    await phone.sync();
    await mac.sync();
    expect(await mac.db.select(mac.db.habitLogs).get(), isEmpty);
    await mac.db.habitsDao.toggleCheckedToday(mh, true, 1);
    await mac.sync();
    await phone.sync();
    expect(await phone.db.select(phone.db.habitLogs).get(), hasLength(1));
  });

  test("one account's rows are never uploaded to another", () async {
    await phone.add('private');
    await phone.sync();
    phone.owner = 'other';
    expect(await phone.store.changes('other'), isEmpty);
    await phone.db.tasksDao.updateTask(1, const TasksCompanion(title: Value('edited')));
    expect(await phone.store.changes('other'), isEmpty);
  });

  test('pre-sync rows pair with the legacy copy instead of duplicating', () async {
    await phone.add('old task');
    await phone.db.customStatement('UPDATE sync_meta SET legacy = 1, updated_at = 2');
    server.push([
      SyncItem('legacy-tasks-1', 'tasks',
          {'title': 'old task', 'quadrant': 1, 'notes': 'stale'}, 1, false)
    ]);
    await phone.sync();
    await mac.sync();
    expect(await phone.titles(), ['old task']);
    expect(await mac.titles(), ['old task']);
    expect(server.rows, hasLength(1));
    expect((await mac.db.select(mac.db.tasks).getSingle()).notes, isNull);
  });

  test('deleting a task cascades to its subtasks on every device', () async {
    final t = await phone.add('parent');
    await phone.db.tasksDao
        .insertSubtask(SubtasksCompanion(taskId: Value(t), title: const Value('child')));
    await phone.sync();
    await mac.sync();
    expect(await mac.db.select(mac.db.subtasks).get(), hasLength(1));

    await phone.db.tasksDao.deleteTask(t);
    expect(await phone.db.select(phone.db.subtasks).get(), isEmpty);
    await phone.sync();
    await mac.sync();
    expect(await mac.db.select(mac.db.subtasks).get(), isEmpty);
    expect(server.rows.values.where((r) => r.$1.kind == 'subtasks').single.$1.deleted, isTrue);
  });

  test('orphans left while foreign keys were off are cleaned up on open', () async {
    final t = await phone.add('parent');
    await phone.db.tasksDao
        .insertSubtask(SubtasksCompanion(taskId: Value(t), title: const Value('orphan')));
    await phone.db.customStatement('PRAGMA foreign_keys = OFF'); // simulate old builds
    await phone.db.customStatement('DELETE FROM tasks WHERE id = ?', [t]);
    expect(await phone.db.select(phone.db.subtasks).get(), hasLength(1));

    await phone.db.enforceForeignKeys();
    expect(await phone.db.select(phone.db.subtasks).get(), isEmpty);
    final fk = await phone.db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(fk.data.values.single, 1);
  });
}
