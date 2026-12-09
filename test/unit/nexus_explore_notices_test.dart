import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomashi/features/anime/models/anime_models.dart';
import 'package:yomashi/interfaces/interface_preferences.dart';
import 'package:yomashi/interfaces/nexus/explore/nexus_explore.dart';
import 'package:yomashi/interfaces/nexus/explore/nexus_search_history.dart';
import 'package:yomashi/interfaces/nexus/notices/nexus_notices.dart';
import 'package:yomashi/models/chapter.dart';
import 'package:yomashi/models/download_job.dart';
import 'package:yomashi/models/manga_list_filters.dart';
import 'package:yomashi/models/online_manga.dart';
import 'package:yomashi/providers/favorites_provider.dart';

OnlineMangaSummary _manga(
  String title, {
  String? status,
  String? type,
  List<String> genres = const [],
  int? chapters,
}) => OnlineMangaSummary(
  title: title,
  url: 'https://example.com/$title',
  status: status,
  type: type,
  genres: genres,
  chapterCount: chapters,
);

AnimeDownload _episode(String key, String state, {String error = ''}) =>
    AnimeDownload({
      'key': key,
      'slug': 'uno',
      'number': key,
      'title': 'Uno',
      'state': state,
      'error': error,
    });

void main() {
  group('historial de búsqueda', () {
    test('recuerda lo último primero, sin repetir ni consultas cortas', () {
      var history = <String>[];
      history = nexusRememberQuery(history, '  one   piece ');
      history = nexusRememberQuery(history, 'Naruto');
      history = nexusRememberQuery(history, 'ONE PIECE');
      history = nexusRememberQuery(history, 'a');
      expect(history, ['ONE PIECE', 'Naruto']);
      final full = [
        for (var i = 0; i < 15; i++) 'busqueda $i',
      ].fold(<String>[], (h, q) => nexusRememberQuery(h, q));
      expect(full, hasLength(NexusSearchHistory.limit));
      expect(full.first, 'busqueda 14');
    });

    test('las sugerencias ponen primero el historial', () {
      final suggestions = nexusSuggestions(
        query: 'pie',
        history: ['One Piece', 'Bleach'],
        titles: ['Piece of Cake', 'one piece', 'Pie', 'Otro'],
      );
      expect(suggestions, ['One Piece', 'Piece of Cake']);
      expect(nexusSuggestions(query: ' ', history: ['a'], titles: []), isEmpty);
    });
  });

  group('filtros de manga', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    final items = [
      _manga(
        'B',
        status: 'Publicándose',
        type: 'Manga',
        genres: ['Acción'],
        chapters: 10,
      ),
      _manga(
        'A',
        status: 'Finalizado',
        type: 'Manhwa',
        genres: ['Drama', 'acción'],
        chapters: 30,
      ),
      _manga('C', type: 'Manga', genres: ['Comedia'], chapters: 5),
    ];

    test('género, estado y orden se combinan', () {
      final favorites = FavoritesProvider();
      expect(
        nexusFilterManga(
          items,
          const NexusMangaFilters(genre: 'ACCIÓN'),
          favorites,
        ).map((e) => e.title),
        ['B', 'A'],
      );
      expect(
        nexusFilterManga(
          items,
          const NexusMangaFilters(status: 'completed'),
          favorites,
        ).map((e) => e.title),
        ['A'],
      );
      expect(
        nexusFilterManga(
          items,
          const NexusMangaFilters(sort: MangaSortOption.chaptersDesc),
          favorites,
        ).map((e) => e.title),
        ['A', 'B', 'C'],
      );
    });

    test('los valores de los filtros salen de lo cargado', () {
      expect(nexusMangaValues(items, (m) => m.type), ['Manga', 'Manhwa']);
      expect(nexusMangaValues(items, (m) => m.genres), [
        'Acción',
        'Comedia',
        'Drama',
      ]);
    });
  });

  group('avisos', () {
    test('capítulos sin leer de favoritos, sin Hitomi', () {
      final notices = nexusNotices(
        favoriteUpdates: [
          {
            'id': 'a',
            'url': 'https://example.com/a',
            'title': 'Obra A',
            'new': ['/a/1', '/a/2'],
            'checkedAt': 5,
          },
          {
            'id': 'b',
            'url': 'https://example.com/b',
            'title': 'Obra B',
            'new': ['/b/1'],
          },
          {
            'id': 'h',
            'url': 'hitomi:123',
            'title': 'Oculta',
            'new': ['/h/1'],
          },
        ],
        isRead: (path) => path == '/a/1' || path == '/b/1',
      );
      expect(notices, hasLength(1));
      expect(notices.single.kind, NexusNoticeKind.chapters);
      expect(notices.single.universe, NexusUniverse.manga);
      expect(notices.single.body, '1 capítulo nuevo sin leer');
      expect(notices.single.target, 'https://example.com/a');
      expect(notices.single.id, 'chapters:a:2');
    });

    test('episodios nuevos, descargas y sincronización', () {
      final job = DownloadJob(
        id: 'job',
        manga: OnlineMangaDetail(
          title: 'Fallida',
          url: 'https://example.com/f',
          chapters: [Chapter(title: '1', path: '/1', pages: const [])],
        ),
        status: DownloadJobStatus.failed,
      )..error = 'Sin espacio';
      final notices = nexusNotices(
        episodeNews: [
          {
            'slug': 'uno',
            'title': 'Uno',
            'latest': '12',
            'added': 2,
            'foundAt': 9,
          },
        ],
        mangaArchive: const [
          DownloadArchiveEntry(
            id: 'viejo',
            title: 'Antes',
            reason: 'Descargada',
            chapterFrom: '1',
            chapterTo: '1',
            completedChapters: 1,
            completedPages: 10,
            totalPages: 10,
            updatedAt: 50,
          ),
          DownloadArchiveEntry(
            id: 'nuevo',
            title: 'Después',
            reason: 'Descargada',
            chapterFrom: '1',
            chapterTo: '3',
            completedChapters: 3,
            completedPages: 30,
            totalPages: 30,
            updatedAt: 200,
          ),
          DownloadArchiveEntry(
            id: 'parada',
            title: 'Parada',
            reason: 'Detenida manualmente',
            chapterFrom: '1',
            chapterTo: '1',
            completedChapters: 0,
            completedPages: 0,
            totalPages: 10,
            updatedAt: 300,
          ),
        ],
        since: 100,
        mangaJobs: [job],
        animeDownloads: [
          _episode('1', 'done'),
          _episode('2', 'done'),
          _episode('3', 'failed', error: 'Servidor caído'),
        ],
        animeActive: {'2'},
        mangaSyncErrors: 2,
        animeMalError: 'No se pudo enviar.',
      );
      final byId = {for (final n in notices) n.id: n};
      expect(byId['episodes:uno:12']!.body, '2 episodios nuevos · hasta el 12');
      expect(byId.keys.where((k) => k.startsWith('manga-done')), [
        'manga-done:nuevo:200',
      ]);
      expect(
        byId['manga-failed:job:Sin espacio']!.body,
        contains('Sin espacio'),
      );
      // Solo avisa lo que estaba en cola; lo ya descargado no.
      expect(byId.containsKey('anime-done:1'), isFalse);
      expect(byId['anime-done:2']!.body, 'Episodio 2 descargado');
      expect(byId['anime-failed:3:Servidor caído'], isNotNull);
      expect(byId['sync-manga:2']!.universe, isNull);
      expect(byId['sync-anime:No se pudo enviar.']!.body, 'No se pudo enviar.');
    });
  });

  group('registro de avisos', () {
    const a = NexusNotice(
      id: 'a',
      kind: NexusNoticeKind.chapters,
      universe: NexusUniverse.manga,
      title: 'A',
      body: '',
      time: 10,
    );
    const b = NexusNotice(
      id: 'b',
      kind: NexusNoticeKind.sync,
      universe: null,
      title: 'B',
      body: '',
    );
    const day = 24 * 60 * 60 * 1000;

    test('anota la aparición, cuenta lo no leído y oculta lo leído viejo', () {
      var ledger = const NexusNoticeLedger(createdAt: 0);
      ledger = ledger.update([a, b], 1000);
      expect(ledger.seen, {'a': 1000, 'b': 1000});
      expect(ledger.unread([a, b]), 2);
      // Ordena por el momento del dato o, si no lo hay, por su aparición.
      expect(ledger.visible([a, b], 1000).map((n) => n.id), ['b', 'a']);

      ledger = ledger.markRead(['a']);
      expect(ledger.unread([a, b]), 1);
      expect(ledger.visible([a, b], 1000 + 6 * day), hasLength(2));
      expect(ledger.visible([a, b], 1000 + 8 * day).map((n) => n.id), ['b']);
    });

    test('se guarda y se recupera', () {
      final ledger = const NexusNoticeLedger(
        createdAt: 7,
      ).update([a], 9, anime: [_episode('x', 'queued')]).markRead(['a']);
      final copy = NexusNoticeLedger.fromJson(ledger.toJson(), 99);
      expect(copy.createdAt, 7);
      expect(copy.read, {'a'});
      expect(copy.seen, {'a': 9});
      expect(copy.animeActive, {'x'});
      expect(NexusNoticeLedger.fromJson(null, 99).createdAt, 99);
    });

    test('un episodio en cola avisa al terminar y no antes', () {
      var ledger = const NexusNoticeLedger(createdAt: 0);
      // Primera lectura: lo ya descargado no se vuelve aviso.
      var queue = [_episode('1', 'done'), _episode('2', 'queued')];
      ledger = ledger.update(const [], 1, anime: queue);
      expect(ledger.animeActive, {'2'});
      queue = [_episode('1', 'done'), _episode('2', 'done')];
      final notices = nexusNotices(
        animeDownloads: queue,
        animeActive: ledger.animeActive,
      );
      expect(notices.map((n) => n.id), ['anime-done:2']);
      ledger = ledger.update(notices, 2, anime: queue);
      // Sigue avisado mientras la descarga exista.
      expect(ledger.animeActive, {'2'});
      ledger = ledger.update(const [], 3, anime: const []);
      expect(ledger.animeActive, isEmpty);
    });
  });
}
