import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/library_entry.dart';
import '../../../models/manga_source.dart';
import '../../../models/online_manga.dart';
import '../../../providers/chapter_read_provider.dart';
import '../../../providers/favorites_provider.dart';
import '../../../providers/library_provider.dart';
import '../../../providers/source_provider.dart';
import '../../../services/hitomi_service.dart';
import '../../../services/manga_library_metadata.dart';
import '../../../services/myanimelist_service.dart';
import '../../../services/online_catalog_service.dart';
import '../../../utils/catalog_cache.dart';
import '../../../utils/network_errors.dart';
import '../../../utils/time_format.dart';
import '../../../utils/title_sanitizer.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';
import '../nexus_routes.dart';

/// Lecturas de la biblioteca (sin la estantería +18), de la más reciente a
/// la más antigua y una por obra aunque se leyera en dos fuentes.
List<LibraryEntry> nexusReadingEntries({
  required LibraryProvider library,
  required FavoritesProvider favorites,
  Map<String, String> links = const {},
}) {
  final seen = <String>{};
  return LibraryEntry.combine(
      local: library.mangas,
      favorites: favorites.entries,
      progress: library.getRecentProgress(),
      sourceLinks: links,
    ).where((e) => e.progress != null && !nexusIsAdult(e)).toList()
    ..sort((a, b) => b.progress!.updatedAt.compareTo(a.progress!.updatedAt))
    ..retainWhere((e) => seen.add(LibraryProvider.titleKey(e.title)));
}

/// La estantería +18 (Hitomi.la) va aparte, como en Original.
bool nexusIsAdult(LibraryEntry entry) =>
    entry.progress?.sourceId == 'hitomi' ||
    entry.references.any(HitomiService.isReference);

/// Inicio del universo Manga: composición editorial (portada vertical
/// grande y tipografía protagonista) con listas compactas.
///
/// Las fuentes no publican autor ni volúmenes en sus listados, así que esos
/// datos solo aparecen en la ficha de cada obra; tampoco hay una lista de
/// «mejor valorado» ni de «obras completadas» que no sea inventada.
class NexusMangaHome extends StatefulWidget {
  const NexusMangaHome({super.key});

  @override
  State<NexusMangaHome> createState() => _NexusMangaHomeState();
}

