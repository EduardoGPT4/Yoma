import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomashi/data/app_database.dart';
import 'package:yomashi/data/library_store.dart';
import 'package:yomashi/features/anime/data/anime_controller.dart';
import 'package:yomashi/home/yoma_shell.dart';
import 'package:yomashi/interfaces/interface_host.dart';
import 'package:yomashi/interfaces/interface_preferences.dart';
import 'package:yomashi/interfaces/interface_style_picker.dart';
import 'package:yomashi/interfaces/nexus/design/nexus_components.dart';
import 'package:yomashi/interfaces/nexus/design/nexus_theme.dart';
import 'package:yomashi/interfaces/nexus/design/nexus_tokens.dart';
import 'package:yomashi/interfaces/nexus/nexus_shell.dart';
import 'package:yomashi/interfaces/nexus/profile/nexus_profile.dart';
import 'package:yomashi/models/ui_density.dart';
import 'package:yomashi/providers/chapter_read_provider.dart';
import 'package:yomashi/providers/density_provider.dart';
import 'package:yomashi/providers/download_queue_provider.dart';
import 'package:yomashi/providers/favorites_provider.dart';
import 'package:yomashi/providers/library_provider.dart';
import 'package:yomashi/providers/profile_provider.dart';
import 'package:yomashi/providers/reader_settings_provider.dart';
import 'package:yomashi/providers/source_provider.dart';
import 'package:yomashi/providers/theme_accent_provider.dart';
import 'package:yomashi/widgets/mal_login_prompt.dart';
import 'package:yomashi/widgets/app_metrics.dart';
import '../unit/native_anime_test.dart' show TestAnimeSource;
import 'myanimelist_test.dart' show FakeMal, MemoryCredential;

/// La app como en `main.dart`, con un controlador de YomaTV sin red y una
/// cuenta de MAL simulada.
class _Harness {
  final InterfacePreferences interface;
  final AnimeController anime;
  final FakeMal mal;
  final ProfileProvider profile;
  final DensityProvider density = DensityProvider();
  final LibraryProvider library = LibraryProvider();
  final DownloadQueueProvider downloads = DownloadQueueProvider(
    useNative: true,
  );

  _Harness._(this.interface, this.anime, this.mal, this.profile);

  static Future<_Harness> create(WidgetTester tester) async {
    final interface = await tester.runAsync(InterfacePreferences.restore);
    final mal = FakeMal(MemoryCredential());
    return _Harness._(
      interface!,
      AnimeController(source: TestAnimeSource()),
      mal,
      ProfileProvider(malClient: mal),
    );
  }

  Widget app({double textScale = 1}) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: interface),
      ChangeNotifierProvider(create: (_) => ThemeAccentProvider()),
      ChangeNotifierProvider.value(value: density),
      ChangeNotifierProvider(create: (_) => SourceProvider()),
      ChangeNotifierProvider.value(value: profile),
      ChangeNotifierProvider.value(value: library),
      ChangeNotifierProvider.value(value: downloads),
      ChangeNotifierProvider(create: (_) => ReaderSettingsProvider()),
      ChangeNotifierProvider(create: (_) => FavoritesProvider()),
      ChangeNotifierProvider(create: (_) => ChapterReadProvider()),
    ],
    child: Consumer<InterfacePreferences>(
      builder: (context, prefs, _) => MaterialApp(
        theme: prefs.style == InterfaceStyle.nexus
            ? buildNexusTheme(
                NexusColors.neutral,
                NexusPalette.of(prefs.nexusTheme),
                density.density == UiDensity.comfortable
                    ? AppMetrics.comfortable
                    : AppMetrics.compact,
              )
            : ThemeData.dark(useMaterial3: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: InterfaceHost(animeController: anime),
      ),
    ),
  );

  void dispose() {
    anime.dispose();
    profile.dispose();
    library.dispose();
    downloads.dispose();
    density.dispose();
    mal.http.close(force: true);
  }
}

/// Los esqueletos laten sin parar: no se puede esperar a `pumpAndSettle`.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// El perfil es una lista perezosa: se baja hasta que [finder] existe.
Future<void> _scrollProfileTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find
        .descendant(
          of: find.byType(NexusProfile),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await _settle(tester);
}

/// Desmonta la app antes de liberar lo compartido, como hace la app real.
Future<_Harness> _start(WidgetTester tester, {double textScale = 1}) async {
  final harness = await _Harness.create(tester);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    harness.dispose();
  });
  await tester.pumpWidget(harness.app(textScale: textScale));
  await _settle(tester);
  return harness;
}

