import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/library_store.dart';
import '../../../features/anime/data/anime_controller.dart';
import '../../../features/anime/data/anime_episode_watch.dart';
import '../../../features/anime/models/anime_models.dart';
import '../../../providers/chapter_read_provider.dart';
import '../../../providers/download_queue_provider.dart';
import '../../../services/hitomi_service.dart';
import '../../../services/manga_library_metadata.dart';
import '../../interface_preferences.dart';

/// Qué cuenta un aviso.
enum NexusNoticeKind { chapters, episodes, downloaded, downloadFailed, sync }

/// Aviso local de Nexus. Sale de datos que Yoma ya guarda; no hay avisos
/// enviados por un servidor.
@immutable
class NexusNotice {
  /// Cambia cuando cambia lo que cuenta: un capítulo más es un aviso nuevo.
  final String id;
  final NexusNoticeKind kind;

  /// Universo al que lleva; null en los de sincronización.
  final NexusUniverse? universe;
  final String title, body;

  /// Momento del dato, si el dato lo trae (milisegundos).
  final int? time;

  /// URL de manga o slug de anime que abre el aviso.
  final String? target;

  const NexusNotice({
    required this.id,
    required this.kind,
    required this.universe,
    required this.title,
    required this.body,
    this.time,
    this.target,
  });
}

/// Reúne los avisos actuales.
///
/// - [favoriteUpdates]: filas de `favorite_updates`; cuenta lo nuevo que aún
///   no se leyó ([isRead]). Hitomi no aparece en Nexus.
/// - [episodeNews]: últimos episodios nuevos de [AnimeEpisodeWatch.pending].
/// - [mangaArchive]: solo lo descargado desde [since].
/// - [animeDownloads]: un episodio descargado solo avisa si antes estaba en
///   la cola ([animeActive]); así no aparece de golpe todo lo ya bajado.
List<NexusNotice> nexusNotices({
  Iterable<Map<String, dynamic>> favoriteUpdates = const [],
  bool Function(String path)? isRead,
  Iterable<Map<String, dynamic>> episodeNews = const [],
  Iterable<DownloadArchiveEntry> mangaArchive = const [],
  Iterable<DownloadJob> mangaJobs = const [],
  int since = 0,
  Iterable<AnimeDownload> animeDownloads = const [],
  Set<String> animeActive = const {},
  int mangaSyncErrors = 0,
  String? animeMalError,
}) {
  final notices = <NexusNotice>[];
  for (final row in favoriteUpdates) {
    final url = row['url'];
    if (url is! String || HitomiService.isReference(url)) continue;
    final fresh = (row['new'] as List? ?? const []).whereType<String>();
    final unread = fresh.where((c) => !(isRead?.call(c) ?? false)).length;
    if (unread == 0) continue;
    notices.add(
      NexusNotice(
        id: 'chapters:${row['id']}:${fresh.length}',
        kind: NexusNoticeKind.chapters,
        universe: NexusUniverse.manga,
        title: '${row['title'] ?? 'Manga'}',
        body: unread == 1
            ? '1 capítulo nuevo sin leer'
            : '$unread capítulos nuevos sin leer',
        time: animeInt(row['checkedAt']),
        target: url,
      ),
    );
  }
  for (final news in episodeNews) {
    final slug = '${news['slug'] ?? ''}';
    if (slug.isEmpty) continue;
    final added = animeInt(news['added'], 1);
    final latest = '${news['latest'] ?? ''}';
    notices.add(
      NexusNotice(
        id: 'episodes:$slug:$latest',
        kind: NexusNoticeKind.episodes,
        universe: NexusUniverse.anime,
        title: '${news['title'] ?? slug}',
        body: added == 1
            ? 'Episodio nuevo · $latest'
            : '$added episodios nuevos · hasta el $latest',
        time: animeInt(news['foundAt']),
        target: slug,
      ),
    );
  }
  for (final entry in mangaArchive) {
    if (entry.reason != 'Descargada' ||
        entry.updatedAt < since ||
        HitomiService.isReference(entry.id)) {
      continue;
    }
    notices.add(
      NexusNotice(
        id: 'manga-done:${entry.id}:${entry.updatedAt}',
        kind: NexusNoticeKind.downloaded,
        universe: NexusUniverse.manga,
        title: entry.title,
        body: entry.completedChapters == 1
            ? 'Descargado · ${entry.rangeLabel}'
            : '${entry.completedChapters} capítulos descargados',
        time: entry.updatedAt,
      ),
    );
  }
  for (final job in mangaJobs) {
    if (job.status != DownloadJobStatus.failed ||
        HitomiService.isReference(job.manga.url)) {
      continue;
    }
    notices.add(
      NexusNotice(
        id: 'manga-failed:${job.id}:${job.error ?? ''}',
        kind: NexusNoticeKind.downloadFailed,
        universe: NexusUniverse.manga,
        title: job.manga.title,
        body: job.error?.isNotEmpty == true
            ? 'La descarga falló: ${job.error}'
            : 'La descarga falló',
        time: job.lastProgressAt?.millisecondsSinceEpoch,
      ),
    );
  }
  for (final d in animeDownloads) {
    if (d.state == 'done' && animeActive.contains(d.key)) {
      notices.add(
        NexusNotice(
          id: 'anime-done:${d.key}',
          kind: NexusNoticeKind.downloaded,
          universe: NexusUniverse.anime,
          title: d.title,
          body: 'Episodio ${d.number} descargado',
        ),
      );
    } else if (d.state == 'failed') {
      notices.add(
        NexusNotice(
          id: 'anime-failed:${d.key}:${d.error}',
          kind: NexusNoticeKind.downloadFailed,
          universe: NexusUniverse.anime,
          title: d.title,
          body: d.error.isEmpty
              ? 'Episodio ${d.number}: la descarga falló'
              : 'Episodio ${d.number}: ${d.error}',
        ),
      );
    }
  }
  if (mangaSyncErrors > 0) {
    notices.add(
      NexusNotice(
        id: 'sync-manga:$mangaSyncErrors',
        kind: NexusNoticeKind.sync,
        universe: null,
        title: 'MyAnimeList · manga',
        body: mangaSyncErrors == 1
            ? '1 obra no se pudo enviar. Revísala en Sincronización.'
            : '$mangaSyncErrors obras no se pudieron enviar. Revísalas en '
                  'Sincronización.',
      ),
    );
  }
  if (animeMalError != null && animeMalError.isNotEmpty) {
    notices.add(
      NexusNotice(
        id: 'sync-anime:$animeMalError',
        kind: NexusNoticeKind.sync,
        universe: null,
        title: 'MyAnimeList · anime',
        body: animeMalError,
      ),
    );
  }
  return notices;
}

