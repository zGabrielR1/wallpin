import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/history_screen.dart';
import 'screens/settings_screen.dart';
import 'services/history_store.dart';
import 'services/pinterest_browser.dart';
import 'services/pinterest_session.dart';
import 'services/prefetch_service.dart';
import 'services/scheduler_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final session = PinterestSession(prefs);
  final history = HistoryStore(prefs);
  await history.load();
  // Pick up wallpapers the native worker set while the app was closed.
  await history.importPending();

  // Idempotent: (re)applies the saved auto-change schedule to the native
  // WorkManager (UPDATE policy — never duplicates).
  await SchedulerService.apply(prefs);

  final browser = PinterestBrowser();
  runApp(WallPinApp(
    session: session,
    history: history,
    browser: browser,
    prefetch: PrefetchService(prefs, browser),
  ));
}

class WallPinApp extends StatelessWidget {
  final PinterestSession session;
  final HistoryStore history;
  final PinterestBrowser browser;
  final PrefetchService prefetch;

  const WallPinApp({
    super.key,
    required this.session,
    required this.history,
    required this.browser,
    required this.prefetch,
  });

  @override
  Widget build(BuildContext context) {
    final routes = <String, WidgetBuilder>{
      '/': (_) => HomeScreen(history: history, browser: browser, prefetch: prefetch),
      '/login': (_) => LoginScreen(session: session),
      '/history': (_) => HistoryScreen(history: history),
      '/settings': (_) => SettingsScreen(session: session, history: history, prefetch: prefetch),
    };
    return MaterialApp(
      title: 'WallPin',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.red),
      darkTheme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.red, brightness: Brightness.dark),
      initialRoute: session.isLoggedIn ? '/' : '/login',
      // By default '/login' would also build '/' underneath it.
      onGenerateInitialRoutes: (name) => [
        MaterialPageRoute<void>(settings: RouteSettings(name: name), builder: routes[name] ?? routes['/']!),
      ],
      routes: routes,
    );
  }
}
