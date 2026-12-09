import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomashi/data/app_database.dart';
import 'package:yomashi/data/library_store.dart';
import 'package:yomashi/features/anime/data/anime_controller.dart';
import 'package:yomashi/features/anime/models/anime_models.dart';
import 'package:yomashi/design/yoma_theme.dart';
import 'package:yomashi/home/yoma_shell.dart';
import 'package:yomashi/interfaces/interface_host.dart';
import 'package:yomashi/interfaces/interface_preferences.dart';
import 'package:yomashi/interfaces/interface_style_picker.dart';
import 'package:yomashi/interfaces/nexus/design/nexus_components.dart';
import 'package:yomashi/interfaces/nexus/design/nexus_theme.dart';
import 'package:yomashi/interfaces/nexus/design/nexus_tokens.dart';
import 'package:yomashi/interfaces/nexus/nexus_shell.dart';
import 'package:yomashi/interfaces/nexus/anime/nexus_anime_detail.dart';
import 'package:yomashi/interfaces/nexus/explore/nexus_explore.dart';
import 'package:yomashi/interfaces/nexus/notices/nexus_notices_screen.dart';
import 'package:yomashi/interfaces/nexus/profile/nexus_profile.dart';
import 'package:yomashi/interfaces/nexus/settings/nexus_settings.dart';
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

  static Future<_Harness> create(
    WidgetTester tester, {
    TestAnimeSource? source,
  }) async {
    final interface = await tester.runAsync(InterfacePreferences.restore);
    final mal = FakeMal(MemoryCredential());
    return _Harness._(
      interface!,
      AnimeController(source: source ?? TestAnimeSource()),
      mal,
      ProfileProvider(malClient: mal),
    );
  }

  Widget app({double textScale = 1, bool reduceMotion = false}) =>
      MultiProvider(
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
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: reduceMotion,
              ),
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
Future<_Harness> _start(
  WidgetTester tester, {
  double textScale = 1,
  bool reduceMotion = false,
  TestAnimeSource? source,
}) async {
  final harness = await _Harness.create(tester, source: source);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    harness.dispose();
  });
  await tester.pumpWidget(
    harness.app(textScale: textScale, reduceMotion: reduceMotion),
  );
  await _settle(tester);
  return harness;
}

/// Catálogo y ficha de anime de prueba, sin red.
class _CatalogSource extends TestAnimeSource {
  static Map<String, dynamic> title(String slug, String name) => {
    'slug': slug,
    'title': name,
    'category': 'TV',
    'year': 2024,
    'genres': ['Acción'],
  };

  @override
  Future<Map<String, dynamic>> catalog({
    int page = 1,
    String search = '',
    String category = '',
    String season = '',
    String year = '',
    String genre = '',
    String order = 'recent',
    bool seasonal = false,
  }) async => {
    'items': [
      for (final (slug, name) in [
        ('cielo', 'Cielo de prueba'),
        ('mar', 'Mar de prueba'),
      ])
        if (search.isEmpty || name.toLowerCase().contains(search.toLowerCase()))
          title(slug, name),
    ],
    'page': 1,
    'pages': 1,
    'total': 2,
  };

  @override
  Future<Map<String, dynamic>> detail(String slug) async => {
    'anime': title(slug, slug == 'cielo' ? 'Cielo de prueba' : 'Mar de prueba'),
    'episodes': [
      for (var i = 1; i <= 3; i++) {'id': i, 'slug': slug, 'number': '$i'},
    ],
  };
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

