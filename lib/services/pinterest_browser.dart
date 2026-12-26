import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Runs scripts on Pinterest pages in a headless WebView, which shares its
/// cookies with the login screen.
///
/// A roll and a background refill can both want the feed at once. WebViews are
/// heavy, so [extract] runs one at a time.
class PinterestBrowser {
  Future<void> _tail = Future.value();

  /// Opens [url], scrolls [scrollRounds] times, then returns the result of [js].
  Future<Object?> extract(String url, {required String js, int scrollRounds = 4}) {
    final result = _tail.then((_) => _extract(url, js, scrollRounds));
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<Object?> _extract(String url, String js, int scrollRounds) async {
    // A new WebView each time: it is attached to the current Android activity,
    // which is recreated whenever a new wallpaper changes the system colors.
    final webView = HeadlessInAppWebView(initialUrlRequest: URLRequest(url: WebUri(url)));
    try {
      await webView.run();
      return await _scrollAndRun(webView, js, scrollRounds);
    } finally {
      await webView.dispose();
    }
  }

  Future<Object?> _scrollAndRun(HeadlessInAppWebView webView, String js, int scrollRounds) async {
    final controller = webView.webViewController;
    if (controller == null) throw StateError('Pinterest WebView did not start');

    // Give the SPA time to boot.
    await Future<void>.delayed(const Duration(seconds: 4));
    for (var i = 0; i < scrollRounds; i++) {
      await controller.evaluateJavascript(source: 'window.scrollBy(0, window.innerHeight * 3);');
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    return await controller.evaluateJavascript(source: js);
  }
}
