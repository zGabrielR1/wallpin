import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallpin/services/pinterest_browser.dart';
import 'package:wallpin/services/prefetch_service.dart';
import 'package:wallpin/services/wallpaper_source.dart';

List<PinCandidate> _pins(String prefix, int n) =>
    [for (var i = 0; i < n; i++) PinCandidate(pinId: '$prefix$i', pageUrl: 'p', imageUrl: 'i')];

void main() {
  late Directory dir;
  late SharedPreferences prefs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wallpin_queue');
    SharedPreferences.setMockInitialValues({'extra_boards': 'https://www.pinterest.com/u/b/\n'});
    prefs = await SharedPreferences.getInstance();
  });
  tearDown(() => dir.delete(recursive: true));

  PrefetchService service(Future<List<PinCandidate>> Function() collect) =>
      PrefetchService(prefs, PinterestBrowser(), cacheDir: () async => dir, collect: collect);

  Map<String, dynamic> queue() =>
      jsonDecode(File('${dir.path}/wallpin_queue.json').readAsStringSync()) as Map<String, dynamic>;

  test('topUp writes the schema the native worker reads, capped at 30', () async {
    await service(() async => _pins('a', 50)).topUp();
    final q = queue();
    expect(q.keys.toSet(), {'urls', 'boards'});
    expect(q['urls'], hasLength(30));
    expect((q['urls'] as List).first.keys.toSet(), {'id', 'pageUrl', 'imageUrl', 'title'});
    expect(q['boards'], ['https://www.pinterest.com/u/b/']);
  });

  test('boards reach the worker even when nothing was found', () async {
    await service(() async => []).topUp();
    expect(queue()['boards'], hasLength(1));
  });

  test('overlapping topUps share one refill, and a full queue skips it', () async {
    var calls = 0;
    final s = service(() async {
      calls++;
      return _pins('a', 20);
    });
    await Future.wait([s.topUp(), s.topUp()]);
    await s.topUp();
    expect(calls, 1);
  });

  test('reset discards queued and in-flight results from the old settings', () async {
    final old = Completer<List<PinCandidate>>();
    final results = [old.future, Future.value(_pins('new', 3))];
    final s = service(() => results.removeAt(0));
    final running = s.topUp();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final reset = s.reset();
    old.complete(_pins('old', 20));
    await Future.wait([running, reset]);
    expect((queue()['urls'] as List).map((e) => e['id']).toSet(), {'new0', 'new1', 'new2'});
  });

  test('a failing refill does not throw', () async {
    await service(() async => throw Exception('offline')).topUp();
  });
}
