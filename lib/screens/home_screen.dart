import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/wallpaper_entry.dart';
import '../services/candidate_collector.dart';
import '../services/categories.dart';
import '../services/filter_service.dart';
import '../services/history_store.dart';
import '../services/pinterest_browser.dart';
import '../services/prefetch_service.dart';
import '../services/source_registry.dart';
import '../services/wallpaper_service.dart';
import '../widgets/roulette_button.dart';

/// Main screen: current wallpaper + big "roulette" button.
class HomeScreen extends StatefulWidget {
  final HistoryStore history;
  final PinterestBrowser browser;
  final PrefetchService prefetch;
  const HomeScreen({super.key, required this.history, required this.browser, required this.prefetch});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _busy = false;
  String? _status;
  final _wallpapers = WallpaperService();

  /// Picks up wallpapers the background worker set while we were away.
  late final _lifecycle = AppLifecycleListener(onResume: widget.history.importPending);

  @override
  void initState() {
    super.initState();
    _lifecycle; // Late field: touch it to start listening.
    unawaited(widget.history.importPending());
    unawaited(widget.prefetch.topUp());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _setStatus(String status) {
    if (mounted) setState(() => _status = status);
  }

  Future<void> _roulette() async {
    setState(() => _busy = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final category = randomCategory(prefs);
      _setStatus(category == null ? 'Rolling across your sources…' : 'Rolling in “${category.name}”…');

      final result = await collectCandidates(
        buildSources(prefs, browser: widget.browser, category: category),
        FilterService(prefs),
      );
      final candidates = result.candidates;
      if (candidates.isEmpty) {
        final detail = result.errors.isEmpty ? '' : ' (${result.errors.join('; ')})';
        _setStatus('No wallpapers found. Try other categories or keywords in Settings, or check your Pinterest login.$detail');
        return;
      }
      final pick = candidates[Random().nextInt(candidates.length)];
      _setStatus('Setting “${(pick.title ?? pick.pinId).characters.take(60)}”…');

      final file = await _wallpapers.downloadToCache(pick.imageUrl, pick.pinId);
      await _wallpapers.setWallpaper(file);
      await widget.history.add(WallpaperEntry(
        id: pick.pinId,
        pageUrl: pick.pageUrl,
        imageUrl: pick.imageUrl,
        title: pick.title,
        savedAt: DateTime.now(),
        localPath: file.path,
      ));
      _setStatus('Wallpaper set! 🎲 Roll again or check History.');
      // Keep the background worker's queue filled (the wallpaper is already set).
      unawaited(widget.prefetch.topUp());
    } catch (e) {
      _setStatus('Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.history, builder: (context, _) => _buildPage(context));

  Widget _buildPage(BuildContext context) {
    final latest = widget.history.entries.isEmpty ? null : widget.history.entries.first;
    return Scaffold(
      appBar: AppBar(
        title: const Text('WallPin 🎲'),
        actions: [
          IconButton(icon: const Icon(Icons.history), tooltip: 'History', onPressed: () => Navigator.pushNamed(context, '/history')),
          IconButton(icon: const Icon(Icons.settings), tooltip: 'Settings', onPressed: () => Navigator.pushNamed(context, '/settings')),
        ],
      ),
      body: Center(
        // Long titles or error details must scroll, not overflow.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (latest != null && File(latest.localPath).existsSync())
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.file(File(latest.localPath), height: 320, fit: BoxFit.cover),
                )
              else
                const Icon(Icons.wallpaper, size: 96),
              const SizedBox(height: 16),
              if (latest?.title != null) Text(latest!.title!, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 8),
              if (_status != null) Text(_status!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 24),
              RouletteButton(onPressed: _busy ? null : _roulette, busy: _busy),
              TextButton(
                onPressed: () => Navigator.pushNamed(context, '/history'),
                child: Text('History (${widget.history.entries.length} cached)'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
