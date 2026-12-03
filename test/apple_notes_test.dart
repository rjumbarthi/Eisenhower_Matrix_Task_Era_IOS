import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/data/models/note_block.dart';
import 'package:kaal_app/services/apple_notes_service.dart';

Map<String, Object> n(String title, String body, [int created = 1000]) =>
    {'title': title, 'body': body, 'created': created, 'file': 'f'};

void main() {
  test('imports once, updates, and leaves TaskEra edits and deletes alone', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final seen = <String, dynamic>{};
    Future<void> run(List<Map<String, Object>> notes) => importAppleNotes(db, notes, seen);
    Future<List<Note>> all() => db.notesDao.watchAll().first;

    for (final x in await all()) {
      await db.notesDao.deleteNote(x.id);
    }
    await run([n('A', 'A\nmilk'), n('', '')]);
    await run([n('A', 'A\nmilk')]);
    expect((await all()).single.body, 'milk'); // title line dropped, no duplicate

    await run([n('A', 'A\neggs')]);
    expect((await all()).single.body, 'eggs');

    // Opening and saving in the block editor is not an edit.
    final id = (await all()).single.id;
    await db.notesDao.updateNote(
        id, NotesCompanion(body: Value(BlockDocument.decode('eggs').encode())));
    await run([n('B', 'B\neggs')]); // renamed
    expect((await all()).single.title, 'B');
    await run([n('B', 'bread')]);
    expect((await all()).single.body, 'bread');

    // Another device (nothing seen yet) adopts the synced copy.
    final other = <String, dynamic>{};
    await importAppleNotes(db, [n('B', 'bread')], other);
    expect(await all(), hasLength(1));

    await db.notesDao.updateNote(id, const NotesCompanion(body: Value('mine')));
    await run([n('B', 'theirs')]);
    expect((await all()).single.body, 'mine');

    await db.notesDao.deleteNote(id);
    await run([n('B', 'again')]);
    expect(await all(), isEmpty);
  });

  test('a whole-library import keeps notes that look alike, and is repeatable', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    for (final x in await db.notesDao.watchAll().first) {
      await db.notesDao.deleteNote(x.id);
    }
    Map<String, Object> u(String id, String title, String body) => {...n(title, body), 'uid': id};
    final seen = <String, dynamic>{};
    final all = [u('1', 'New Note', 'one'), u('2', 'New Note', 'two'), u('3', 'X', ''), u('4', 'Y', '')];
    expect(await importAppleNotes(db, all, seen), 4);
    expect(await importAppleNotes(db, all, seen), 0);
    expect(await db.notesDao.watchAll().first, hasLength(4));

    // Another Mac adopts all four, the look-alikes included.
    expect(await importAppleNotes(db, all, {}), 0);
  });

  test('undated notes from the one-step shortcut', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    for (final x in await db.notesDao.watchAll().first) {
      await db.notesDao.deleteNote(x.id);
    }
    final all = [
      {...n('A', 'A', 0), 'copy': 1}, {...n('B', 'B', 0), 'copy': 1}, // same (empty) text
      {...n('A', 'A\ntwo', 0), 'copy': 2},
    ];
    final seen = <String, dynamic>{};
    expect(await importAppleNotes(db, all, seen), 3);
    expect(await importAppleNotes(db, all, seen), 0);
    expect(await importAppleNotes(db, all, {}), 0); // adopted, e.g. after a reinstall
    expect(await db.notesDao.watchAll().first, hasLength(3));
  });
}
