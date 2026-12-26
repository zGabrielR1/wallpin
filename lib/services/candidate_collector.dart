import 'filter_service.dart';
import 'wallpaper_source.dart';

class CollectResult {
  final List<PinCandidate> candidates;

  /// `Source: reason` for each source that failed.
  final List<String> errors;

  const CollectResult(this.candidates, this.errors);
}

/// Queries every source at the same time and filters the combined results.
/// A failing or stuck source is reported in [CollectResult.errors] and never
/// sinks the others.
Future<CollectResult> collectCandidates(
  List<WallpaperSource> sources,
  FilterService filters, {
  int scrollRounds = 4,
  Duration timeout = const Duration(seconds: 60),
}) async {
  final errors = <String>[];
  final results = await Future.wait(sources.map((s) async {
    try {
      return await s.fetch(scrollRounds: scrollRounds).timeout(timeout);
    } catch (e) {
      errors.add('${s.name}: $e');
      return const <PinCandidate>[];
    }
  }));
  return CollectResult(filters.apply([for (final r in results) ...r]), errors);
}
