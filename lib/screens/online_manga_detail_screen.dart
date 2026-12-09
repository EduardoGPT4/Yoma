import '../providers/favorites_provider.dart';
import '../design/yoma_tokens.dart';
import '../widgets/mal_sync_status.dart';
import '../widgets/contextual_tip.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/online_manga.dart';
import '../providers/chapter_read_provider.dart';
import '../providers/library_provider.dart';
import '../utils/network_errors.dart';

import '../widgets/cached_thumbnail.dart';
import 'manga_detail_logic.dart';
import 'myanimelist_screen.dart';

part 'online_manga_detail_widgets.dart';

class OnlineMangaDetailScreen extends StatefulWidget {
  final String mangaUrl;
  final String? sourceId;

  const OnlineMangaDetailScreen({
    super.key,
    required this.mangaUrl,
    this.sourceId,
  });

  @override
  State<OnlineMangaDetailScreen> createState() =>
      _OnlineMangaDetailScreenState();
}

class _OnlineMangaDetailScreenState extends State<OnlineMangaDetailScreen>
    with MangaDetailLogic<OnlineMangaDetailScreen> {
  bool _descriptionExpanded = false;
  bool _selectMode = false;
  final Set<int> _selectedChapters = <int>{};

  @override
  String get mangaUrl => widget.mangaUrl;

  @override
  String? get sourceId => widget.sourceId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: FutureBuilder<OnlineMangaDetail>(
        future: detailFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _DetailLoadingView();
          }

          if (snapshot.hasError) {
            return _DetailErrorView(
              message: NetworkErrors.friendly(snapshot.error!),
              onRetry: retryDetail,
            );
          }

          final detail = snapshot.data;
          if (detail == null) {
            return const Center(child: Text('Sin datos.'));
          }

          final library = context.watch<LibraryProvider>();
          final chapterRead = context.watch<ChapterReadProvider>();
          final progress = progressOf(detail, library);
          final currentIndex = progress == null
              ? -1
              : progressChapterIndex(detail, progress);

          final description =
              detail.description ?? 'Sin descripción disponible.';
          final canExpandDescription = description.length > 220;

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverAppBar(
                expandedHeight: 330,
                actions: [
                  IconButton(
                    tooltip: 'MyAnimeList',
                    icon: const Icon(Icons.sync_alt),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            MyAnimeListScreen(manga: detail.toOfflineManga()),
                      ),
                    ),
                  ),
                ],
                pinned: true,
                stretch: true,
                backgroundColor: theme.colorScheme.surface,
                surfaceTintColor: Colors.transparent,
                leading: Padding(
                  padding: const EdgeInsets.all(8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(120),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withAlpha(30)),
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
                flexibleSpace: FlexibleSpaceBar(
                  stretchModes: const [
                    StretchMode.zoomBackground,
                    StretchMode.blurBackground,
                  ],
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedThumbnail(
                        sourcePath: detail.coverUrl,
                        size: 720,
                        fit: BoxFit.cover,
                        placeholderBuilder: (_) => Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                        ),
                      ),
                      // Toda la portada se oscurece por igual, salvo
                      // «YomaShi», que queda recortado con su brillo original.
                      const _BrandCutout(),
                      // Solo el borde inferior se funde con la página.
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              theme.colorScheme.surface.withAlpha(0),
                              theme.colorScheme.surface,
                            ],
                            stops: const [0.7, 1.0],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 20,
                        right: 20,
                        bottom: 18,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _CoverCard(coverUrl: detail.coverUrl),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (detail.type != null)
                                    _MetaPill(
                                      label: detail.type!,
                                      icon: Icons.auto_stories_outlined,
                                    ),
                                  const SizedBox(height: 8),
                                  Text(
                                    detail.title,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.4,
                                          height: 1.05,
                                          shadows: const [
                                            Shadow(
                                              blurRadius: 16,
                                              color: Colors.black54,
                                            ),
                                          ],
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ActionRow(
                        onRead: detail.chapters.isEmpty
                            ? null
                            : () => readNow(detail),
                        onDownload: () {
                          if (_selectMode && _selectedChapters.isNotEmpty) {
                            unawaited(
                              downloadManga(
                                detail,
                                chapterIndexes: Set<int>.from(
                                  _selectedChapters,
                                ),
                              ),
                            );
                          } else if (!_selectMode) {
                            unawaited(downloadOptions(detail));
                          }
                        },
                        readLabel: progress != null
                            ? 'Continuar lectura'
                            : 'Leer ahora',
                        readIcon: progress != null
                            ? Icons.play_arrow_rounded
                            : Icons.menu_book_rounded,
                        downloadLabel:
                            _selectMode && _selectedChapters.isNotEmpty
                            ? 'Descargar (${_selectedChapters.length})'
                            : 'Descargar',
                      ),
                      const SizedBox(height: 12),
                      Consumer<FavoritesProvider>(
                        builder: (context, favorites, _) {
                          final saved = favorites.isFavorite(detail.url);
                          return OutlinedButton.icon(
                            icon: Icon(
                              saved ? Icons.favorite : Icons.favorite_border,
                            ),
                            label: Text(
                              saved
                                  ? 'Guardado en biblioteca · Favorito'
                                  : 'Guardar en biblioteca',
                            ),
                            onPressed: () => favorites.toggle(
                              key: detail.url,
                              title: detail.title,
                              coverPath: detail.coverUrl,
                            ),
                          );
                        },
                      ),
                      const ContextualTip(
                        id: 'save-manga',
                        message:
                            'Guardar añade el manga a tu biblioteca sin descargar capítulos. Usa Descargar cuando quieras leer sin conexión.',
                      ),
                      MalSyncStatus(manga: detail.toOfflineManga()),
                      const SizedBox(height: 18),
                      _InfoStrip(
                        items: [
                          if (detail.status != null)
                            _InfoItem(
                              icon: Icons.bolt_outlined,
                              label: detail.status!,
                            ),
                          _InfoItem(
                            icon: Icons.layers_outlined,
                            label: '${detail.chapters.length} caps.',
                          ),
                          if (detail.year != null)
                            _InfoItem(
                              icon: Icons.calendar_today_outlined,
                              label: detail.year!,
                            ),
                          if (detail.author != null &&
                              detail.author!.isNotEmpty)
                            _InfoItem(
                              icon: Icons.person_outline_rounded,
                              label: detail.author!,
                            ),
                        ],
                      ),
                      if (detail.genres.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 36,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: detail.genres.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              return _MetaPill(label: detail.genres[index]);
                            },
                          ),
                        ),
                      ],
                      if (detail.altTitles.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          detail.altTitles.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withAlpha(150),
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                      if (detail.hasMoreChapters)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Lista parcial: ${detail.chapters.length} capítulos cargados. Puedes cargar más abajo.',
                          ),
                        ),
                      if (loadingMoreChapters) const LinearProgressIndicator(),
                      const SizedBox(height: 18),
                      _SectionHeader(
                        icon: Icons.subject_rounded,
                        title: 'Sinopsis',
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(YomaRadii.lg),
                          border: Border.all(
                            color: theme.colorScheme.onSurface.withAlpha(18),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              description,
                              maxLines: _descriptionExpanded ? null : 5,
                              overflow: _descriptionExpanded
                                  ? TextOverflow.visible
                                  : TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.55,
                                color: theme.colorScheme.onSurface.withAlpha(
                                  220,
                                ),
                              ),
                            ),
                            if (canExpandDescription) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _descriptionExpanded =
                                          !_descriptionExpanded;
                                    });
                                  },
                                  child: Text(
                                    _descriptionExpanded
                                        ? 'Ver menos'
                                        : 'Ver más',
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: _SectionHeader(
                              icon: Icons.format_list_numbered_rounded,
                              title: 'Capítulos',
                              trailing: '${detail.chapters.length}',
                            ),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(
                              _selectMode
                                  ? Icons.close_rounded
                                  : Icons.checklist_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _selectMode ? 'Cancelar' : 'Seleccionar',
                            ),
                            onPressed: detail.chapters.isEmpty
                                ? null
                                : () {
                                    setState(() {
                                      _selectMode = !_selectMode;
                                      if (!_selectMode) {
                                        _selectedChapters.clear();
                                      }
                                    });
                                  },
                          ),
                        ],
                      ),
                      if (_selectMode) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _selectedChapters
                                    ..clear()
                                    ..addAll(
                                      List<int>.generate(
                                        detail.chapters.length,
                                        (i) => i,
                                      ),
                                    );
                                });
                              },
                              child: Text(
                                detail.hasMoreChapters
                                    ? 'Todos los cargados'
                                    : 'Todos',
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                setState(() => _selectedChapters.clear());
                              },
                              child: const Text('Ninguno'),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
              if (detail.chapters.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(YomaRadii.lg),
                        border: Border.all(
                          color: theme.colorScheme.onSurface.withAlpha(18),
                        ),
                      ),
                      child: Text(
                        'No hay capítulos disponibles.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface.withAlpha(170),
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                  sliver: SliverList.separated(
                    itemCount: detail.chapters.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      thickness: 1,
                      color: theme.colorScheme.onSurface.withAlpha(16),
                    ),
                    itemBuilder: (context, index) {
                      final chapter = detail.chapters[index];
                      final isCurrent = index == currentIndex;
                      final isRead = chapterRead.isRead(chapter.path);
                      final selected = _selectedChapters.contains(index);

                      return _ChapterTile(
                        index: index,
                        title: chapter.title,
                        isCurrent: isCurrent,
                        isRead: isRead,
                        readFromMal:
                            isRead && chapterRead.isFromMal(chapter.path),
                        selected: _selectMode ? selected : null,
                        pageLabel:
                            downloadStates[chapter.path] ??
                            (isCurrent && progress != null
                                ? 'Pág. ${progress.pageIndex + 1}'
                                : null),
                        onTap: () {
                          if (_selectMode) {
                            setState(() {
                              if (selected) {
                                _selectedChapters.remove(index);
                              } else {
                                _selectedChapters.add(index);
                              }
                            });
                            return;
                          }
                          openReader(detail, index);
                        },
                        onLongPress: () =>
                            unawaited(toggleChapterRead(detail, index)),
                        onToggleRead: () =>
                            unawaited(toggleChapterRead(detail, index)),
                      );
                    },
                  ),
                ),
              if (detail.hasMoreChapters)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: FilledButton.icon(
                      onPressed: loadingMoreChapters
                          ? null
                          : () => loadMoreChapters(detail),
                      icon: const Icon(Icons.expand_more),
                      label: Text(
                        loadingMoreChapters
                            ? 'Cargando capítulos…'
                            : 'Cargar más capítulos',
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
