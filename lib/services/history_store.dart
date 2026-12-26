import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/wallpaper_entry.dart';

/// Local cache of recently applied wallpapers, newest first.
///
/// - Keeps at most [maxEntries] (user-configurable, default 10).
/// - Drops entries older than [retentionDays] (user-configurable, default 30).
/// - Files live in the app cache dir; dropping an entry deletes its file.
///
/// The app shares one instance: a second one would overwrite its changes.
class HistoryStore extends ChangeNotifier {
  static const _kJson = 'history_json';
  static const _kMax = 'history_max_entries';
  static const _kRetentionDays = 'history_retention_days';

  final SharedPreferences prefs;
  final Future<Directory> Function() _cacheDir;
  final List<WallpaperEntry> entries = [];

  Future<int>? _importing;

  HistoryStore(this.prefs, {Future<Directory> Function() cacheDir = getTemporaryDirectory}) : _cacheDir = cacheDir;

  static int maxEntriesOf(SharedPreferences p) => p.getInt(_kMax) ?? 10;
  static int retentionDaysOf(SharedPreferences p) => p.getInt(_kRetentionDays) ?? 30;

  int get maxEntries => maxEntriesOf(prefs);
  int get retentionDays => retentionDaysOf(prefs);

  Future<void> setConfig({int? maxEntries, int? retentionDays}) async {
    if (maxEntries != null) await prefs.setInt(_kMax, maxEntries.clamp(1, 100));
    if (retentionDays != null) await prefs.setInt(_kRetentionDays, retentionDays.clamp(1, 365));
    await _pruneAndSave();
  }

  Future<void> load() async {
    entries.clear();
    final raw = prefs.getString(_kJson);
    if (raw == null) return;
    try {
      final list = jsonDecode(raw) as List;
      entries.addAll(list.whereType<Map<String, dynamic>>().map(WallpaperEntry.fromJson));
    } catch (_) {
      // Corrupt cache → keep whatever parsed.
    }
    await _pruneAndSave();
  }

  Future<void> add(WallpaperEntry entry) async {
    await _insert(entry);
    await _pruneAndSave();
  }

  /// Imports records left by the native WallpaperWorker
  /// (`wallpin_pending_history.json` in the cache dir) into the history.
  /// Returns how many were imported. Overlapping calls share one import.
  Future<int> importPending() => _importing ??= _importPending().whenComplete(() => _importing = null);

  Future<int> _importPending() async {
    var added = 0;
    try {
      final dir = await _cacheDir();
      final pending = File('${dir.path}/wallpin_pending_history.json');
      if (!await pending.exists()) return 0;
      // Claim the file first, so a record the worker writes meanwhile goes to
      // a new file instead of being deleted with this one.
      final claimed = await pending.rename('${pending.path}.importing');
      final list = jsonDecode(await claimed.readAsString()) as List;
      await claimed.delete();

      for (final e in list.whereType<Map<String, dynamic>>()) {
        final id = e['id'] as String?;
        final localPath = e['localPath'] as String?;
        if (id == null || id.isEmpty || localPath == null) continue;
        if (!await File(localPath).exists()) continue;
        // Workers up to 0.4.0 wrote the timestamp as `savedAt`.
        final millis = (e['savedAtMillis'] ?? e['savedAt']) as num?;
        await _insert(WallpaperEntry(
          id: id,
          pageUrl: e['pageUrl'] as String? ?? '',
          imageUrl: e['imageUrl'] as String? ?? '',
          title: e['title'] as String?,
          savedAt: millis == null ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(millis.toInt()),
          localPath: localPath,
        ));
        added++;
      }
    } catch (_) {
      // Unreadable handoff file: the wallpapers are set, only the record is lost.
    }
    if (added > 0) await _pruneAndSave();
    return added;
  }

  /// Puts [entry] in its place by date, replacing an older record of the same image.
  Future<void> _insert(WallpaperEntry entry) async {
    await _dropWhere((e) => e.id == entry.id, keepFile: entry.localPath);
    final at = entries.indexWhere((e) => !e.savedAt.isAfter(entry.savedAt));
    entries.insert(at < 0 ? entries.length : at, entry);
  }

  Future<void> _pruneAndSave() async {
    final cutoff = DateTime.now().subtract(Duration(days: retentionDays));
    await _dropWhere((e) => e.savedAt.isBefore(cutoff));
    if (entries.length > maxEntries) {
      final extra = entries.skip(maxEntries).toSet();
      await _dropWhere(extra.contains);
    }
    await prefs.setString(_kJson, jsonEncode(entries.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  /// Removes matching entries and deletes their files, except [keepFile] and
  /// any file a remaining entry still shows.
  Future<void> _dropWhere(bool Function(WallpaperEntry) test, {String? keepFile}) async {
    final dropped = entries.where(test).toList();
    entries.removeWhere(dropped.contains);
    final inUse = {for (final e in entries) e.localPath, if (keepFile != null) keepFile};
    for (final e in dropped) {
      if (inUse.contains(e.localPath)) continue;
      try {
        await File(e.localPath).delete();
      } catch (_) {} // Already gone.
    }
  }
}