/// Lo que el centro recuerda entre sesiones: qué se leyó, cuándo apareció
/// cada aviso y qué episodios estaban en la cola.
@immutable
class NexusNoticeLedger {
  /// Avisos de descarga anteriores a esto no se muestran.
  final int createdAt;
  final Set<String> read;
  final Map<String, int> seen;
  final Set<String> animeActive;

  /// Avisos leídos que siguen a la vista.
  static const keepRead = Duration(days: 7);
  static const maxSeen = 300;

  const NexusNoticeLedger({
    required this.createdAt,
    this.read = const {},
    this.seen = const {},
    this.animeActive = const {},
  });

  factory NexusNoticeLedger.fromJson(Object? json, int now) {
    if (json is! Map) return NexusNoticeLedger(createdAt: now);
    return NexusNoticeLedger(
      createdAt: animeInt(json['createdAt'], now),
      read: {...(json['read'] as List? ?? const []).whereType<String>()},
      seen: {
        for (final e in (json['seen'] as Map? ?? const {}).entries)
          '${e.key}': animeInt(e.value),
      },
      animeActive: {
        ...(json['animeActive'] as List? ?? const []).whereType<String>(),
      },
    );
  }

  Map<String, dynamic> toJson() => {
    'createdAt': createdAt,
    'read': read.toList(),
    'seen': seen,
    'animeActive': animeActive.toList(),
  };

  /// Anota cuándo apareció cada aviso nuevo. Con [anime] (la cola de anime
  /// ya leída) se renuevan los episodios en cola.
  NexusNoticeLedger update(
    Iterable<NexusNotice> notices,
    int now, {
    Iterable<AnimeDownload>? anime,
  }) {
    final seen = {...this.seen};
    for (final n in notices) {
      seen.putIfAbsent(n.id, () => now);
    }
    if (seen.length > maxSeen) {
      final current = {for (final n in notices) n.id};
      final order = seen.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      seen
        ..clear()
        ..addEntries(
          order
              .where((e) => current.contains(e.key))
              .followedBy(order.where((e) => !current.contains(e.key)))
              .take(maxSeen),
        );
    }
    return NexusNoticeLedger(
      createdAt: createdAt,
      read: read.where(seen.containsKey).toSet(),
      seen: seen,
      animeActive: anime == null
          ? animeActive
          : {
              // Un episodio ya avisado sigue contando como «estuvo en cola».
              ...animeActive.where(
                (key) => anime.any((d) => d.key == key && d.state == 'done'),
              ),
              for (final d in anime)
                if (!{'done', 'removed', 'failed', 'online'}.contains(d.state))
                  d.key,
            },
    );
  }

  NexusNoticeLedger markRead(Iterable<String> ids) => NexusNoticeLedger(
    createdAt: createdAt,
    read: {...read, ...ids},
    seen: seen,
    animeActive: animeActive,
  );

  bool isRead(NexusNotice n) => read.contains(n.id);

  /// Momento para ordenar y mostrar: el del dato o el de su aparición.
  int timeOf(NexusNotice n) => n.time ?? seen[n.id] ?? 0;

  /// Lo no leído y lo leído reciente, del más nuevo al más antiguo.
  List<NexusNotice> visible(Iterable<NexusNotice> notices, int now) {
    final limit = now - keepRead.inMilliseconds;
    return notices
        .where((n) => !isRead(n) || (seen[n.id] ?? 0) >= limit)
        .toList()
      ..sort((a, b) => timeOf(b).compareTo(timeOf(a)));
  }