class _NexusMangaHomeState extends State<NexusMangaHome> {
  List<OnlineMangaSummary> _popular = const [], _updated = const [];
  MangaLibraryMetadata _metadata = const MangaLibraryMetadata();
  bool _loading = true;
  String? _error, _sourceKey;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    MyAnimeListService.shared.changes.addListener(_loadMetadata);
    unawaited(_loadMetadata());
  }

  /// Al cambiar de fuente o de idiomas se vuelve a pedir el catálogo.
  void _watchSource(SourceProvider source) {
    if (!source.isLoaded) return;
    final key = '${source.activeId}:${source.mangaDexLanguages.join(',')}';
    if (key == _sourceKey) return;
    _sourceKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadFeed());
    });
  }

  @override
  void dispose() {
    _generation++;
    MyAnimeListService.shared.changes.removeListener(_loadMetadata);
    super.dispose();
  }

  Future<void> _loadMetadata() async {
    try {
      final value = await MangaLibraryMetadata.load();
      if (mounted) setState(() => _metadata = value);
    } catch (_) {
      // Sin metadatos se muestran las lecturas sin novedades; no es un error
      // que impida usar la pantalla.
    }
  }

  /// Populares y actualizados de la fuente activa: primero la copia
  /// guardada y después la fuente, si la copia no es reciente.
  Future<void> _loadFeed({bool force = false}) async {
    final gen = ++_generation;
    final source = context.read<SourceProvider>();
    final sourceId = source.activeId;
    final languageKey = source.mangaDexLanguages.join(',');
    setState(() {
      _loading = true;
      _error = null;
    });
    final cachedHome = await CatalogCache.loadHome(
      sourceId: sourceId,
      languageKey: languageKey,
    );
    final cachedUpdated = await CatalogCache.loadUpdated(
      sourceId: sourceId,
      languageKey: languageKey,
    );
    if (!mounted || gen != _generation) return;
    setState(() {
      _popular = cachedHome;
      _updated = cachedUpdated;
    });
    final fresh = await CatalogCache.isFresh(
      sourceId: sourceId,
      languageKey: languageKey,
    );
    if (!force && fresh && cachedHome.isNotEmpty) {
      if (mounted && gen == _generation) setState(() => _loading = false);
      return;
    }
    try {
      final page = await OnlineCatalogService.fetchCatalogPageForSource(
        sourceId,
      );
      final updated = sourceId == 'mangadex'
          ? page.items
          : await OnlineCatalogService.fetchUpdated(sourceId: sourceId);
      await CatalogCache.saveHome(
        page.items,
        sourceId: sourceId,
        languageKey: languageKey,
      );
      await CatalogCache.saveUpdated(
        updated,
        sourceId: sourceId,
        languageKey: languageKey,
      );
      if (!mounted || gen != _generation) return;
      setState(() {
        _popular = page.items;
        _updated = updated;
      });
    } catch (error) {
      if (mounted && gen == _generation) {
        setState(() => _error = NetworkErrors.friendly(error));
      }
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final favorites = context.watch<FavoritesProvider>();
    final read = context.watch<ChapterReadProvider>();
    final source = context.watch<SourceProvider>();
    _watchSource(source);
    final width = MediaQuery.sizeOf(context).width;
    final gutter = NexusSpacing.gutter(width);
    final reading = nexusReadingEntries(
      library: library,
      favorites: favorites,
      links: _metadata.links,
    );
    final news = [
      for (final row in _metadata.updates)
        if (row['url'] is String && !HitomiService.isReference(row['url']))
          (
            row: row,
            unread: (row['new'] as List? ?? const [])
                .whereType<String>()
                .where((c) => !read.isRead(c))
                .length,
          ),
    ].where((e) => e.unread > 0).toList();
    final sourceName = MangaSources.label(source.activeId);
    final feedLabel = OnlineCatalogService.adapter(
      source.activeId,
    ).capabilities.feedLabel;
    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.lg, gutter, 0),
          child: reading.isNotEmpty
              ? NexusFadeIn(
                  child: _EditorialFeature.reading(
                    entry: reading.first,
                    read: read,
                  ),
                )
              : _popular.isNotEmpty
              ? NexusFadeIn(
                  child: _EditorialFeature.discover(manga: _popular.first),
                )
              : _loading
              ? const _FeatureSkeleton()
              : NexusMessage(
                  icon: Icons.auto_stories_outlined,
                  title: 'Empieza tu biblioteca',
                  detail:
                      _error ??
                      'Explora $sourceName y guarda obras con el corazón.',
                  actionLabel: _error == null ? null : 'Reintentar',
                  onAction: () => unawaited(_loadFeed(force: true)),
                ),
        ),
      ),
      if (reading.length > 1)
        _section(
          gutter,
          'Continuar leyendo',
          overline: 'Tus lecturas',
          child: Column(
            children: [
              for (final entry in reading.skip(1).take(5))
                _ReadingRow(entry: entry, read: read, gutter: gutter),
            ],
          ),
        ),
      if (news.isNotEmpty)
        _section(
          gutter,
          'Últimos capítulos',
          overline: 'De tus favoritos',
          child: Column(
            children: [
              for (final item in news.take(8))
                _NewsRow(
                  title: '${item.row['title'] ?? 'Manga'}',
                  unread: item.unread,
                  cover: _coverFor(favorites, item.row),
                  gutter: gutter,
                  onTap: () => NexusMangaRoutes.detail(
                    context,
                    item.row['url'] as String,
                  ),
                ),
            ],
          ),
        ),
      if (_updated.isNotEmpty)
        _section(
          gutter,
          feedLabel,
          overline: sourceName,
          child: _CoverRow(items: _updated, gutter: gutter),
        ),
      if (_popular.length > 1)
        _section(
          gutter,
          'Manga popular',
          overline: sourceName,
          child: _CoverRow(items: _popular.skip(1).toList(), gutter: gutter),
        ),
      if (_error != null && (_popular.isNotEmpty || reading.isNotEmpty))
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.lg, gutter, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'No se pudo actualizar $sourceName. $_error',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton(
                  onPressed: () => unawaited(_loadFeed(force: true)),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: NexusSpacing.section)),
    ];
    return RefreshIndicator(
      onRefresh: () => Future.wait([_loadFeed(force: true), _loadMetadata()]),
      child: CustomScrollView(
        key: const PageStorageKey('nexus-manga-home'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: slivers,
      ),
    );
  }

  String? _coverFor(FavoritesProvider favorites, Map<String, dynamic> row) {
    for (final favorite in favorites.entries) {
      if (favorite.key == row['id']) return favorite.coverPath;
    }
    return null;
  }

  Widget _section(
    double gutter,
    String title, {
    String? overline,
    required Widget child,
  }) => SliverToBoxAdapter(
    child: NexusFadeIn(
      child: Padding(
        padding: const EdgeInsets.only(top: NexusSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 0, gutter, NexusSpacing.md),
              child: NexusSectionHeader(title: title, overline: overline),
            ),
            child,
          ],
        ),
      ),
    ),
  );
}

