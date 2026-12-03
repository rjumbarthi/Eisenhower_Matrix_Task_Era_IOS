import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database.dart';
import '../data/models/note_block.dart';
import '../data/providers/database_provider.dart';
import '../settings/prefs_provider.dart';

/// The Shortcut users make; "Sync now" runs it by this name.
const appleNotesShortcut = 'TaskEra Notes';

bool get appleNotesSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);

/// macOS can read Notes itself; iPhone and iPad need the Shortcut.
bool get appleNotesDirect => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

String _hash(String s) => sha256.convert(utf8.encode(s)).toString();

/// Copies Apple notes into [db]. [seen] remembers what was imported: key →
/// {id, hash}. A note edited or deleted in TaskEra is left as it is.
/// Returns how many notes were added.
///
/// Notes with a 'uid' are the whole of Apple Notes, each once. Without, they
/// come from the Shortcut and a repeat is a newer version of the same note.
Future<int> importAppleNotes(
    AppDatabase db, List<Map<dynamic, dynamic>> incoming, Map<String, dynamic> seen) async {
  var added = 0;
  final existing = await db.notesDao.watchAll().first;
  final claimed = {for (final v in seen.values) (v as Map)['id']};
  final keys = <String>{}; // of a whole-library import
  final parsed = <(String, String, String, int, String)>[];
  for (final raw in incoming) {
    final title = (raw['title'] as String? ?? '').trim();
    final created = raw['created'] as int? ?? 0;
    var text = (raw['body'] as String? ?? '').replaceAll('\r\n', '\n').trim();
    // Notes repeats the title as the first line.
    if (title.isNotEmpty && text.split('\n').first.trim() == title) {
      text = text.substring(text.split('\n').first.length).trim();
    }
    if (title.isEmpty && text.isEmpty) continue;
    final name = title.isEmpty ? text.split('\n').first : title;
    final hash = _hash(text);
    var key = '$created|$name';
    final copy = raw['copy'] as int? ?? 1;
    if (copy > 1) key = '$key#$copy';
    if (raw['uid'] != null) {
      for (var n = 2; !keys.add(key); n++) {
        key = '$created|$name#$n';
      }
    }
    parsed.add((key, name, text, created, hash));
  }
  for (final (key, name, text, created, hash) in parsed) {
    // 0: the Shortcut sent text only, without a date.
    final date = created == 0 ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(created * 1000);

    var known = seen[key] as Map?;
    if (known == null && created > 0) {
      // Renamed in Notes: same creation time and same text.
      final old = [for (final k in seen.keys)
        if (k.startsWith('$created|') && !keys.contains(k) && (seen[k] as Map)['hash'] == hash) k];
      if (old.length == 1) {
        known = seen.remove(old.single) as Map;
        seen[key] = known;
        final n = await db.notesDao.getNote(known['id'] as int);
        if (n != null && '$created|${n.title}' == old.single) {
          await db.notesDao.updateNote(n.id, NotesCompanion(title: Value(name)));
        }
      }
    }
    if (known == null) {
      // Already imported on another of the user's devices.
      final twin = existing.where((n) =>
          !claimed.contains(n.id) && n.title == name && (created > 0
              ? n.createdAt.millisecondsSinceEpoch ~/ 1000 == created
              : n.timeLabel == 'Apple Notes')).firstOrNull;
      final id = twin?.id ??
          await db.notesDao.insertNote(NotesCompanion.insert(
            title: name,
            body: Value(text),
            timeLabel: 'Apple Notes',
            createdAt: Value(date),
            updatedAt: Value(date), // keeps a first import below recent notes
          ));
      seen[key] = {'id': id, 'hash': hash};
      claimed.add(id);
      if (twin == null) added++;
      continue;
    }
    if (known['hash'] == hash) continue;
    final note = await db.notesDao.getNote(known['id'] as int);
    if (note == null) continue; // deleted in TaskEra
    final mine = _hash(BlockDocument.plainTextOf(note.body).trim());
    if (mine == known['hash']) {
      await db.notesDao.updateNote(
          note.id, NotesCompanion(body: Value(text), updatedAt: Value(DateTime.now())));
    } else if (mine != hash) {
      continue; // edited in TaskEra
    }
    seen[key] = {'id': note.id, 'hash': hash};
  }
  return added;
}

