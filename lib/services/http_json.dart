import 'dart:convert';

import 'package:http/http.dart' as http;

/// Several image hosts reject Dart's default user agent, so every request
/// identifies itself with this one.
const kUserAgent = 'WallPin (personal wallpaper roulette)';

const kApiTimeout = Duration(seconds: 20);

/// One connection pool for the whole app; sources are rebuilt on every roll.
final http.Client sharedHttpClient = http.Client();

/// GETs [uri] and decodes the JSON body. Throws on a non-200 answer, naming
/// [source]. An empty body decodes to null (Safebooru's "no results").
Future<Object?> getJson(
  http.Client client,
  Uri uri, {
  required String source,
  Map<String, String> headers = const {},
}) async {
  final resp = await client.get(uri, headers: {'User-Agent': kUserAgent, ...headers}).timeout(kApiTimeout);
  if (resp.statusCode != 200) {
    throw Exception('$source search failed: HTTP ${resp.statusCode}');
  }
  if (resp.body.trim().isEmpty) return null;
  return jsonDecode(resp.body);
}
