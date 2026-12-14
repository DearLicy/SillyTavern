import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:forui/forui.dart';

import 'platform/mobile_vault.dart';
import 'core/tavern.dart';
import 'mobile/shelf.dart';
import 'mobile/kit.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(TavernApp(Tavern(LocalVault())));
}

class TavernApp extends StatefulWidget {
  const TavernApp(this.app, {super.key});
  final Tavern app;
  @override
  State<TavernApp> createState() => _TavernAppState();
}

class _TavernAppState extends State<TavernApp> {
  late Future<void> boot = widget.app.load();
  SystemUiOverlayStyle overlay(bool dark) =>
      (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      );

  ThemeData theme(bool dark) {
    final paper = Color(dark ? 0xff151517 : 0xfff7f6f2);
    final ink = Color(dark ? 0xfff1efeb : 0xff222220);
    final colors =
        ColorScheme.fromSeed(
          seedColor: ink,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: ink,
          onPrimary: paper,
          surface: paper,
          onSurface: ink,
          surfaceContainer: Color(dark ? 0xff2c2c2f : 0xffeeede8),
          onSurfaceVariant: Color(dark ? 0xffb5b4b0 : 0xff686964),
          outlineVariant: Color(dark ? 0xff3a3a3d : 0xffe3e1da),
        );
    return ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: paper,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        systemOverlayStyle: overlay(dark),
        backgroundColor: paper,
        foregroundColor: ink,
        centerTitle: true,
        scrolledUnderElevation: 0,
      ),
      dividerTheme: DividerThemeData(
        space: 1,
        color: colors.outlineVariant,
        thickness: .6,
      ),
    );
  }

  late final light = theme(false);
  late final dark = theme(true);
  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return ListenableBuilder(
      listenable: app,
      builder: (_, __) => MaterialApp(
        title: 'SillyTavern APP',
        debugShowCheckedModeBanner: false,
        theme: light,
        darkTheme: dark,
        themeMode: ThemeMode.values.byName(app.prefs.theme),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: const [
          FLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) {
          final night = Theme.of(context).brightness == Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlay(night),
            child: FTheme(
              data: night ? FThemes.zinc.dark : FThemes.zinc.light,
              child: FToaster(
                child: ColoredBox(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 730),
                      child: child!,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        home: FutureBuilder<void>(
          future: boot,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('暂时无法读取本地资料，原数据已保留。'),
                        const SizedBox(height: 16),
                        Primary('重新加载', () {
                          setState(() => boot = app.load());
                        }),
                      ],
                    ),
                  ),
                ),
              );
            }
            if (snapshot.connectionState != ConnectionState.done) {
              return const LibraryLoading();
            }
            return app.prefs.adult ? Shelf(app) : Welcome(app);
          },
        ),
      ),
    );
  }
}
