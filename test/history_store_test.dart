import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallpin/models/wallpaper_entry.dart';
import 'package:wallpin/services/history_store.dart';

void main() {
  late Directory dir;
  late HistoryStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wallpin_history');
    SharedPreferences.setMockInitialValues({'history_max_entries': 2, 'history_retention_days': 30});
    store = HistoryStore(await SharedPreferences.getInstance(), cacheDir: () async => dir);
  });
  tearDown(() => dir.delete(recursive: true));

  File image(String name) => File('${dir.path}/$name.jpg')..writeAsStringSync('x');

  WallpaperEntry entry(String id, File f, {int daysAgo = 0}) => WallpaperEntry(
        id: id,
        pageUrl: '',
        imageUrl: '',
        savedAt: DateTime.now().subtract(Duration(days: daysAgo)),
        localPath: f.path,
      );

  void writePending(List<Map<String, Object?>> records) =>
      File('${dir.path}/wallpin_pending_history.json').writeAsStringSync(jsonEncode(records));

  test('over-limit entries lose their file', () async {
    final a = image('a'), b = image('b'), c = image('c');
    await store.add(entry('a', a, daysAgo: 2));
    await store.add(entry('b', b, daysAgo: 1));
    await store.add(entry('c', c));
    expect(store.entries.map((e) => e.id), ['c', 'b']);
    expect(a.existsSync(), isFalse);
    expect(b.existsSync(), isTrue);
  });

  test('expired entries lose their file too', () async {
    final old = image('old');
    await store.add(entry('old', old, daysAgo: 31));
    expect(store.entries, isEmpty);
    expect(old.existsSync(), isFalse);
  });

  test('re-adding an image replaces its entry and keeps the shared file', () async {
    final a = image('a');
    await store.add(entry('a', a, daysAgo: 1));
    await store.add(entry('a', a));
    expect(store.entries, hasLength(1));
    expect(a.existsSync(), isTrue);
  });

  test('importPending keeps the time the worker set the wallpaper', () async {
    final millis = DateTime.now().subtract(const Duration(days: 3)).millisecondsSinceEpoch;
    writePending([
      {'id': 'n', 'localPath': image('n').path, 'savedAtMillis': millis, 'title': null},
    ]);
    expect(await store.importPending(), 1);
    expect(store.entries.single.savedAt.millisecondsSinceEpoch, millis);
    expect(await store.importPending(), 0); // handoff file is consumed
  });

  test('importPending reads the pre-0.5.0 timestamp key and sorts by date', () async {
    await store.add(entry('new', image('new')));
    final millis = DateTime.now().subtract(const Duration(days: 3)).millisecondsSinceEpoch;
    writePending([
      {'id': 'old', 'localPath': image('old').path, 'savedAt': millis},
      {'id': 'gone', 'localPath': '${dir.path}/missing.jpg', 'savedAt': millis},
    ]);
    expect(await store.importPending(), 1);
    expect(store.entries.map((e) => e.id), ['new', 'old']);
  });

  test('importPending survives a corrupt handoff file', () async {
    File('${dir.path}/wallpin_pending_history.json').writeAsStringSync('[{');
    expect(await store.importPending(), 0);
  });
}
