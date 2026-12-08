import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../features/anime/data/anime_controller.dart';
import '../../../features/anime/data/local_anime_downloads.dart';
import '../../../features/anime/models/anime_models.dart';
import '../../../providers/download_queue_provider.dart';
import '../../../screens/download_queue_screen.dart';
import '../../../screens/storage_screen.dart';
import '../../../services/storage_metrics.dart';
import '../../../utils/title_sanitizer.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';
import '../nexus_routes.dart';
import '../nexus_shell.dart';

/// Grupo de una descarga en el administrador.
enum NexusDownloadGroup {
  active('Descargando'),
  queued('En cola'),
  paused('Pausadas'),
  failed('Fallidas'),
  done('Completadas');

  final String label;
  const NexusDownloadGroup(this.label);
}

NexusDownloadGroup nexusAnimeGroup(AnimeDownload d) => switch (d.state) {
  'downloading' || 'verifying' => NexusDownloadGroup.active,
  'queued' || 'retry' => NexusDownloadGroup.queued,
  'paused' => NexusDownloadGroup.paused,
  'done' => NexusDownloadGroup.done,
  _ => NexusDownloadGroup.failed,
};

NexusDownloadGroup nexusMangaGroup(DownloadJob job) => switch (job.status) {
  DownloadJobStatus.downloading => NexusDownloadGroup.active,
  DownloadJobStatus.queued => NexusDownloadGroup.queued,
  DownloadJobStatus.paused => NexusDownloadGroup.paused,
  DownloadJobStatus.completed => NexusDownloadGroup.done,
  DownloadJobStatus.failed ||
  DownloadJobStatus.stopped => NexusDownloadGroup.failed,
};

String nexusBytes(int bytes) {
  if (bytes <= 0) return '0 MB';
  const mb = 1024 * 1024;
  if (bytes >= 1024 * mb) {
    return '${(bytes / (1024 * mb)).toStringAsFixed(1)} GB';
  }
  return '${(bytes / mb).toStringAsFixed(bytes >= 100 * mb ? 0 : 1)} MB';
}

/// Administrador de descargas compartido: la cola nativa de YomaTV y la de
/// YomaShi, sin copiarlas. Pausar, reanudar, cancelar o reintentar llega a
/// las mismas colas que usa Original, así que nada se duplica ni se corta al
/// cambiar de interfaz.
///
/// La cola de anime no informa de velocidad ni ofrece calidades (se descarga
/// el archivo único del servidor); se muestra el idioma del episodio.
class NexusDownloads extends StatefulWidget {
  const NexusDownloads({super.key});

  @override
  State<NexusDownloads> createState() => _NexusDownloadsState();
}

enum _Scope { all, anime, manga }

class _NexusDownloadsState extends State<NexusDownloads> {
  _Scope _scope = _Scope.all;
  int? _free;
  String? _freeFor;

  Future<void> _loadFree(String? root) async {
    if (root == null || root == _freeFor) return;
    _freeFor = root;
    try {
      final value = await StorageMetrics.freeBytes(root);
      if (mounted) setState(() => _free = value);
    } catch (_) {
      // Sin dato de espacio libre se omite la cifra.
    }
  }

