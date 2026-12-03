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
}