    // Manga va a la izquierda y Anime a la derecha.
    Finder inSwitch(String text) => find.descendant(
      of: find.byType(NexusUniverseSwitch),
      matching: find.text(text),
    );
    expect(
      tester.getCenter(inSwitch('Manga')).dx,
      lessThan(tester.getCenter(inSwitch('Anime')).dx),
    );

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
        for (final label in ['Explorar', 'Biblioteca', 'Descargas', 'Perfil']) {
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

  testWidgets('Explorar anime busca, filtra y abre la ficha de Nexus', (
    tester,
  ) async {
    _phone(tester, const Size(390, 844));
    await _start(tester, source: _CatalogSource());
    await tester.tap(_nav('Explorar'));
    await _settle(tester);
    expect(find.byType(NexusAnimeExplore), findsOneWidget);
    expect(find.text('Cielo de prueba'), findsOneWidget);
    expect(find.text('Mar de prueba'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'cielo');
    await tester.pump(const Duration(milliseconds: 500));
    await _settle(tester);
    expect(find.text('Mar de prueba'), findsNothing);

    // Filtros: la hoja se abre y se aplica sin errores.
    await tester.tap(find.byTooltip('Filtros'));
    await _settle(tester);
    await tester.tap(find.text('Aplicar'));
    await _settle(tester);

    FocusManager.instance.primaryFocus?.unfocus();
    await _settle(tester);
    await tester.tap(find.text('Cielo de prueba'));
    await _settle(tester);
    expect(find.byType(NexusAnimeDetail), findsOneWidget);
    expect(find.textContaining('Reproducir'), findsWidgets);

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Biblioteca refleja la ficha guardada aunque solo cambien sus datos',
    (tester) async {
      _phone(tester, const Size(390, 844));
      final harness = await _start(tester, source: _CatalogSource());
      await tester.tap(_nav('Biblioteca'));
      await _settle(tester);
      expect(find.text('Mi anime'), findsOneWidget);

      final anime = harness.anime;
      final library = anime.libraryVersion;
      await tester.runAsync(
        () => anime.updateLibrary(
          AnimeTitle.fromJson(_CatalogSource.title('cielo', 'Cielo de prueba')),
          savedValue: true,
        ),
      );
      await _settle(tester);
      expect(anime.libraryVersion, greaterThan(library));
      expect(find.text('Cielo de prueba'), findsOneWidget);

      // Como al descargar un episodio: solo cambian los datos de la ficha.
      await tester.runAsync(
        () => anime.updateLibrary(
          AnimeTitle.fromJson(_CatalogSource.title('cielo', 'Cielo renovado')),
          savedValue: true,
        ),
      );
      await _settle(tester);
      expect(find.text('Cielo renovado'), findsOneWidget);
      expect(find.text('Cielo de prueba'), findsNothing);

      // El progreso guardado también sube su contador.
      final progress = anime.progressVersion;
      await tester.runAsync(
        () => anime.progress(
          AnimeTitle.fromJson(_CatalogSource.title('cielo', 'Cielo renovado')),
          AnimeEpisode.fromJson({'id': 1, 'slug': 'cielo', 'number': '1'}),
          30000,
          1440000,
        ),
      );
      expect(anime.progressVersion, greaterThan(progress));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Configuración de Nexus guarda los ajustes compartidos', (
    tester,
  ) async {
    _phone(tester, const Size(390, 844));
    final harness = await _start(tester);
    await tester.tap(_nav('Perfil'));
    await _settle(tester);
    final link = find.widgetWithText(NexusSettingsLink, 'Anime');
    await _scrollProfileTo(tester, link);
    await tester.tap(link);
    await _settle(tester);
    expect(find.byType(NexusSettingsScreen), findsOneWidget);

    expect(harness.anime.settings['autoplay'], isNot(false));
    await tester.tap(find.text('Reproducir al abrir un episodio'));
    await _settle(tester);
    expect(harness.anime.settings['autoplay'], isFalse);

    await tester.tap(find.text('Doblado'));
    await _settle(tester);
    expect(harness.anime.settings['language'], 'DUB');

    // Cada categoría se abre sin errores.
    for (final section in NexusSettingsSection.values) {
      await tester.binding.handlePopRoute();
      await _settle(tester);
      final shell = tester.state<NexusShellState>(find.byType(NexusShell));
      // push termina al cerrar la página: no se espera.
      unawaited(
        Navigator.of(tester.element(find.byType(NexusProfile))).push(
          MaterialPageRoute<void>(
            builder: (_) => NexusSettingsScreen(section: section),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text(section.title), findsWidgets, reason: section.name);
      expect(tester.takeException(), isNull, reason: section.name);
      expect(shell.tab, NexusTab.profile);
    }
  });

  testWidgets('la campana abre el centro de avisos', (tester) async {
    _phone(tester, const Size(390, 844));
    await _start(tester);
    final shell = tester.state<NexusShellState>(find.byType(NexusShell));
    expect(find.byType(NexusNoticeBell), findsOneWidget);
    await tester.runAsync(shell.notices.refresh);
    await tester.tap(find.byType(NexusNoticeBell));
    await _settle(tester);
    expect(find.byType(NexusNoticesScreen), findsOneWidget);
    expect(find.text('Sin avisos'), findsOneWidget);
    expect(shell.notices.unread, 0);
    expect(tester.takeException(), isNull);
  });

  // Fase 14: tamaños, accesibilidad y movimiento reducido.
  for (final size in const [Size(1280, 800), Size(320, 640)]) {
    testWidgets(
      'sin desbordes en ${size.width.toInt()}×${size.height.toInt()}',
      (tester) async {
        _phone(tester, size);
        await _start(tester, source: _CatalogSource());
        final shell = tester.state<NexusShellState>(find.byType(NexusShell));
        for (final universe in NexusUniverse.values) {
          shell.switchUniverse(universe);
          await _settle(tester);
          for (final label in [
            'Inicio',
            'Explorar',
            'Biblioteca',
            'Descargas',
            'Perfil',
          ]) {
            await tester.tap(_nav(label));
            await _settle(tester);
            expect(
              tester.takeException(),
              isNull,
              reason: '${universe.name} · $label',
            );
          }
        }
      },
    );
  }

  testWidgets('objetivos táctiles y etiquetas en los destinos', (tester) async {
    _phone(tester, const Size(390, 844));
    final handle = tester.ensureSemantics();
    await _start(tester, source: _CatalogSource());
    for (final label in ['Inicio', 'Explorar', 'Descargas', 'Perfil']) {
      await tester.tap(_nav(label));
      await _settle(tester);
      await expectLater(
        tester,
        meetsGuideline(androidTapTargetGuideline),
        reason: label,
      );
      await expectLater(
        tester,
        meetsGuideline(labeledTapTargetGuideline),
        reason: label,
      );
    }
    handle.dispose();
  });

  testWidgets('con movimiento reducido no hay animaciones sin fin', (
    tester,
  ) async {
    _phone(tester, const Size(390, 844));
    await _start(tester, reduceMotion: true);
    // Los esqueletos dejan de latir: la escena llega a quedarse quieta.
    await tester.pumpAndSettle();
    await tester.tap(_nav('Biblioteca'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NexusUniverseSwitch),
        matching: find.text('Manga'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mi manga'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Fase 10: lo que se abre desde un destino neutro conserva su universo.
  testWidgets('NexusUniverseTheme da el acento del universo', (tester) async {
    _phone(tester, const Size(390, 844));
    await _start(tester);
    await tester.tap(_nav('Descargas'));
    await _settle(tester);
    final neutral = tester.element(find.text('Todo'));
    expect(Theme.of(neutral).colorScheme.primary, isNot(NexusColors.anime));
    late Color anime, manga;
    unawaited(
      Navigator.of(neutral).push(
        MaterialPageRoute<void>(
          builder: (_) => NexusUniverseTheme(
            universe: NexusUniverse.anime,
            child: Builder(
              builder: (context) {
                anime = Theme.of(context).colorScheme.primary;
                return NexusUniverseTheme(
                  universe: NexusUniverse.manga,
                  child: Builder(
                    builder: (context) {
                      manga = Theme.of(context).colorScheme.primary;
                      return const SizedBox.expand();
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await _settle(tester);
    // primary es el acento con el contraste justo sobre las superficies.
    final elevated = NexusPalette.of(NexusThemeMode.dark).elevated;
    expect(anime, accessibleAccent(NexusColors.anime, elevated));
    expect(manga, accessibleAccent(NexusColors.manga, elevated));
  });

  // Fase 15: regresión de Original.
  testWidgets('Original sigue siendo la predeterminada y no carga Nexus', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({MalLoginPrompt.askedKey: true});
    _phone(tester, const Size(390, 844));
    final harness = await _start(tester);
    expect(harness.interface.style, InterfaceStyle.original);
    expect(find.byType(YomaShell), findsOneWidget);
    expect(find.byType(NexusShell), findsNothing);
    expect(find.byType(NexusNoticeBell), findsNothing);
    expect(find.byType(NexusScope), findsNothing);

    // Ida y vuelta: Original vuelve igual y la sesión sigue siendo la misma.
    final profile = harness.profile;
    await tester.runAsync(
      () => harness.interface.setStyle(InterfaceStyle.nexus),
    );
    await _settle(tester);
    await tester.runAsync(
      () => harness.interface.setStyle(InterfaceStyle.original),
    );
    await _settle(tester);
    expect(find.byType(YomaShell), findsOneWidget);
    expect(find.byType(NexusShell), findsNothing);
    expect(identical(profile, harness.profile), isTrue);
    expect(tester.takeException(), isNull);
  });
}
