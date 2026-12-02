import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'database.dart';

/// One synced table. [refs]: column → parent table (sent as the parent's uid).
/// [key]: columns that identify a row; if [natural], they ARE its uid, so two
/// devices creating the same row agree. Otherwise [key] only pairs up rows that
/// existed before sync did.
class _Spec {
  const _Spec(this.table, this.key, {this.refs = const {}, this.natural = false});
  final String table;
  final List<String> key;
  final Map<String, String> refs;
  final bool natural;

  /// Local integer ids never leave the device; text ids are part of the data.
  bool skips(String col) => col == 'id' && !(natural && key.first == 'id');
}

// Parents before children.
const _specs = [
  _Spec('tasks', ['title', 'quadrant']),
  _Spec('subtasks', ['task_id', 'title'], refs: {'task_id': 'tasks'}),
  _Spec('habits', ['name']),
  _Spec('sub_habits', ['habit_id', 'title'], refs: {'habit_id': 'habits'}),
  _Spec('habit_logs', ['habit_id', 'log_date'], refs: {'habit_id': 'habits'}, natural: true),
  _Spec('goals', ['title']),
  _Spec('goal_task_links', ['goal_id', 'task_id'],
      refs: {'goal_id': 'goals', 'task_id': 'tasks'}, natural: true),
  _Spec('goal_habit_links', ['goal_id', 'habit_id'],
      refs: {'goal_id': 'goals', 'habit_id': 'habits'}, natural: true),
  _Spec('notes', ['title', 'body']),
  _Spec('note_tags', ['note_id', 'label'], refs: {'note_id': 'notes'}),
  _Spec('note_task_links', ['note_id', 'task_id'],
      refs: {'note_id': 'notes', 'task_id': 'tasks'}, natural: true),
  _Spec('calendar_events', ['title', 'time_slot']),
  _Spec('custom_lists', ['title'], refs: {'parent_id': 'custom_lists'}),
  _Spec('custom_list_items', ['list_id', 'content'], refs: {'list_id': 'custom_lists'}),
  _Spec('focus_sessions', ['started_at', 'duration_seconds'], refs: {'task_id': 'tasks'}),
  _Spec('kaal_databases', ['name']),
  _Spec('db_properties', ['id'], refs: {'database_id': 'kaal_databases'}, natural: true),
  _Spec('db_rows', ['id'], refs: {'database_id': 'kaal_databases'}, natural: true),
];
final _byTable = {for (final s in _specs) s.table: s};

class SyncItem {
  SyncItem(this.uid, this.kind, this.data, this.updatedAt, this.deleted, {this.metaId, this.rev});
  factory SyncItem.fromJson(Map<String, dynamic> j) => SyncItem(
      j['uid'] as String,
      j['kind'] as String,
      Map<String, dynamic>.from(j['data'] as Map),
      (j['updated_at'] as num).toInt(),
      j['deleted'] as bool);

  final String uid, kind;
  final Map<String, dynamic> data;
  final int updatedAt;
  final bool deleted;
  final int? metaId, rev;

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'kind': kind,
        'data': data,
        'updated_at': updatedAt,
        'deleted': deleted,
      };
}

/// Local half of sync: SQLite triggers record every change in `sync_meta`, so
/// no screen or DAO has to remember to. Rows are tracked by rowid.
class SyncStore {
  SyncStore(this._db);
  final AppDatabase _db;

  static const _now = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";
  static const _idle = "(SELECT v FROM sync_state WHERE k = 'applying') = '0'";