/// Whether Apple Notes import is on. Nothing is shown while it works.
class AppleNotesNotifier extends StateNotifier<bool> {
  AppleNotesNotifier(this._db, this._prefs)
      : super(appleNotesSupported && (_prefs.getBool(_kOn) ?? false)) {
    if (!appleNotesSupported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') await refresh();
    });
    refresh();
  }

  static const _kOn = 'kaal.appleNotes';
  static const _kSeen = 'kaal.appleNotes.seen';
  static const _channel = MethodChannel('taskera/apple_notes');

  final AppDatabase _db;
  final SharedPreferences _prefs;
  Future<void>? _running;
  bool _again = false;
  DateTime? _readAt;

  /// Notes imported on this device so far.
  late final received = ValueNotifier<int>(
      (jsonDecode(_prefs.getString(_kSeen) ?? '{}') as Map).length);

  Future<void> setOn(bool on) async {
    await _prefs.setBool(_kOn, on);
    if (!mounted) return;
    state = on;
    await refresh();
  }

  Future<int> _store(List<Map<dynamic, dynamic>> notes) async {
    final seen = jsonDecode(_prefs.getString(_kSeen) ?? '{}') as Map<String, dynamic>;
    final added = await _db.transaction(() => importAppleNotes(_db, notes, seen));
    await _prefs.setString(_kSeen, jsonEncode(seen));
    received.value = seen.length;
    return added;
  }

  /// Any platform: stores the copied text as a note, no Shortcut needed.
  /// Returns false when the clipboard has no text.
  Future<bool> pasteNote() async {
    final text = ((await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '').trim();
    if (text.isEmpty) return false;
    final title = text.split('\n').first.trim();
    await _store([{'title': title, 'body': text}]);
    return true;
  }

  /// macOS: imports all of Apple Notes. Returns (found, added), or null if
  /// [quiet] and it would disturb the user. Throws [PlatformException].
  Future<(int, int)?> importAll({bool quiet = false}) async {
    while (_running != null) {
      await _running;
    }
    final work = Completer<void>();
    _running = work.future;
    try {
      final notes = await _channel.invokeListMethod<Map<dynamic, dynamic>>('readAll', quiet);
      if (notes == null) return null;
      _readAt = DateTime.now();
      return (notes.length, await _store(notes));
    } finally {
      _running = null;
      work.complete();
    }
  }

  /// Stores notes the Shortcut has sent. Off: they wait until it is turned on.
  Future<void> refresh() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    final last = _readAt;
    if (appleNotesDirect && state &&
        (last == null || DateTime.now().difference(last).inMinutes >= 15)) {
      _readAt = DateTime.now();
      // After the queue below, which sets _running first.
      Future.microtask(() => importAll(quiet: true)).catchError((Object e) {
        debugPrint('[apple notes] $e');
        return null;
      });
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      // Off: what the Shortcut sends waits. Never switched: sending is consent.
      if (!state && (appleNotesDirect || _prefs.containsKey(_kOn))) return;
      try {
        final notes =
            await _channel.invokeListMethod<Map<dynamic, dynamic>>('pending') ?? const [];
        if (notes.isEmpty) continue;
        await _store(notes);
        if (!state) {
          await _prefs.setBool(_kOn, true);
          if (mounted) state = true;
        }
        await _channel.invokeMethod<void>('done', [for (final n in notes) n['file']]);
        _again = true; // they come in batches
      } catch (e) {
        debugPrint('[apple notes] $e'); // kept on disk; retried next time
        return;
      }
    } while (_again && mounted);
  }
}

final appleNotesProvider = StateNotifierProvider<AppleNotesNotifier, bool>((ref) =>
    AppleNotesNotifier(ref.watch(appDatabaseProvider), ref.watch(sharedPreferencesProvider)));