  int unread(Iterable<NexusNotice> notices) =>
      notices.where((n) => !isRead(n)).length;
}

/// Centro de avisos de Nexus: escucha las descargas, el controlador de
/// YomaTV (si ya existe) y los registros de novedades.
class NexusNoticeCenter extends ChangeNotifier {
  static const namespace = 'nexus_notices';

  final DownloadQueueProvider downloads;
  final ChapterReadProvider reads;
  final Future<LibraryStore> Function() database;
  final Future<MangaLibraryMetadata> Function() metadata;
  final int Function() clock;

  NexusNoticeCenter({
    required this.downloads,
    required this.reads,
    Future<LibraryStore> Function()? database,
    Future<MangaLibraryMetadata> Function()? metadata,
    int Function()? clock,
  }) : database = database ?? LibraryStore.ensureInitialized,
       metadata = metadata ?? MangaLibraryMetadata.load,
       clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch) {
    downloads.addListener(_recompute);
    reads.addListener(_recompute);
  }

  AnimeController? _anime;
  NexusNoticeLedger? _ledger;
  List<Map<String, dynamic>> _updates = const [], _episodes = const [];
  int _syncErrors = 0;
  List<NexusNotice> _current = const [];
  List<NexusNotice> _visible = const [];
  int _unread = 0;
  String _signature = '';
  bool _disposed = false, _refreshing = false;

  List<NexusNotice> get notices => _visible;
  int get unread => _unread;
  bool get loaded => _ledger != null;
  bool isRead(NexusNotice n) => _ledger?.isRead(n) ?? false;
  int timeOf(NexusNotice n) => _ledger?.timeOf(n) ?? n.time ?? 0;

  /// El controlador de YomaTV se crea al necesitarlo: se conecta entonces.
  void attachAnime(AnimeController anime) {
    if (identical(_anime, anime)) return;
    _anime?.removeListener(_recompute);
    _anime = anime..addListener(_recompute);
    _recompute();
  }

  /// Vuelve a leer las novedades guardadas (favoritos, episodios, MAL).
  Future<void> refresh() async {
    if (_refreshing || _disposed) return;
    _refreshing = true;
    try {
      final store = await database();
      _ledger ??= NexusNoticeLedger.fromJson(
        await store.getRecord(namespace, 'ledger'),
        clock(),
      );
      final meta = await metadata();
      _updates = meta.updates;
      _syncErrors = meta.sync.values
          .where((s) => s == MangaSyncState.error)
          .length;
      _episodes = await AnimeEpisodeWatch.pending(store);
    } catch (_) {
      // Sin base de datos el centro se queda con lo que ya tenía.
      _ledger ??= NexusNoticeLedger(createdAt: clock());
    } finally {
      _refreshing = false;
    }
    _recompute();
  }

  void _recompute() {
    final ledger = _ledger;
    if (ledger == null || _disposed) return;
    final anime = _anime;
    final animeKnown = anime != null && anime.supportedDownloads;
    _current = nexusNotices(
      favoriteUpdates: _updates,
      isRead: reads.isRead,
      episodeNews: _episodes,
      mangaArchive: downloads.archive,
      mangaJobs: downloads.jobs,
      since: ledger.createdAt,
      animeDownloads: animeKnown ? anime.downloads : const [],
      animeActive: ledger.animeActive,
      mangaSyncErrors: _syncErrors,
      animeMalError: anime?.malError,
    );
    final now = clock();
    final next = ledger.update(
      _current,
      now,
      anime: animeKnown ? anime.downloads : null,
    );
    _apply(next, now);
  }

  void _apply(NexusNoticeLedger next, int now) {
    final changed = !_same(next, _ledger!);
    _ledger = next;
    if (changed) unawaited(_save(next));
    _visible = next.visible(_current, now);
    _unread = next.unread(_current);
    final signature = [
      for (final n in _visible) '${n.id}|${next.isRead(n)}',
      '$_unread',
    ].join(';');
    if (signature != _signature) {
      _signature = signature;
      notifyListeners();
    }
  }

  static bool _same(NexusNoticeLedger a, NexusNoticeLedger b) =>
      setEquals(a.read, b.read) &&
      mapEquals(a.seen, b.seen) &&
      setEquals(a.animeActive, b.animeActive);

  Future<void> _save(NexusNoticeLedger ledger) async {
    try {
      await (await database()).putRecord(namespace, 'ledger', ledger.toJson());
    } catch (_) {
      // Se vuelve a intentar con el próximo cambio.
    }
  }

  void markRead(Iterable<String> ids) {
    final ledger = _ledger;
    if (ledger == null) return;
    _apply(ledger.markRead(ids), clock());
  }

  void markAllRead() => markRead(_current.map((n) => n.id));

  @override
  void dispose() {
    _disposed = true;
    downloads.removeListener(_recompute);
    reads.removeListener(_recompute);
    _anime?.removeListener(_recompute);
    super.dispose();
  }
}
