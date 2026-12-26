import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallpin/services/candidate_collector.dart';
import 'package:wallpin/services/filter_service.dart';
import 'package:wallpin/services/pinterest_browser.dart';
import 'package:wallpin/services/source_registry.dart';
import 'package:wallpin/services/source_settings.dart';
import 'package:wallpin/services/wallpaper_source.dart';

class _Fake implements WallpaperSource {
  @override
  final String name;
  final Future<List<PinCandidate>> Function() run;
  _Fake(this.name, this.run);
  @override
  Future<List<PinCandidate>> fetch({int scrollRounds = 4}) => run();
}

void main() {
  Future<SharedPreferences> prefs(Map<String, Object> values) {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  test('failing and stuck sources are reported without sinking the rest', () async {
    final result = await collectCandidates(
      [
        _Fake('Bad', () async => throw Exception('403')),
        _Fake('Stuck', () => Future.delayed(const Duration(seconds: 2), () => [])),
        _Fake('Good', () async => [PinCandidate(pinId: 'g', pageUrl: '', imageUrl: '')]),
      ],
      FilterService(await prefs({})),
      timeout: const Duration(milliseconds: 100),
    );
    expect(result.candidates.single.pinId, 'g');
    expect(result.errors, hasLength(2));
  });

  test('landscape-only Konachan is skipped while portrait-only is on', () async {
    Future<List<String>> names(bool portraitOnly) async => buildSources(
          await prefs({'konachan_enabled': true, 'filter_portrait_only': portraitOnly}),
          browser: PinterestBrowser(),
        ).map((s) => s.name).toList();
    expect(await names(true), isNot(contains('Konachan')));
    expect(await names(false), contains('Konachan'));
  });

  test('source settings round-trip through preferences', () async {
    final p = await prefs({});
    const s = SourceSettings(wallhavenEnabled: false, openverseQuery: 'art', extraBoards: ' a \n\nb');
    await s.save(p);
    expect(SourceSettings.load(p).fingerprint, s.fingerprint);
    expect(SourceSettings.load(p).boards, ['a', 'b']);
  });
}
