import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds "am I logged into Pinterest?" state.
///
/// Actual cookies live inside the WebView cookie jar, shared by the login
/// screen and [PinterestBrowser]. Only a flag and the username are stored
/// here; the password never touches app code.
class PinterestSession extends ChangeNotifier {
  static const _kLoggedIn = 'pinterest_logged_in';
  static const _kUsername = 'pinterest_username';

  final SharedPreferences prefs;

  PinterestSession(this.prefs);

  bool get isLoggedIn => prefs.getBool(_kLoggedIn) ?? false;
  String? get username => prefs.getString(_kUsername);

  Future<void> setLoggedIn(String? detectedUsername) async {
    await prefs.setBool(_kLoggedIn, true);
    if (detectedUsername != null) await prefs.setString(_kUsername, detectedUsername);
    notifyListeners();
  }

  /// Clears the WebView cookies too, so the next login starts fresh.
  Future<void> logout() async {
    await CookieManager.instance().deleteAllCookies();
    await prefs.setBool(_kLoggedIn, false);
    await prefs.remove(_kUsername);
    notifyListeners();
  }
}
