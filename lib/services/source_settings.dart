import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Every per-source knob from Settings, with its key and default in one place.
class SourceSettings {
  final bool wallhavenEnabled;
  final String wallhavenQuery;
  final String wallhavenApiKey;
  final String wallhavenPurity;
  final String wallhavenCategories;
  final String wallhavenSorting;
  final bool konachanEnabled;
  final String konachanTags;
  final bool konachanSafe;
  final bool safebooruEnabled;
  final String safebooruTags;
  final bool openverseEnabled;
  final String openverseQuery;
  final String openverseApiKey;

  /// Raw multi-line text; use [boards] for the parsed list.
  final String extraBoards;

  const SourceSettings({
    this.wallhavenEnabled = true,
    this.wallhavenQuery = '',
    this.wallhavenApiKey = '',
    this.wallhavenPurity = '100',
    this.wallhavenCategories = '111',
    this.wallhavenSorting = 'random',
    this.konachanEnabled = false,
    this.konachanTags = '',
    this.konachanSafe = true,
    this.safebooruEnabled = true,
    this.safebooruTags = '',
    this.openverseEnabled = false,
    this.openverseQuery = '',
    this.openverseApiKey = '',
    this.extraBoards = '',
  });

  factory SourceSettings.load(SharedPreferences p) {
    const d = SourceSettings();
    return SourceSettings(
      wallhavenEnabled: p.getBool('wallhaven_enabled') ?? d.wallhavenEnabled,
      wallhavenQuery: p.getString('wallhaven_query') ?? d.wallhavenQuery,
      wallhavenApiKey: (p.getString('wallhaven_apikey') ?? d.wallhavenApiKey).trim(),
      wallhavenPurity: p.getString('wallhaven_purity') ?? d.wallhavenPurity,
      wallhavenCategories: p.getString('wallhaven_categories') ?? d.wallhavenCategories,
      wallhavenSorting: p.getString('wallhaven_sorting') ?? d.wallhavenSorting,
      konachanEnabled: p.getBool('konachan_enabled') ?? d.konachanEnabled,
      konachanTags: p.getString('konachan_tags') ?? d.konachanTags,
      konachanSafe: p.getBool('konachan_safe') ?? d.konachanSafe,
      safebooruEnabled: p.getBool('safebooru_enabled') ?? d.safebooruEnabled,
      safebooruTags: p.getString('safebooru_tags') ?? d.safebooruTags,
      openverseEnabled: p.getBool('openverse_enabled') ?? d.openverseEnabled,
      openverseQuery: p.getString('openverse_query') ?? d.openverseQuery,
      openverseApiKey: (p.getString('openverse_apikey') ?? d.openverseApiKey).trim(),
      extraBoards: p.getString('extra_boards') ?? d.extraBoards,
    );
  }

  Map<String, Object> _toPrefs() => {
        'wallhaven_enabled': wallhavenEnabled,
        'wallhaven_query': wallhavenQuery,
        'wallhaven_apikey': wallhavenApiKey.trim(),
        'wallhaven_purity': wallhavenPurity,
        'wallhaven_categories': wallhavenCategories,
        'wallhaven_sorting': wallhavenSorting,
        'konachan_enabled': konachanEnabled,
        'konachan_tags': konachanTags,
        'konachan_safe': konachanSafe,
        'safebooru_enabled': safebooruEnabled,
        'safebooru_tags': safebooruTags,
        'openverse_enabled': openverseEnabled,
        'openverse_query': openverseQuery,
        'openverse_apikey': openverseApiKey.trim(),
        'extra_boards': extraBoards,
      };

  Future<void> save(SharedPreferences p) async {
    for (final MapEntry(:key, :value) in _toPrefs().entries) {
      if (value is bool) {
        await p.setBool(key, value);
      } else {
        await p.setString(key, value as String);
      }
    }
  }

  /// Public Pinterest board URLs, one per line in Settings.
  List<String> get boards => extraBoards.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  /// Equal for two configurations that would fetch the same things.
  String get fingerprint => jsonEncode(_toPrefs());
}