  Future<void> _anime(
    AnimeController app,
    String action, {
    AnimeDownload? item,
  }) async {
    try {
      if (action == 'remove' && item != null) {
        await app.removeDownloads([item]);
      } else {
        await app.downloadControl(action, key: item?.key);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(animeErrorText(e))));
      }
    }
  }

  Future<bool> _confirm(String title, String detail) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(title),
            ),
          ],
        ),
      ) ==
      true;

  @override
  Widget build(BuildContext context) {
    final app = NexusShellScope.of(context).anime;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => _content(context, app),
    );
  }

  Widget _content(BuildContext context, AnimeController app) {
    final queue = context.watch<DownloadQueueProvider>();
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    final gutter = NexusSpacing.gutter(width);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_loadFree(queue.downloadRoot)),
    );
    final showAnime = _scope != _Scope.manga;
    final showManga = _scope != _Scope.anime;
    final animeItems = showAnime
        ? app.downloads.where((d) => d.state != 'removed').toList()
        : const <AnimeDownload>[];
    final mangaJobs = showManga ? queue.jobs : const <DownloadJob>[];
    final archive = showManga ? queue.archive : const <DownloadArchiveEntry>[];
    final animeBytes = app.downloads
        .where((d) => d.ready)
        .fold<int>(0, (sum, d) => sum + (d.total > 0 ? d.total : d.bytes));
    final groups = <NexusDownloadGroup, List<Widget>>{};
    for (final d in animeItems) {
      groups
          .putIfAbsent(nexusAnimeGroup(d), () => [])
          .add(_animeTile(context, app, d, gutter));
    }
    for (final job in mangaJobs) {
      groups
          .putIfAbsent(nexusMangaGroup(job), () => [])
          .add(_mangaTile(context, queue, job, gutter));
    }
    for (final entry in archive.take(30)) {
      groups
          .putIfAbsent(NexusDownloadGroup.done, () => [])
          .add(_archiveTile(context, queue, entry, gutter));
    }
    final empty = groups.isEmpty;
    return CustomScrollView(
      key: const PageStorageKey('nexus-downloads'),
      slivers: [
        SliverSafeArea(
          bottom: false,
          sliver: SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.lg, gutter, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Descargas', style: text.headlineMedium),
                  const SizedBox(height: NexusSpacing.md),
                  SegmentedButton<_Scope>(
                    segments: const [
                      ButtonSegment(value: _Scope.all, label: Text('Todo')),
                      ButtonSegment(
                        value: _Scope.anime,
                        label: Text('Anime'),
                        icon: Icon(Icons.play_arrow_rounded),
                      ),
                      ButtonSegment(
                        value: _Scope.manga,
                        label: Text('Manga'),
                        icon: Icon(Icons.view_agenda_outlined),
                      ),
                    ],
                    selected: {_scope},
                    showSelectedIcon: false,
                    onSelectionChanged: (value) =>
                        setState(() => _scope = value.first),
                  ),
                  const SizedBox(height: NexusSpacing.lg),
                  _StorageSummary(
                    animeBytes: animeBytes,
                    free: _free,
                    onManage: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const StorageScreen(),
                      ),
                    ),
                  ),
                  if (showAnime && app.supportedDownloads) ...[
                    const SizedBox(height: NexusSpacing.md),
                    _AnimeQueueBar(
                      paused: app.paused,
                      wifiOnly: app.wifiOnly,
                      onToggle: () => unawaited(
                        _anime(app, app.paused ? 'resumeAll' : 'pauseAll'),
                      ),
                    ),
                  ],
                  if (app.downloadError != null && showAnime)
                    Padding(
                      padding: const EdgeInsets.only(top: NexusSpacing.sm),
                      child: Text(
                        animeErrorText(app.downloadError!),
                        style: text.bodySmall?.copyWith(
                          color: NexusColors.error,
                        ),
                      ),
                    ),
                  if (queue.persistenceError != null && showManga)
                    Padding(
                      padding: const EdgeInsets.only(top: NexusSpacing.sm),
                      child: Text(
                        queue.persistenceError!,
                        style: text.bodySmall?.copyWith(
                          color: NexusColors.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (empty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: NexusMessage(
                icon: Icons.download_done_rounded,
                title: 'No hay descargas',
                detail: _scope == _Scope.manga
                    ? 'Descarga capítulos desde la ficha de un manga para '
                          'leerlos sin conexión.'
                    : 'Descarga episodios desde la ficha de un anime o '
                          'capítulos desde la de un manga.',
                actionLabel: 'Explorar',
                onAction: () =>
                    NexusShellScope.of(context).selectTab(NexusTab.explore),
              ),
            ),
          ),
        for (final group in NexusDownloadGroup.values)
          if (groups[group] case final tiles?) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  NexusSpacing.xl,
                  gutter,
                  NexusSpacing.sm,
                ),
                child: NexusSectionHeader(
                  title: '${group.label} · ${tiles.length}',
                ),
              ),
            ),
            SliverList.list(children: tiles),
          ],
        if (showManga && queue.jobs.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.md, gutter, 0),
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DownloadQueueScreen(),
                  ),
                ),
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Ordenar la cola de manga y más opciones'),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: NexusSpacing.section)),
      ],
    );
  }

  Widget _animeTile(
    BuildContext context,
    AnimeController app,
    AnimeDownload d,
    double gutter,
  ) {
    final group = nexusAnimeGroup(d);
    final progress = d.total > 0 ? d.bytes / d.total : null;
    final detail = [
      'Episodio ${d.number}',
      d.language,
      if (d.ready && d.total > 0)
        nexusBytes(d.total)
      else if (d.total > 0)
        '${nexusBytes(d.bytes)} de ${nexusBytes(d.total)}',
      if (!d.ready) animeDownloadStateLabel(d.state),
    ];
    return _DownloadTile(
      accent: NexusColors.anime,
      kind: 'Anime',
      cover: NexusAnimeImage('${d.raw['cover'] ?? ''}', width: 200),
      title: d.title,
      detail: detail.join(' · '),
      error: group == NexusDownloadGroup.failed && d.error.isNotEmpty
          ? d.error
          : null,
      progress: group == NexusDownloadGroup.done ? null : progress,
      gutter: gutter,
      onTap: d.ready ? () => unawaited(_playOffline(app, d)) : null,
      actions: [
        if (d.ready)
          _Action(Icons.play_arrow_rounded, 'Reproducir sin conexión', () {
            unawaited(_playOffline(app, d));
          }),
        if (group == NexusDownloadGroup.active ||
            group == NexusDownloadGroup.queued)
          _Action(
            Icons.pause_rounded,
            'Pausar',
            () => unawaited(_anime(app, 'pause', item: d)),
          ),
        if (group == NexusDownloadGroup.paused ||
            group == NexusDownloadGroup.failed)
          _Action(
            Icons.refresh_rounded,
            group == NexusDownloadGroup.paused ? 'Reanudar' : 'Reintentar',
            () => unawaited(_anime(app, 'retry', item: d)),
          ),
        _Action(
          d.ready ? Icons.delete_outline_rounded : Icons.close_rounded,
          d.ready ? 'Eliminar archivo' : 'Cancelar descarga',
          () async {
            final title = d.ready ? 'Eliminar' : 'Cancelar';
            if (await _confirm(
              title,
              d.ready
                  ? 'Se borrará el episodio ${d.number} de ${d.title} del '
                        'teléfono.'
                  : 'Se cancelará la descarga del episodio ${d.number}.',
            )) {
              await _anime(app, 'remove', item: d);
            }
          },
        ),
      ],
    );
  }

  /// Reproduce el archivo descargado con el reproductor de YomaTV.
  Future<void> _playOffline(AnimeController app, AnimeDownload d) async {
    final routes = NexusAnimeRoutes.of(context);
    try {
      final detail = await app.detail(d.slug);
      final episode = detail.episodes
          .where((e) => e.id == animeInt(d.raw['episode_id']))
          .firstOrNull;
      if (episode == null) {
        throw 'El episodio ya no aparece en el listado de YomaTV.';
      }
      routes.play(detail, episode);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo reproducir. ${animeErrorText(e)}'),
            action: SnackBarAction(
              label: 'Ficha',
              onPressed: () => routes.detail(d.slug),
            ),
          ),
        );
      }
    }
  }

  Widget _mangaTile(
    BuildContext context,
    DownloadQueueProvider queue,
    DownloadJob job,
    double gutter,
  ) {
    final group = nexusMangaGroup(job);
    final pages = job.totalPages > 0
        ? '${job.completedPages} de ${job.totalPages} páginas'
        : null;
    final speed =
        job.status == DownloadJobStatus.downloading && job.bytesPerSecond > 0
        ? '${nexusBytes(job.bytesPerSecond.round())}/s'
        : null;
    return _DownloadTile(
      accent: NexusColors.manga,
      kind: 'Manga',
      cover: NexusMangaImage(job.manga.coverUrl, size: 200),
      title: job.manga.title,
      detail: [
        '${job.completedChapters} de ${job.totalChapters} capítulos',
        ?pages,
        if (job.receivedBytes > 0) nexusBytes(job.receivedBytes),
        ?speed,
        ?job.etaLabel,
        if (job.currentChapter != null && group == NexusDownloadGroup.active)
          TitleSanitizer.chapterLabel(job.currentChapter!),
      ].join(' · '),
      error: group == NexusDownloadGroup.failed ? job.error : null,
      progress: job.progress,
      gutter: gutter,
      actions: [
        if (group == NexusDownloadGroup.active ||
            group == NexusDownloadGroup.queued)
          _Action(Icons.pause_rounded, 'Pausar', () => queue.pauseJob(job.id)),
        if (group == NexusDownloadGroup.paused ||
            group == NexusDownloadGroup.failed)
          _Action(
            Icons.refresh_rounded,
            group == NexusDownloadGroup.paused
                ? 'Reanudar'
                : 'Reintentar pendientes',
            () => queue.resumeJob(job.id),
          ),
        if (group != NexusDownloadGroup.done)
          _Action(Icons.stop_rounded, 'Detener', () async {
            if (await _confirm(
              'Detener',
              'Los capítulos ya descargados se conservan.',
            )) {
              queue.stopJob(job.id);
            }
          }),
      ],
    );
  }

  Widget _archiveTile(
    BuildContext context,
    DownloadQueueProvider queue,
    DownloadArchiveEntry entry,
    double gutter,
  ) => _DownloadTile(
    accent: NexusColors.manga,
    kind: 'Manga',
    cover: NexusMangaImage(entry.coverUrl, size: 200),
    title: entry.title,
    detail: [
      '${entry.completedChapters} capítulos',
      if (entry.rangeLabel.isNotEmpty) entry.rangeLabel,
      if (entry.completedPages > 0) '${entry.completedPages} páginas',
    ].join(' · '),
    gutter: gutter,
    actions: [
      _Action(
        Icons.playlist_remove_rounded,
        'Quitar del historial',
        () => queue.removeArchiveEntry(entry.id),
      ),
    ],
  );
}

