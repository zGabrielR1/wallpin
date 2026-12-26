import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'candidate_collector.dart';
import 'categories.dart';
import 'filter_service.dart';
import 'pinterest_browser.dart';
import 'source_registry.dart';
import 'source_settings.dart';
import 'wallpaper_source.dart';

/// Foreground refill for the background worker's queue.
///
/// The native WallpaperWorker can't render Pinterest's JS feed (no WebView
/// in the background), so while the app is open we scrape candidates here
/// and stash URLs in `wallpin_queue.json` (same cache dir the worker reads).
/// Schema (shared with WallpaperWorker.kt — keep in sync):
/// ```json
/// {"urls": [{"id","pageUrl","imageUrl","title"}], "boards": ["https://..."]}
/// ```
class PrefetchService {
  static const _target = 15;
  static const _max = 30;

  final SharedPreferences prefs;
  final Future<Directory> Function() _cacheDir;
  final Future<List<PinCandidate>> Function() _collect;

  Future<void>? _running;

  /// Bumped by [reset] so a refill started under old settings is discarded.
  int _generation = 0;

  PrefetchService(
    this.prefs,
    PinterestBrowser browser, {
    Future<Directory> Function() cacheDir = getTemporaryDirectory,
    Future<List<PinCandidate>> Function()? collect,
  })  : _cacheDir = cacheDir,
        _collect = collect ?? (() => _collectFromSources(prefs, browser));

  static Future<List<PinCandidate>> _collectFromSources(SharedPreferences prefs, PinterestBrowser browser) async {
    final sources = buildSources(prefs, browser: browser, category: randomCategory(prefs));
    return (await collectCandidates(sources, FilterService(prefs), scrollRounds: 3)).candidates;
  }

  /// Identifies the settings that decide what belongs in the queue.
  static String configFingerprint(SharedPreferences prefs) {
    final f = FilterService(prefs);
    return jsonEncode([
      SourceSettings.load(prefs).fingerprint,
      f.includeKeywords,
      f.excludeKeywords,
      f.portraitOnly,
      selectedCategoryNames(prefs),
    ]);
  }

  Future<int> queueSize() async => (await _readUrls()).length;

  /// Merges fresh candidates into the queue. No-op when it is full enough.
  /// Best-effort: never throws, and overlapping calls share one refill.
  Future<void> topUp() => _running ??= _topUp().catchError((_) {}).whenComplete(() => _running = null);

  /// Empties the queue after a settings change, then refills it, so the
  /// background worker never applies something the user just turned off.
  Future<void> reset() async {
    _generation++;
    await _write(const []);
    // A refill that was already writing may have put old entries back.
    if (_running != null) {
      await _running;
      await _write(const []);
    }
    await topUp();
  }

  Future<void> _topUp() async {
    if (await queueSize() >= _target) return;
    final generation = _generation;
    final fresh = (await _collect()).toList()..shuffle();
    if (generation != _generation) return;

    // Re-read: the worker may have popped entries while we were fetching.
    final urls = await _readUrls();
    final seen = urls.map((e) => e['id']).toSet();
    for (final c in fresh) {
      if (urls.length >= _max) break;
      if (seen.add(c.pinId)) {
        urls.add({'id': c.pinId, 'pageUrl': c.pageUrl, 'imageUrl': c.imageUrl, 'title': c.title});
      }
    }
    await _write(urls);
  }

  Future<List<Map>> _readUrls() async {
    try {
      final json = jsonDecode(await (await _file()).readAsString()) as Map<String, dynamic>;
      return (json['urls'] as List).whereType<Map>().toList();
    } catch (_) {
      return []; // Missing or corrupt → start over.
    }
  }

  /// Temp file + rename, so the worker never reads a half-written queue.
  Future<void> _write(List<Map> urls) async {
    final f = await _file();
    final tmp = File('${f.path}.dart.tmp');
    await tmp.writeAsString(jsonEncode({'urls': urls, 'boards': SourceSettings.load(prefs).boards}));
    await tmp.rename(f.path);
  }

  Future<File> _file() async => File('${(await _cacheDir()).path}/wallpin_queue.json');
}
