import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_cef/webview_cef.dart';

import 'app/app_state.dart';
import 'ui/home_page.dart';
import 'ui/shared/file_drop.dart';
import 'ui/shared/focus_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WebviewManager().initialize(userAgent: 'SmartReader/1.0');
  final app = await AppState.create();
  runApp(SmartReaderApp(app: app));
}

final _navigatorKey = GlobalKey<NavigatorState>();

class SmartReaderApp extends StatelessWidget {
  final AppState app;
  const SmartReaderApp({super.key, required this.app});

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          Provider.value(value: app),
          ChangeNotifierProvider.value(value: app.library),
          ChangeNotifierProvider.value(value: app.settings),
          ChangeNotifierProvider.value(value: app.highlights),
          ChangeNotifierProvider.value(value: app.bookmarks),
          ChangeNotifierProvider.value(value: app.vocab),
          ChangeNotifierProvider.value(value: app.tracker),
          ChangeNotifierProvider.value(value: app.sync),
          ChangeNotifierProvider.value(value: app.auth),
          ChangeNotifierProvider.value(value: app.focus),
          ChangeNotifierProvider.value(value: app.hlReviews),
          ChangeNotifierProvider.value(value: app.knownWords),
          ChangeNotifierProvider.value(value: app.bookCards),
          ChangeNotifierProvider.value(value: app.journal),
          ChangeNotifierProvider.value(value: app.encounters),
          ChangeNotifierProvider.value(value: app.recs),
          ChangeNotifierProvider.value(value: app.aiUsage),
        ],
        child: MaterialApp(
          navigatorKey: _navigatorKey,
          builder: (context, child) => FocusHost(navigatorKey: _navigatorKey, child: FileDropHost(navigatorKey: _navigatorKey, child: child ?? const SizedBox())),
          title: 'Smart Reader',
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.system,
          theme: ThemeData(colorSchemeSeed: Colors.deepOrange, useMaterial3: true),
          darkTheme: ThemeData(colorSchemeSeed: Colors.deepOrange, brightness: Brightness.dark, useMaterial3: true),
          home: const HomePage(),
        ),
      );
}