  /// Creates tracking tables and triggers. Safe on every open.
  static Future<void> install(AppDatabase db) async {
    await db.customStatement('''CREATE TABLE IF NOT EXISTS sync_meta (
      id INTEGER PRIMARY KEY, kind TEXT NOT NULL, local_id INTEGER, uid TEXT UNIQUE,
      owner TEXT, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0,
      rev INTEGER NOT NULL DEFAULT 1, dirty INTEGER NOT NULL DEFAULT 1,
      legacy INTEGER NOT NULL DEFAULT 0, UNIQUE (kind, local_id))''');
    await db.customStatement(
        'CREATE TABLE IF NOT EXISTS sync_state (k TEXT PRIMARY KEY, v TEXT NOT NULL)');
    await db.customStatement("INSERT OR REPLACE INTO sync_state VALUES ('applying', '0')");
    final booted =
        (await db.customSelect("SELECT 1 FROM sync_state WHERE k = 'boot'").get()).isNotEmpty;
    for (final s in _specs) {
      final t = s.table;
      final uid = s.natural ? 'NULL' : 'lower(hex(randomblob(16)))';
      final changed =
          (await _columns(db, t)).map((c) => 'OLD."$c" IS NOT NEW."$c"').join(' OR ');
      // Recreated each open so they always cover newly migrated columns.
      for (final e in ['ins', 'upd', 'del']) {
        await db.customStatement('DROP TRIGGER IF EXISTS sync_${t}_$e');
      }
      await db.customStatement('''CREATE TRIGGER sync_${t}_ins AFTER INSERT ON $t WHEN $_idle BEGIN
        INSERT INTO sync_meta (kind, local_id, uid, updated_at) VALUES ('$t', NEW.rowid, $uid, $_now)
        ON CONFLICT (kind, local_id) DO UPDATE SET
          updated_at = max($_now, updated_at + 1), rev = rev + 1, dirty = 1;
      END''');
      // "Changed" check: recomputing the same value must not bounce between devices.
      await db.customStatement(
          '''CREATE TRIGGER sync_${t}_upd AFTER UPDATE ON $t WHEN $_idle AND ($changed) BEGIN
        UPDATE sync_meta SET updated_at = max($_now, updated_at + 1), rev = rev + 1, dirty = 1
        WHERE kind = '$t' AND local_id = NEW.rowid;
      END''');
      await db.customStatement('''CREATE TRIGGER sync_${t}_del AFTER DELETE ON $t WHEN $_idle BEGIN
        UPDATE sync_meta SET updated_at = max($_now, updated_at + 1), rev = rev + 1, dirty = 1,
          deleted = 1, local_id = NULL WHERE kind = '$t' AND local_id = OLD.rowid;
      END''');
      if (!booted) {
        await db.customStatement(
            '''INSERT OR IGNORE INTO sync_meta (kind, local_id, uid, updated_at, legacy)
          SELECT '$t', rowid, $uid, 2, 1 FROM $t''');
      }
    }
    await db.customStatement("INSERT OR IGNORE INTO sync_state VALUES ('boot', '1')");
  }

  static Future<List<String>> _columns(AppDatabase db, String t) async => [
        for (final r in await db.customSelect('PRAGMA table_info($t)').get()) r.read<String>('name')
      ];

  Future<List<QueryRow>> _q(String sql, [List<Object?> args = const []]) =>
      _db.customSelect(sql, variables: [for (final a in args) Variable(a)]).get();
  Future<void> _x(String sql, [List<Object?> args = const []]) => _db.customStatement(sql, args);

  Future<int> cursor(String owner) async {
    final r = await _q('SELECT v FROM sync_state WHERE k = ?', ['cursor:$owner']);
    return r.isEmpty ? 0 : int.parse(r.first.read<String>('v'));
  }

  Future<String?> _uidOf(String table, Object? localId) async {
    if (localId == null) return null;
    final r =
        await _q('SELECT uid FROM sync_meta WHERE kind = ? AND local_id = ?', [table, localId]);
    return r.isEmpty ? null : r.first.readNullable<String>('uid');
  }

  Future<int?> _localOf(String uid) async {
    final r = await _q('SELECT local_id FROM sync_meta WHERE uid = ?', [uid]);
    return r.isEmpty ? null : r.first.readNullable<int>('local_id');
  }