/// Selección editorial: portada vertical grande y título protagonista, como
/// la apertura de una revista.
class _EditorialFeature extends StatelessWidget {
  final LibraryEntry? entry;
  final OnlineMangaSummary? manga;
  final ChapterReadProvider? read;

  const _EditorialFeature.reading({required LibraryEntry this.entry, this.read})
    : manga = null;
  const _EditorialFeature.discover({required OnlineMangaSummary this.manga})
    : entry = null,
      read = null;

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    final reading = entry != null;
    final title = TitleSanitizer.clean(entry?.title ?? manga!.title);
    final cover = entry?.cover ?? manga?.coverUrl;
    final progress = entry?.progress;
    final local = entry?.local;
    final readCount = local == null || read == null
        ? 0
        : local.chapters
              .where(
                (c) =>
                    read!.isRead(c.sourceUrl ?? c.path) || read!.isRead(c.path),
              )
              .length;
    final details = <String>[
      if (manga?.type != null) manga!.type!,
      if (manga?.status != null) manga!.status!,
      if (manga?.chapterCount != null) '${manga!.chapterCount} capítulos',
      if (local != null && local.chapters.isNotEmpty)
        '$readCount de ${local.chapters.length} capítulos leídos',
    ];
    final coverWidth = (width * .38).clamp(118.0, 220.0);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          reading ? 'SIGUES LEYENDO' : 'SELECCIÓN EDITORIAL',
          style: text.labelSmall?.copyWith(color: scope.accent),
        ),
        const SizedBox(height: NexusSpacing.sm),
        Text(
          title,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: text.headlineMedium?.copyWith(height: 1.05),
        ),
        if (progress != null) ...[
          const SizedBox(height: NexusSpacing.sm),
          Text(
            '${TitleSanitizer.chapterLabel(progress.chapterTitle)} · '
            'Pág. ${progress.pageIndex + 1}',
            style: text.labelLarge?.copyWith(color: scope.accent),
          ),
          Text(formatTimeAgo(progress.updatedAt), style: text.bodySmall),
        ],
        if (details.isNotEmpty) ...[
          const SizedBox(height: NexusSpacing.xs),
          Text(details.join('  ·  '), style: text.bodySmall),
        ],
        if (manga != null && manga!.genres.isNotEmpty) ...[
          const SizedBox(height: NexusSpacing.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final genre in manga!.genres.take(3)) NexusTag(genre),
            ],
          ),
        ],
        if (local != null && local.chapters.isNotEmpty) ...[
          const SizedBox(height: NexusSpacing.md),
          NexusProgressBar(
            value: readCount / local.chapters.length,
            semanticsLabel: 'Capítulos leídos',
          ),
        ],
        const SizedBox(height: NexusSpacing.lg),
        FilledButton.icon(
          onPressed: () => reading
              ? unawaited(NexusMangaRoutes.open(context, entry!, resume: true))
              : NexusMangaRoutes.detail(context, manga!.url),
          icon: Icon(
            reading ? Icons.menu_book_rounded : Icons.auto_stories_outlined,
          ),
          label: Text(reading ? 'Continuar leyendo' : 'Comenzar a leer'),
        ),
      ],
    );
    final coverImage = NexusPressable(
      semanticLabel: title,
      onTap: () => reading
          ? unawaited(NexusMangaRoutes.open(context, entry!))
          : NexusMangaRoutes.detail(context, manga!.url),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(NexusRadii.sm),
        child: SizedBox(
          width: coverWidth,
          child: AspectRatio(
            aspectRatio: 2 / 3,
            child: NexusMangaImage(cover, size: 480),
          ),
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        coverImage,
        const SizedBox(width: NexusSpacing.lg),
        Expanded(child: info),
      ],
    );
  }
}

