import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/content_identity.dart';
import '../../../models/online_manga.dart';
import '../../../providers/chapter_read_provider.dart';
import '../../../providers/favorites_provider.dart';
import '../../../providers/library_provider.dart';
import '../../../screens/manga_detail_logic.dart';
import '../../../screens/myanimelist_screen.dart';
import '../../../utils/manga_filter_utils.dart';
import '../../../utils/network_errors.dart';
import '../../../utils/title_sanitizer.dart';
import '../../../widgets/mal_sync_status.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';

/// Ficha editorial de manga. Toda la lógica (cargar, leer donde se quedó,
/// marcar, descargar, sincronizar con MAL) es la de la ficha de Original:
/// [MangaDetailLogic].
class NexusMangaDetail extends StatefulWidget {
  final String mangaUrl;
  final String? sourceId;
  const NexusMangaDetail({super.key, required this.mangaUrl, this.sourceId});

  @override
  State<NexusMangaDetail> createState() => _NexusMangaDetailState();
}

class _NexusMangaDetailState extends State<NexusMangaDetail>
    with MangaDetailLogic<NexusMangaDetail> {
  bool _selecting = false, _newestFirst = false, _unread = false;
  final _selected = <int>{};

  @override
  String get mangaUrl => widget.mangaUrl;

  @override
  String? get sourceId => widget.sourceId;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FutureBuilder<OnlineMangaDetail>(
      future: detailFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _MangaDetailSkeleton();
        }
        if (snapshot.hasError || snapshot.data == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: NexusMessage(
                icon: Icons.wifi_off_rounded,
                title: 'No se pudo abrir la ficha',
                detail: snapshot.hasError
                    ? NetworkErrors.friendly(snapshot.error!)
                    : 'La fuente no devolvió datos.',
                actionLabel: 'Reintentar',
                onAction: retryDetail,
              ),
            ),
          );
        }
        return _content(context, snapshot.data!);
      },
    ),
  );

  Widget _content(BuildContext context, OnlineMangaDetail detail) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    final gutter = NexusSpacing.gutter(width);
    final library = context.watch<LibraryProvider>();
    final reads = context.watch<ChapterReadProvider>();
    final favorites = context.watch<FavoritesProvider>();
    final saved = favorites.isFavorite(detail.url);
    final progress = progressOf(detail, library);
    final sameSource =
        progress != null &&
        ContentIdentity.canonical(progress.mangaPath) ==
            ContentIdentity.canonical(detail.url);
    final current = progress == null
        ? -1
        : progressChapterIndex(detail, progress);
    final readCount = detail.chapters.where((c) => reads.isRead(c.path)).length;
    final title = TitleSanitizer.clean(detail.title);
    final status = detail.status == null
        ? null
        : switch (MangaFilterUtils.normalizedStatus(detail.status)) {
            'ongoing' => 'En publicación',
            'completed' => 'Finalizado',
            _ => detail.status,
          };
    var indexes = [
      for (var i = 0; i < detail.chapters.length; i++)
        if (!_unread || !reads.isRead(detail.chapters[i].path)) i,
    ];
    if (_newestFirst) indexes = indexes.reversed.toList();
    final coverWidth = (width * .38).clamp(120.0, 220.0);

    return CustomScrollView(
      key: PageStorageKey('nexus-manga:${detail.url}'),
      slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: scope.palette.background,
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              tooltip: 'Estado en MyAnimeList',
              icon: const Icon(Icons.sync_alt_rounded),
              onPressed: () => _openMal(detail),
            ),
          ],
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.md, gutter, 0),
          sliver: SliverList.list(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: coverWidth,
                    child: AspectRatio(
                      aspectRatio: 2 / 3,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(NexusRadii.sm),
                        child: NexusMangaImage(detail.coverUrl, size: 600),
                      ),
                    ),
                  ),
                  const SizedBox(width: NexusSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (detail.type != null)
                          Text(
                            detail.type!.toUpperCase(),
                            style: text.labelSmall?.copyWith(
                              color: scope.accent,
                              letterSpacing: 1.4,
                            ),
                          ),
                        const SizedBox(height: NexusSpacing.xs),
                        Text(
                          title,
                          style: text.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.08,
                            letterSpacing: -.3,
                          ),
                        ),
                        if (detail.author case final author?
                            when author.trim().isNotEmpty) ...[
                          const SizedBox(height: NexusSpacing.sm),
                          Text(
                            author,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleSmall?.copyWith(
                              color: scope.palette.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: NexusSpacing.md),
                        Wrap(
                          spacing: NexusSpacing.sm,
                          runSpacing: NexusSpacing.sm,
                          children: [
                            if (status != null && status.isNotEmpty)
                              NexusTag(status),
                            if (detail.year != null) NexusTag(detail.year!),
                            NexusTag(
                              detail.hasMoreChapters
                                  ? '${detail.chapters.length}+ capítulos'
                                  : '${detail.chapters.length} capítulos',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: NexusSpacing.lg),
              FilledButton.icon(
                onPressed: detail.chapters.isEmpty || loadingMoreChapters
                    ? null
                    : () => readNow(detail),
                icon: Icon(
                  progress == null
                      ? Icons.menu_book_rounded
                      : Icons.play_arrow_rounded,
                ),
                label: Text(
                  progress == null
                      ? 'Comenzar a leer'
                      : 'Continuar · ${TitleSanitizer.chapterLabel(progress.chapterTitle)}'
                            '${sameSource ? ', pág. ${progress.pageIndex + 1}' : ''}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: NexusSpacing.sm),
              Wrap(
                spacing: NexusSpacing.sm,
                runSpacing: NexusSpacing.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => favorites.toggle(
                      key: detail.url,
                      title: detail.title,
                      coverPath: detail.coverUrl,
                    ),
                    icon: Icon(
                      saved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_add_outlined,
                    ),
                    label: Text(saved ? 'En tu biblioteca' : 'Añadir'),
                  ),
                  OutlinedButton.icon(
                    onPressed: detail.chapters.isEmpty
                        ? null
                        : () => unawaited(downloadOptions(detail)),
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Descargar'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openMal(detail),
                    icon: const Icon(Icons.sync_alt_rounded),
                    label: const Text('Estado en MAL'),
                  ),
                ],
              ),
              MalSyncStatus(manga: detail.toOfflineManga()),
              if (detail.description case final description?
                  when description.trim().isNotEmpty) ...[
                const SizedBox(height: NexusSpacing.lg),
                NexusExpandableText(
                  description.trim(),
                  lines: 5,
                  style: text.bodyMedium?.copyWith(height: 1.6),
                ),
              ],
              if (detail.genres.isNotEmpty) ...[
                const SizedBox(height: NexusSpacing.md),
                Wrap(
                  spacing: NexusSpacing.sm,
                  runSpacing: NexusSpacing.sm,
                  children: [for (final g in detail.genres) NexusTag(g)],
                ),
              ],
              if (detail.altTitles.isNotEmpty) ...[
                const SizedBox(height: NexusSpacing.md),
                Text(
                  detail.altTitles.join(' · '),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(fontStyle: FontStyle.italic),
                ),
              ],
              const SizedBox(height: NexusSpacing.xl),
              NexusSectionHeader(
                overline: '$readCount de ${detail.chapters.length} leídos',
                title: 'Capítulos',
              ),
              Wrap(
                spacing: NexusSpacing.sm,
                runSpacing: NexusSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    label: const Text('Sin leer'),
                    selected: _unread,
                    onSelected: (v) => setState(() => _unread = v),
                  ),
                  IconButton(
                    tooltip: _newestFirst
                        ? 'Orden de la fuente'
                        : 'Orden inverso',
                    onPressed: () =>
                        setState(() => _newestFirst = !_newestFirst),
                    icon: const Icon(Icons.swap_vert_rounded),
                  ),
                  if (_selecting) ...[
                    FilledButton.icon(
                      onPressed: _selected.isEmpty
                          ? null
                          : () {
                              final chosen = Set<int>.from(_selected);
                              setState(() {
                                _selecting = false;
                                _selected.clear();
                              });
                              unawaited(
                                downloadManga(detail, chapterIndexes: chosen),
                              );
                            },
                      icon: const Icon(Icons.download_rounded),
                      label: Text('Descargar ${_selected.length}'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _selected
                          ..clear()
                          ..addAll(indexes);
                      }),
                      child: const Text('Todos'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _selecting = false;
                        _selected.clear();
                      }),
                      child: const Text('Cancelar'),
                    ),
                  ] else
                    TextButton(
                      onPressed: detail.chapters.isEmpty
                          ? null
                          : () => setState(() => _selecting = true),
                      child: const Text('Seleccionar'),
                    ),
                ],
              ),
              if (detail.hasMoreChapters)
                Text(
                  'Lista parcial: ${detail.chapters.length} capítulos '
                  'cargados.',
                  style: text.bodySmall,
                ),
              if (loadingMoreChapters)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: NexusSpacing.sm),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              if (detail.chapters.isEmpty)
                const NexusMessage(
                  compact: true,
                  icon: Icons.hourglass_empty_rounded,
                  title: 'Sin capítulos',
                  detail: 'Esta fuente no tiene capítulos de esta obra.',
                ),
            ],
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          sliver: SliverList.builder(
            itemCount: indexes.length,
            itemBuilder: (context, i) {
              final index = indexes[i];
              final chapter = detail.chapters[index];
              final read = reads.isRead(chapter.path);
              final isCurrent = index == current;
              return _ChapterRow(
                number: chapter.number,
                title: TitleSanitizer.chapterLabel(chapter.title),
                volume: chapter.volume,
                read: read,
                readFromMal: read && reads.isFromMal(chapter.path),
                current: isCurrent,
                page: isCurrent && progress != null
                    ? progress.pageIndex + 1
                    : null,
                download: downloadStates[chapter.path],
                selected: _selecting ? _selected.contains(index) : null,
                onTap: () {
                  if (_selecting) {
                    setState(() {
                      if (!_selected.remove(index)) _selected.add(index);
                    });
                  } else {
                    openReader(detail, index);
                  }
                },
                onToggleRead: () => unawaited(toggleChapterRead(detail, index)),
              );
            },
          ),
        ),
        if (detail.hasMoreChapters)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.md, gutter, 0),
              child: OutlinedButton.icon(
                onPressed: loadingMoreChapters
                    ? null
                    : () => unawaited(loadMoreChapters(detail)),
                icon: const Icon(Icons.expand_more_rounded),
                label: Text(
                  loadingMoreChapters
                      ? 'Cargando capítulos…'
                      : 'Cargar más capítulos',
                ),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: NexusSpacing.section)),
      ],
    );
  }

  void _openMal(OnlineMangaDetail detail) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MyAnimeListScreen(manga: detail.toOfflineManga()),
      ),
    ),
  );
}