  /// Changes to upload for [owner]. Rows belonging to another account that was
  /// signed in on this device are never included.
  Future<List<SyncItem>> changes(String owner) => _db.transaction(() async {
        await _assignNaturalUids();
        final out = <SyncItem>[];
        for (final s in _specs) {
          final cols = await _columns(_db, s.table);
          final rows = await _q('''SELECT * FROM sync_meta WHERE kind = ? AND dirty = 1
              AND uid IS NOT NULL AND (owner IS NULL OR owner = ?)''', [s.table, owner]);
          for (final m in rows) {
            final deleted = m.read<int>('deleted') == 1;
            if (deleted && m.readNullable<String>('owner') == null) continue; // never uploaded
            final data = <String, dynamic>{};
            if (!deleted) {
              final row =
                  await _q('SELECT * FROM ${s.table} WHERE rowid = ?', [m.read<int>('local_id')]);
              if (row.isEmpty) continue;
              var orphan = false;
              for (final c in cols) {
                if (s.skips(c)) continue;
                final v = row.first.data[c];
                final parent = s.refs[c];
                data[c] = parent == null ? v : await _uidOf(parent, v);
                if (parent != null && v != null && data[c] == null) orphan = true;
              }
              if (orphan) continue;
            }
            out.add(SyncItem(
                m.read<String>('uid'), s.table, data, m.read<int>('updated_at'), deleted,
                metaId: m.read<int>('id'), rev: m.read<int>('rev')));
          }
        }
        return out;
      });

  Future<void> _assignNaturalUids() async {
    for (final s in _specs.where((s) => s.natural)) {
      await _x('DELETE FROM sync_meta WHERE kind = ? AND uid IS NULL AND deleted = 1', [s.table]);
      for (final m in await _q(
          'SELECT id, local_id FROM sync_meta WHERE kind = ? AND uid IS NULL', [s.table])) {
        final id = m.read<int>('id'), local = m.read<int>('local_id');
        final row = await _q('SELECT * FROM ${s.table} WHERE rowid = ?', [local]);
        if (row.isEmpty) continue;
        final parts = <Object?>[];
        for (final k in s.key) {
          final parent = s.refs[k];
          final v = row.first.data[k];
          parts.add(parent == null ? v : await _uidOf(parent, v));
        }
        if (parts.contains(null)) continue; // orphan
        final uid = '${s.table}:${parts.join('|')}';
        final old = await _q('SELECT id FROM sync_meta WHERE uid = ?', [uid]);
        if (old.isEmpty) {
          await _x('UPDATE sync_meta SET uid = ? WHERE id = ?', [uid, id]);
        } else {
          // Deleted earlier and re-created: revive the same identity.
          await _x('DELETE FROM sync_meta WHERE id = ?', [id]);
          await _x('''UPDATE sync_meta SET local_id = ?, deleted = 0, dirty = 1, rev = rev + 1,
              updated_at = max($_now, updated_at + 1) WHERE id = ?''',
              [local, old.first.read<int>('id')]);
        }
      }
    }
  }

  /// Marks uploaded items clean unless they changed again meanwhile.
  Future<void> markPushed(String owner, List<SyncItem> items) => _db.transaction(() async {
        for (final i in items) {
          await _x(
              'UPDATE sync_meta SET owner = ?, '
              'dirty = CASE WHEN rev = ? THEN 0 ELSE dirty END WHERE id = ?',
              [owner, i.rev, i.metaId]);
        }
      });

  /// Applies everything newer than the cursor, atomically with moving it.
  // ponytail: kinds this version doesn't know are skipped for good; if a synced
  // table is ever added, reset the cursor once so they are pulled again.
  Future<void> apply(String owner, List<SyncItem> items, int cursor) async {
    await _db.transaction(() async {
      await _assignNaturalUids();
      await _x("UPDATE sync_state SET v = '1' WHERE k = 'applying'");
      var todo = [for (final s in _specs) ...items.where((i) => i.kind == s.table)];
      // Repeat while progress is made, so parents may arrive after children.
      for (var last = false; todo.isNotEmpty;) {
        final waiting = <SyncItem>[];
        for (final i in todo) {
          if (!await _applyOne(owner, i, force: last)) waiting.add(i);
        }
        if (last) break;
        last = waiting.length == todo.length;
        todo = waiting;
      }
      await _x("UPDATE sync_state SET v = '0' WHERE k = 'applying'");
      await _x('INSERT OR REPLACE INTO sync_state VALUES (?, ?)', ['cursor:$owner', '$cursor']);
    });
    if (items.isNotEmpty) _db.markTablesUpdated(_db.allTables);
  }