class _Action {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Action(this.icon, this.label, this.onTap);
}

class _DownloadTile extends StatelessWidget {
  final Color accent;
  final String kind, title, detail;
  final String? error;
  final Widget cover;
  final double? progress;
  final double gutter;
  final VoidCallback? onTap;
  final List<_Action> actions;
  const _DownloadTile({
    required this.accent,
    required this.kind,
    required this.cover,
    required this.title,
    required this.detail,
    required this.gutter,
    required this.actions,
    this.error,
    this.progress,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return NexusPressable(
      radius: 0,
      semanticLabel: '$kind: $title. $detail',
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, 8, gutter - 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(NexusRadii.sm),
              child: SizedBox(width: 48, height: 68, child: cover),
            ),
            const SizedBox(width: NexusSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        kind.toUpperCase(),
                        style: text.labelSmall?.copyWith(color: accent),
                      ),
                    ],
                  ),
                  Text(
                    TitleSanitizer.clean(title),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall,
                  ),
                  if (error != null)
                    Text(
                      error!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(color: NexusColors.error),
                    ),
                  if (progress != null) ...[
                    const SizedBox(height: 6),
                    NexusProgressBar(value: progress!, color: accent),
                  ],
                ],
              ),
            ),
            if (actions.isNotEmpty)
              PopupMenuButton<_Action>(
                tooltip: 'Acciones de la descarga',
                onSelected: (action) => action.onTap(),
                itemBuilder: (_) => [
                  for (final action in actions)
                    PopupMenuItem(
                      value: action,
                      child: Row(
                        children: [
                          Icon(action.icon, size: 20),
                          const SizedBox(width: 12),
                          Flexible(child: Text(action.label)),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _StorageSummary extends StatelessWidget {
  final int animeBytes;
  final int? free;
  final VoidCallback onManage;
  const _StorageSummary({
    required this.animeBytes,
    required this.free,
    required this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    return Material(
      color: scope.palette.surface,
      borderRadius: BorderRadius.circular(NexusRadii.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(NexusRadii.lg),
        onTap: onManage,
        child: Padding(
          padding: const EdgeInsets.all(NexusSpacing.lg),
          child: Row(
            children: [
              Icon(
                Icons.sd_storage_outlined,
                color: scope.palette.textSecondary,
              ),
              const SizedBox(width: NexusSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Almacenamiento', style: text.titleSmall),
                    Text(
                      [
                        'Anime descargado: ${nexusBytes(animeBytes)}',
                        if (free != null) 'Libre: ${nexusBytes(free!)}',
                      ].join(' · '),
                      style: text.bodySmall,
                    ),
                    Text(
                      'Manga, caché y limpieza en Almacenamiento',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimeQueueBar extends StatelessWidget {
  final bool paused, wifiOnly;
  final VoidCallback onToggle;
  const _AnimeQueueBar({
    required this.paused,
    required this.wifiOnly,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            [
              paused ? 'Cola de anime en pausa' : 'Cola de anime activa',
              if (wifiOnly) 'solo con Wi-Fi',
            ].join(' · '),
            style: text.bodySmall,
          ),
        ),
        TextButton.icon(
          onPressed: onToggle,
          icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
          label: Text(paused ? 'Reanudar todo' : 'Pausar todo'),
        ),
      ],
    );
  }
}
