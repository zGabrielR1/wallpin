import 'package:shared_preferences/shared_preferences.dart';

import 'categories.dart';
import 'filter_service.dart';
import 'konachan_source.dart';
import 'openverse_source.dart';
import 'pinterest_browser.dart';
import 'pinterest_scraper.dart';
import 'safebooru_source.dart';
import 'source_settings.dart';
import 'wallhaven_source.dart';
import 'wallpaper_source.dart';

/// Builds the enabled wallpaper sources from saved settings.
///
/// Pinterest is always on (it is the app's original feed). When [category] is
/// given (the roulette picks one enabled category per roll), its per-source
/// terms override the user's own tags/queries.
List<WallpaperSource> buildSources(
  SharedPreferences prefs, {
  required PinterestBrowser browser,
  WallpaperCategory? category,
}) {
  final s = SourceSettings.load(prefs);
  final filters = FilterService(prefs);
  final portraitOnly = filters.portraitOnly;
  return [
    if (s.wallhavenEnabled)
      WallhavenSource(
        query: category?.wallhaven ?? s.wallhavenQuery,
        categories: s.wallhavenCategories,
        purity: s.wallhavenPurity,
        sorting: s.wallhavenSorting,
        apiKey: s.wallhavenApiKey,
        portraitOnly: portraitOnly,
      ),
    // Konachan only has landscape images; the filter would drop every one.
    if (s.konachanEnabled && !portraitOnly)
      KonachanSource(
        host: s.konachanSafe ? 'konachan.net' : 'konachan.com',
        tags: category?.konachan ?? s.konachanTags,
        safeOnly: s.konachanSafe,
      ),
    if (s.safebooruEnabled)
      SafebooruSource(
        tags: category?.safebooru ?? s.safebooruTags,
        minHeight: portraitOnly ? filters.minHeight : null,
      ),
    if (s.openverseEnabled)
      OpenverseSource(
        query: category?.openverse ?? s.openverseQuery,
        portraitOnly: portraitOnly,
        apiKey: s.openverseApiKey,
      ),
    PinterestScraper(filters, browser, boards: s.boards, queryOverride: category?.pinterest),
  ];
}
