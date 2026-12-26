import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// The app's single headless WebView, which shares its cookies with the login
/// screen.
///
/// A roll and a background refill can both want the feed at once. They would
/// navigate the page from under each other, so [extract] runs one at a time.
class PinterestBrowser {
  HeadlessInAppWebView? _webView;
  Future<void> _tail = Future.value();

  /// Opens [url], scrolls [scrollRounds] times, then returns the result of [js].
  Future<Object?> extract(String url, {required String js, int scrollRounds = 4}) {
    final result = _tail.then((_) => _extract(url, js, scrollRounds));
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<Object?> _extract(String url, String js, int scrollRounds) async {
    final request = URLRequest(url: WebUri(url));
    var webView = _webView;
    if (webView == null) {
      webView = HeadlessInAppWebView(initialUrlRequest: request);
      await webView.run();
      _webView = webView;
    } else {
      await webView.webViewController?.loadUrl(urlRequest: request);
    }
    final controller = webView.webViewController;
    if (controller == null) throw StateError('Pinterest WebView did not start');

    // Give the SPA time to boot.
    await Future<void>.delayed(const Duration(seconds: 4));
    for (var i = 0; i < scrollRounds; i++) {
      await controller.evaluateJavascript(source: 'window.scrollBy(0, window.innerHeight * 3);');
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    return controller.evaluateJavascript(source: js);
  }
}