Finder _nav(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void _phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LibraryStore.initialize(
      database: AppDatabase.forTesting(NativeDatabase.memory()),
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      MalLoginPrompt.askedKey: true,
      InterfacePreferences.styleKey: InterfaceStyle.nexus.name,
    });
  });

  testWidgets('Nexus: cinco destinos, dos universos y la atrás del sistema', (
    tester,
  ) async {
    _phone(tester, const Size(390, 844));
    final harness = await _start(tester);

    expect(find.byType(NexusShell), findsOneWidget);
    expect(find.byType(YomaShell), findsNothing);
    for (final label in [
      'Inicio',
      'Explorar',
      'Biblioteca',
      'Descargas',
      'Perfil',
    ]) {
      expect(_nav(label), findsOneWidget, reason: label);
    }
    final shell = tester.state<NexusShellState>(find.byType(NexusShell));
    expect(shell.universe, NexusUniverse.anime);

    await tester.tap(_nav('Biblioteca'));
    await _settle(tester);
    expect(find.text('Mi anime'), findsOneWidget);

    // El conmutador cambia de universo y conserva la sección.
    await tester.tap(
      find.descendant(
        of: find.byType(NexusUniverseSwitch),
        matching: find.text('Manga'),
      ),
    );
    await _settle(tester);
    expect(shell.universe, NexusUniverse.manga);
    expect(shell.tab, NexusTab.library);
    expect(find.text('Mi manga'), findsOneWidget);
    expect(harness.interface.universe, NexusUniverse.manga);

    await tester.tap(_nav('Descargas'));
    await _settle(tester);
    expect(find.text('Todo'), findsOneWidget);

    await tester.tap(_nav('Perfil'));
    await _settle(tester);
    await _scrollProfileTo(tester, find.byType(InterfaceStylePicker));
    expect(find.byType(InterfaceStylePicker), findsOneWidget);

    // Atrás desde una sección vuelve a Inicio antes de salir.
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(shell.tab, NexusTab.home);
    expect(find.byType(NexusShell), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cambiar de interfaz conserva el controlador de YomaTV y persiste',
    (tester) async {
      _phone(tester, const Size(390, 844));
      final harness = await _start(tester);
      expect(find.byType(NexusShell), findsOneWidget);

      await tester.runAsync(
        () => harness.interface.setStyle(InterfaceStyle.original),
      );
      await _settle(tester);
      expect(find.byType(NexusShell), findsNothing);
      expect(find.byType(YomaShell), findsOneWidget);
      // El controlador compartido sigue vivo: un ChangeNotifier liberado
      // falla al recibir oyentes.
      void listener() {}
      expect(() => harness.anime.addListener(listener), returnsNormally);
      harness.anime.removeListener(listener);

      await tester.runAsync(
        () => harness.interface.setStyle(InterfaceStyle.nexus),
      );
      await _settle(tester);
      expect(find.byType(NexusShell), findsOneWidget);
      final saved = await tester.runAsync(SharedPreferences.getInstance);
      expect(saved!.getString(InterfacePreferences.styleKey), 'nexus');

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('el selector de Configuración cambia a Original al momento', (
    tester,
  ) async {
    _phone(tester, const Size(390, 844));
    final harness = await _start(tester);
    await tester.tap(_nav('Perfil'));
    await _settle(tester);

    final original = find.descendant(
      of: find.byType(InterfaceStylePicker),
      matching: find.text('Original'),
    );
    await _scrollProfileTo(tester, original);
    await tester.tap(original);
    await _settle(tester);
    expect(harness.interface.style, InterfaceStyle.original);
    expect(find.byType(YomaShell), findsOneWidget);
    expect(find.text('Interfaz Original activada.'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  for (final universe in NexusUniverse.values) {
    testWidgets(
      'sin desbordes a 360 px con texto al 200 % (${universe.name})',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          MalLoginPrompt.askedKey: true,
          InterfacePreferences.styleKey: InterfaceStyle.nexus.name,
          InterfacePreferences.nexusUniverseKey: universe.name,
          InterfacePreferences.nexusThemeKey: NexusThemeMode.amoled.name,
        });
        _phone(tester, const Size(360, 760));
        await _start(tester, textScale: 2);
        expect(tester.takeException(), isNull, reason: 'Inicio');
        for (final label in ['Biblioteca', 'Descargas', 'Perfil']) {
          await tester.tap(_nav(label));
          await _settle(tester);
          expect(tester.takeException(), isNull, reason: label);
        }
        expect(
          Theme.of(
            tester.element(find.byType(NavigationBar)),
          ).scaffoldBackgroundColor,
          NexusPalette.of(NexusThemeMode.amoled).background,
        );
      },
    );
  }
}
