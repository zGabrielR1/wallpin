import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallpin/services/filter_service.dart';
import 'package:wallpin/services/pinterest_scraper.dart';

void main() {
  Future<FilterService> filters() async {
    SharedPreferences.setMockInitialValues({});
    return FilterService(await SharedPreferences.getInstance());
  }

  test('portrait feed thumbnails survive the min-height filter', () async {
    final pins = PinterestScraper.parseExtracted('''[
      {"id": "1", "img": "https://i.pinimg.com/236x/a.jpg", "title": "", "w": 236, "h": 419},
      {"id": "2", "img": "https://i.pinimg.com/236x/b.jpg", "title": "x", "w": 236, "h": 150},
      {"id": "3", "img": "https://i.pinimg.com/236x/c.jpg", "title": "x", "w": 0, "h": 0}
    ]''');
    expect(pins.first.title, isNull);
    // 1: portrait, 2: landscape, 3: not loaded yet so unknown.
    expect((await filters()).apply(pins).map((p) => p.pinId), ['1', '3']);
  });

  test('parseBoard takes the largest thumbnail and skips videos', () {
    final pins = PinterestScraper.parseBoard({
      'data': {
        'pins': [
          {
            'id': 1,
            'images': {
              '236x': {'url': 'small', 'width': 236, 'height': 419},
              '564x': {'url': 'big', 'width': 564, 'height': 1002},
            },
          },
          {'id': 2, 'is_video': true, 'images': {'564x': {'url': 'v'}}},
          {'id': 3},
        ],
      },
    });
    expect(pins.single.imageUrl, 'big');
    expect(pins.single.height, 1002);
  });

  test('malformed payloads give no pins', () {
    expect(PinterestScraper.parseExtracted(null), isEmpty);
    expect(PinterestScraper.parseExtracted('nope'), isEmpty);
    expect(PinterestScraper.parseBoard({'data': []}), isEmpty);
  });
}