  /// False = parent not here yet. With [force], an optional parent becomes null
  /// and a row whose required parent is gone is dropped.
  Future<bool> _applyOne(String owner, SyncItem i, {required bool force}) async {
    final s = _byTable[i.kind]!;
    final t = s.table;
    var meta = await _q('SELECT * FROM sync_meta WHERE uid = ?', [i.uid]);
    if (meta.isNotEmpty) {
      final m = meta.first, mine = m.read<int>('updated_at');
      if ((m.readNullable<String>('owner') ?? owner) != owner) return true;
      final dirty = m.read<int>('dirty') == 1;
      if (dirty && mine > i.updatedAt) {
        // Known to the server now, so a later delete is sent too.
        await _x('UPDATE sync_meta SET owner = ? WHERE uid = ?', [owner, i.uid]);
        return true;
      }
      if (!dirty && mine == i.updatedAt) return true; // our own echo
    }
    if (i.deleted) {
      if (meta.isNotEmpty) {
        final local = meta.first.readNullable<int>('local_id');
        if (local != null) await _x('DELETE FROM $t WHERE rowid = ?', [local]);
        await _x('''UPDATE sync_meta SET local_id = NULL, deleted = 1, dirty = 0, owner = ?,
            updated_at = ? WHERE uid = ?''', [owner, i.updatedAt, i.uid]);
      }
      return true;
    }
    final cols = await _columns(_db, t);
    final values = <String, Object?>{};
    for (final e in i.data.entries) {
      if (!cols.contains(e.key) || s.skips(e.key)) continue;
      if (!s.refs.containsKey(e.key) || e.value == null) {
        values[e.key] = e.value;
        continue;
      }
      final local = await _localOf(e.value as String);
      if (local == null && !force) return false;
      values[e.key] = local;
    }
    var local = meta.isEmpty ? null : meta.first.readNullable<int>('local_id');
    if (meta.isEmpty && !s.natural && s.key.every(values.containsKey)) {
      // Same item from before sync had identities: pair up, don't duplicate.
      final where = s.key.map((k) => 'r."$k" IS ?').join(' AND ');
      final twin = await _q('''SELECT m.id, m.local_id, m.updated_at FROM sync_meta m
          JOIN $t r ON r.rowid = m.local_id WHERE m.kind = ? AND m.legacy = 1
          AND m.owner IS NULL AND $where LIMIT 1''', [t, for (final k in s.key) values[k]]);
      if (twin.isNotEmpty) {
        final id = twin.first.read<int>('id');
        await _x('UPDATE sync_meta SET uid = ?, owner = ? WHERE id = ?', [i.uid, owner, id]);
        if (twin.first.read<int>('updated_at') > i.updatedAt) return true; // ours wins, stays dirty
        local = twin.first.read<int>('local_id');
        meta = await _q('SELECT * FROM sync_meta WHERE id = ?', [id]);
      }
    }
    try {
      if (local != null) {
        if (values.isNotEmpty) {
          await _x('UPDATE $t SET ${values.keys.map((k) => '"$k" = ?').join(', ')} WHERE rowid = ?',
              [...values.values, local]);
        }
      } else {
        await _x(
            'INSERT INTO $t (${values.keys.map((k) => '"$k"').join(', ')}) '
            'VALUES (${List.filled(values.length, '?').join(', ')})',
            [...values.values]);
        local = (await _q('SELECT last_insert_rowid() AS id')).first.read<int>('id');
      }
    } catch (e) {
      // One bad row must not block the rest.
      debugPrint('[sync] skipped $t ${i.uid}: $e');
      return true;
    }
    if (meta.isEmpty) {
      await _x('''INSERT INTO sync_meta (kind, local_id, uid, owner, updated_at, dirty)
          VALUES (?, ?, ?, ?, ?, 0)''', [t, local, i.uid, owner, i.updatedAt]);
    } else {
      await _x('''UPDATE sync_meta SET local_id = ?, owner = ?, updated_at = ?, dirty = 0,
          deleted = 0 WHERE uid = ?''', [local, owner, i.updatedAt, i.uid]);
    }
    return true;
  }
}