class _FeatureSkeleton extends StatelessWidget {
  const _FeatureSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando manga',
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NexusSkeleton(width: 130, height: 195, radius: NexusRadii.sm),
        SizedBox(width: NexusSpacing.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NexusSkeleton(width: 90, height: 10),
              SizedBox(height: NexusSpacing.md),
              NexusSkeleton(height: 26),
              SizedBox(height: NexusSpacing.sm),
              NexusSkeleton(width: 140, height: 26),
              SizedBox(height: NexusSpacing.lg),
              NexusSkeleton(width: 160, height: 44),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Fila compacta de lectura: portada pequeña, capítulo y página.
class _ReadingRow extends StatelessWidget {
  final LibraryEntry entry;
  final ChapterReadProvider read;
  final double gutter;
  const _ReadingRow({
    required this.entry,
    required this.read,
    required this.gutter,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final progress = entry.progress!;
    final local = entry.local;
    final readCount =
        local?.chapters
            .where(
              (c) => read.isRead(c.sourceUrl ?? c.path) || read.isRead(c.path),
            )
            .length ??
        0;
    return NexusPressable(
      semanticLabel: 'Continuar ${entry.title}',
      radius: 0,
      onTap: () =>
          unawaited(NexusMangaRoutes.open(context, entry, resume: true)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(NexusRadii.xs),
              child: SizedBox(
                width: 46,
                height: 66,
                child: NexusMangaImage(entry.cover, size: 140),
              ),
            ),
            const SizedBox(width: NexusSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    TitleSanitizer.clean(entry.title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${TitleSanitizer.chapterLabel(progress.chapterTitle)} · '
                    'Pág. ${progress.pageIndex + 1} · '
                    '${formatTimeAgo(progress.updatedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall,
                  ),
                  if (local != null && local.chapters.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    NexusProgressBar(value: readCount / local.chapters.length),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}

class _NewsRow extends StatelessWidget {
  final String title;
  final String? cover;
  final int unread;
  final double gutter;
  final VoidCallback onTap;
  const _NewsRow({
    required this.title,
    required this.cover,
    required this.unread,
    required this.gutter,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    return NexusPressable(
      semanticLabel: '$title, $unread capítulos nuevos',
      radius: 0,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(NexusRadii.xs),
              child: SizedBox(
                width: 46,
                height: 66,
                child: NexusMangaImage(cover, size: 140),
              ),
            ),
            const SizedBox(width: NexusSpacing.md),
            Expanded(
              child: Text(
                TitleSanitizer.clean(title),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.titleSmall,
              ),
            ),
            const SizedBox(width: NexusSpacing.sm),
            NexusTag(
              unread == 1 ? '1 nuevo' : '$unread nuevos',
              color: scope.accent,
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila de portadas verticales con título en tipografía editorial.
class _CoverRow extends StatelessWidget {
  final List<OnlineMangaSummary> items;
  final double gutter;
  const _CoverRow({required this.items, required this.gutter});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    const width = 116.0;
    return SizedBox(
      height: width * 3 / 2 + 62 * scale,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: gutter),
        itemCount: items.length.clamp(0, 24),
        separatorBuilder: (_, _) => const SizedBox(width: NexusSpacing.md),
        itemBuilder: (context, i) {
          final manga = items[i];
          final title = TitleSanitizer.clean(manga.title);
          return SizedBox(
            width: width,
            child: NexusPressable(
              semanticLabel: title,
              onTap: () => NexusMangaRoutes.detail(context, manga.url),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(NexusRadii.xs),
                    child: AspectRatio(
                      aspectRatio: 2 / 3,
                      child: NexusMangaImage(manga.coverUrl, size: 300),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall?.copyWith(height: 1.15),
                  ),
                  if (manga.chapterCount != null || manga.type != null)
                    Text(
                      [
                        ?manga.type,
                        if (manga.chapterCount != null)
                          '${manga.chapterCount} cap.',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
