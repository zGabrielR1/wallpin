import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wallpin/services/wallpaper_service.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('wallpin_dl'));
  tearDown(() => dir.delete(recursive: true));

  const thumb = 'https://i.pinimg.com/564x/a/b.jpg';

  Future<File> download(MockClientHandler handler) =>
      WallpaperService(client: MockClient(handler), cacheDir: () async => dir).downloadToCache(thumb, '1');

  test('falls back to the thumbnail when the original is missing', () async {
    final file = await download((r) async =>
        r.url.path.contains('originals') ? http.Response('', 403) : http.Response('IMG', 200, headers: {'content-type': 'image/jpeg'}));
    expect(file.readAsStringSync(), 'IMG');
  });

  test('rejects an HTML page served with status 200', () {
    expect(
      download((_) async => http.Response('<html>', 200, headers: {'content-type': 'text/html'})),
      throwsA(isA<Exception>()),
    );
  });
}