class _ChapterRow extends StatelessWidget {
  final String? number, volume, download;
  final String title;
  final bool read, readFromMal, current;
  final int? page;
  final bool? selected;
  final VoidCallback onTap, onToggleRead;
  const _ChapterRow({
    required this.number,
    required this.title,
    required this.volume,
    required this.read,
    required this.readFromMal,
    required this.current,
    required this.page,
    required this.download,
    required this.selected,
    required this.onTap,
    required this.onToggleRead,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final meta = [
      if (volume != null && volume!.isNotEmpty) 'Vol. $volume',
      if (current && page != null) 'Vas por la página $page',
      if (read) readFromMal ? 'Leído en MAL' : 'Leído',
      ?download,
    ].join(' · ');
    return Material(
      color: current ? scope.accent.withValues(alpha: .10) : Colors.transparent,
      borderRadius: BorderRadius.circular(NexusRadii.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(NexusRadii.sm),
        onTap: onTap,
        onLongPress: onToggleRead,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: NexusSizes.touch + 4),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: NexusSpacing.xs,
              vertical: NexusSpacing.xs,
            ),
            child: Row(
              children: [
                if (selected != null)
                  Checkbox(value: selected, onChanged: (_) => onTap()),
                Container(
                  width: 3,
                  height: 28,
                  margin: const EdgeInsets.only(right: NexusSpacing.md),
                  decoration: BoxDecoration(
                    color: current
                        ? scope.accent
                        : read
                        ? scope.palette.border
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall?.copyWith(
                          color: read ? scope.palette.textSecondary : null,
                        ),
                      ),
                      if (meta.isNotEmpty)
                        Text(
                          meta,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                            color: current ? scope.accent : null,
                          ),
                        ),
                    ],
                  ),
                ),
                if (selected == null)
                  IconButton(
                    tooltip: read
                        ? 'Marcar como no leído'
                        : 'Marcar como leído',
                    onPressed: onToggleRead,
                    icon: Icon(
                      read
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: read ? scope.accent : scope.palette.textSecondary,
                      size: 20,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MangaDetailSkeleton extends StatelessWidget {
  const _MangaDetailSkeleton();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Semantics(
      label: 'Cargando ficha',
      child: ListView(
        padding: const EdgeInsets.all(NexusSpacing.xl),
        children: const [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NexusSkeleton(width: 130, height: 195, radius: NexusRadii.sm),
              SizedBox(width: NexusSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NexusSkeleton(width: 160, height: 26),
                    SizedBox(height: NexusSpacing.sm),
                    NexusSkeleton(width: 110, height: 16),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: NexusSpacing.xl),
          NexusSkeleton(height: 48, radius: NexusRadii.pill),
        ],
      ),
    ),
  );
}
