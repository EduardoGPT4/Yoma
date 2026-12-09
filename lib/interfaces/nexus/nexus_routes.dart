import 'dart:async';

import 'package:flutter/material.dart';

import '../../config/yoma_web.dart';
import '../../features/anime/anime_screen.dart';
import '../../features/anime/data/anime_controller.dart';
import '../../features/anime/data/anime_mal_client.dart';
import '../../features/anime/data/local_anime_downloads.dart';
import '../../features/anime/models/anime_models.dart';
import '../../features/anime/native_anime_screen.dart';
import '../../features/anime/screens/anime_mal_screen.dart';
import '../../features/anime/screens/anime_player_screen.dart';
import '../../features/anime/screens/anime_schedule_screen.dart';
import '../../models/library_entry.dart';
import '../../screens/history_screen.dart';
import '../../screens/manga_open.dart';
import '../../utils/network_errors.dart';
import '../interface_preferences.dart';
import 'anime/nexus_anime_detail.dart';
import 'manga/nexus_manga_detail.dart';
import 'nexus_shell.dart';

/// Navegación de anime dentro de Nexus. Abre las mismas pantallas que
/// YomaTV (ficha, reproductor, web, MyAnimeList, horario), con el mismo
/// controlador, en el Navigator del destino actual.
class NexusAnimeRoutes {
  final AnimeController app;
  final NavigatorState navigator;
  final ScaffoldMessengerState? messenger;
  final NexusShellState shell;

  NexusAnimeRoutes._(this.app, this.navigator, this.messenger, this.shell);

  factory NexusAnimeRoutes.of(BuildContext context) {
    final shell = NexusShellScope.of(context);
    return NexusAnimeRoutes._(
      shell.anime,
      Navigator.of(context),
      ScaffoldMessenger.maybeOf(context),
      shell,
    );
  }

  /// Rutas sobre un Navigator concreto del shell (p. ej. desde un aviso).
  factory NexusAnimeRoutes.on(
    NexusShellState shell,
    NavigatorState navigator,
  ) => NexusAnimeRoutes._(
    shell.anime,
    navigator,
    ScaffoldMessenger.maybeOf(navigator.context),
    shell,
  );

  Future<void> _push(Widget page) => navigator.push(
    MaterialPageRoute<void>(
      builder: (_) =>
          NexusUniverseTheme(universe: NexusUniverse.anime, child: page),
    ),
  );

  /// Con [mal], la ficha viene de MyAnimeList: al empezar a ver ese anime se
  /// vincula para sincronizar los episodios vistos.
  void detail(String slug, {MalAnimeEntry? mal}) => unawaited(
    _push(
      NexusAnimeDetail(
        app: app,
        slug: slug,
        play: mal == null
            ? play
            : (found, episode) {
                if (found.anime.slug == slug) {
                  unawaited(
                    autoLinkAnimeMal(app, slug, mal, messenger: messenger),
                  );
                }
                play(found, episode);
              },
        open: detail,
        web: web,
        myAnimeList: myAnimeList,
      ),
    ),
  );

  void play(AnimeDetail detail, AnimeEpisode episode) => unawaited(
    _push(
      AnimePlayerScreen(
        controller: app,
        detail: detail,
        episode: episode,
        openWeb: (e) => web(episode: e),
      ),
    ),
  );

  /// Continúa el episodio de [row] (una fila de «Continuar viendo»).
  Future<void> resume(Map<String, dynamic> row) async {
    try {
      final found = await app.detail('${row['slug']}');
      play(found, AnimeEpisode.fromJson(animeMap(row['episode'])));
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text('No se pudo continuar. ${animeErrorText(e)}'),
          action: SnackBarAction(
            label: 'Reintentar',
            onPressed: () => unawaited(resume(row)),
          ),
        ),
      );
    }
  }

  void web({AnimeEpisode? episode}) => unawaited(
    _push(
      AnimeScreen(
        active: true,
        syncMal: false,
        initialUrl: episode == null
            ? null
            : YomaWeb.resolve('#watch/${episode.id}'),
        onOpen: (request) => unawaited(
          handleAnimeWebRequest(
            app,
            request,
            messenger: messenger,
            isMounted: () => navigator.mounted,
            detail: detail,
            play: play,
            showDownloads: () => shell.selectTab(NexusTab.downloads),
          ),
        ),
        onDownloads: () => shell.selectTab(NexusTab.downloads),
      ),
    ),
  );

  void myAnimeList() => unawaited(
    _push(
      AnimeMalScreen(
        controller: app,
        home: () => shell.selectTab(NexusTab.home),
      ),
    ),
  );

  void schedule() =>
      unawaited(_push(AnimeScheduleScreen(controller: app, detail: detail)));

  /// Ajustes y accesos de YomaTV (reproducción, historial, caché, web).
  void settings() => unawaited(
    _push(
      Scaffold(
        appBar: AppBar(title: const Text('Anime')),
        body: AnimeMoreView(
          app: app,
          detail: detail,
          play: play,
          web: web,
          home: () => shell.selectTab(NexusTab.home),
          mal: myAnimeList,
        ),
      ),
    ),
  );
}

/// Navegación de manga dentro de Nexus: las mismas pantallas de YomaShi.
abstract final class NexusMangaRoutes {
  /// Lector donde se quedó o ficha. Avisa si no se pudo abrir.
  static Future<void> open(
    BuildContext context,
    LibraryEntry entry, {
    bool resume = false,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await openLibraryEntry(
        context,
        entry,
        resume: resume,
        detailPage: (url) => NexusUniverseTheme(
          universe: NexusUniverse.manga,
          child: NexusMangaDetail(mangaUrl: url),
        ),
      );
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text(NetworkErrors.friendly(error))),
      );
    }
  }

  static void detail(BuildContext context, String url) =>
      detailOn(Navigator.of(context), url);

  static void detailOn(NavigatorState navigator, String url) => unawaited(
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => NexusUniverseTheme(
          universe: NexusUniverse.manga,
          child: NexusMangaDetail(mangaUrl: url),
        ),
      ),
    ),
  );

  static void history(BuildContext context) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const NexusUniverseTheme(
          universe: NexusUniverse.manga,
          child: HistoryScreen(),
        ),
      ),
    ),
  );
}
