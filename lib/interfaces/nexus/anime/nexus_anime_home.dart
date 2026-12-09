import 'dart:async';

import 'package:flutter/material.dart';

import '../../../features/anime/data/anime_controller.dart';
import '../../../features/anime/data/anime_mal_shelf.dart';
import '../../../features/anime/data/local_anime_downloads.dart';
import '../../../features/anime/models/anime_models.dart';
import '../../../utils/time_format.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';
import '../nexus_routes.dart';
import '../nexus_select.dart';
import '../nexus_shell.dart';

/// Inicio del universo Anime: composición cinematográfica con un destacado
/// panorámico y filas horizontales. Todo sale del controlador de YomaTV.
///
/// Secciones sin datos en YomaTV (tendencias, próximos estrenos, mejor
/// valorado) no se muestran: el catálogo no publica popularidad ni fechas de
/// estreno futuras.
class NexusAnimeHome extends StatefulWidget {
  const NexusAnimeHome({super.key});

  @override
  State<NexusAnimeHome> createState() => _NexusAnimeHomeState();
}

class _NexusAnimeHomeState extends State<NexusAnimeHome> {
  bool _scheduleAsked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scheduleAsked) return;
    _scheduleAsked = true;
    // «Se emite hoy» usa el horario de la temporada (caché de 6 horas).
    final app = NexusShellScope.of(context).anime;
    if (app.schedule.isEmpty && !app.scheduleLoading) {
      unawaited(app.loadSchedule());
    }
  }

  Future<void> _refresh(AnimeController app) => Future.wait([
    app.loadFront(),
    app.loadMalShelf(force: true),
    app.loadSchedule(refresh: true),
  ]);

  @override
  Widget build(BuildContext context) {
    final app = NexusShellScope.of(context).anime;
    // Solo lo que muestra Inicio: el progreso de las descargas (que avisa
    // cada 2 s) no la redibuja.
    return NexusSelect(
      listenable: app,
      select: () => (
        app.front,
        app.error,
        app.loading,
        app.progressVersion,
        app.libraryVersion,
        app.schedule,
        app.scheduleLoading,
        app.malWatching,
        app.malPlanned,
        app.malShelfLoading,
        app.malShelfError,
        // «Hoy» cambia a medianoche aunque no cambie el horario.
        DateTime.now().weekday,
      ),
      builder: (context) => _content(context, app),
    );
  }

  Widget _content(BuildContext context, AnimeController app) {
    final width = MediaQuery.sizeOf(context).width;
    final gutter = NexusSpacing.gutter(width);
    final recent = app.front?.items ?? const <AnimeTitle>[];
    final airing = recent.where((a) => a.active).toList();
    final today = app.scheduleFor(DateTime.now().weekday);
    final routes = NexusAnimeRoutes.of(context);
    final loading = app.loading || (app.front == null && app.error == null);
    final slivers = <Widget>[
      if (app.error != null && recent.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: NexusMessage(
              icon: Icons.wifi_off_rounded,
              title: 'No se pudo cargar YomaTV',
              detail:
                  '${animeErrorText(app.error!)}\nTu biblioteca y tus '
                  'descargas siguen disponibles.',
              actionLabel: 'Reintentar',
              onAction: () => unawaited(app.loadFront()),
            ),
          ),
        )
      else if (recent.isEmpty && loading)
        SliverToBoxAdapter(child: _HeroSkeleton(gutter: gutter))
      else if (recent.isNotEmpty)
        SliverToBoxAdapter(
          child: NexusFadeIn(
            child: _AnimeHero(anime: recent.first, app: app),
          ),
        ),
      if (app.continuing.isNotEmpty)
        _section(
          gutter,
          'Continuar viendo',
          overline: 'Donde lo dejaste',
          child: _ContinueRow(app: app, gutter: gutter),
        ),
      if (app.error != null && recent.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.lg, gutter, 0),
            child: Text(
              'Mostrando la última copia guardada. '
              '${animeErrorText(app.error!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
      if (recent.length > 1)
        _section(
          gutter,
          'Últimos episodios',
          overline: 'Recién actualizados',
          child: _PosterRow(
            items: recent.skip(1).toList(),
            gutter: gutter,
            onOpen: (a) => routes.detail(a.slug),
          ),
        ),
      if (today.isNotEmpty)
        _section(
          gutter,
          'Se emite hoy',
          overline: 'Temporada actual',
          actionLabel: 'Horario',
          onAction: routes.schedule,
          child: _PosterRow(
            items: today,
            gutter: gutter,
            onOpen: (a) => routes.detail(a.slug),
          ),
        ),
      if (airing.isNotEmpty)
        _section(
          gutter,
          'Anime en emisión',
          overline: 'Nuevos episodios cada semana',
          child: _PosterRow(
            items: airing,
            gutter: gutter,
            onOpen: (a) => routes.detail(a.slug),
          ),
        ),
      ..._malSections(context, app, gutter, routes),
      const SliverToBoxAdapter(child: SizedBox(height: NexusSpacing.section)),
    ];
    return RefreshIndicator(
      onRefresh: () => _refresh(app),
      child: CustomScrollView(
        key: const PageStorageKey('nexus-anime-home'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: slivers,
      ),
    );
  }

  /// «Recomendaciones personalizadas»: lo que tienes viendo o por ver en
  /// MyAnimeList y existe en YomaTV.
  List<Widget> _malSections(
    BuildContext context,
    AnimeController app,
    double gutter,
    NexusAnimeRoutes routes,
  ) {
    Widget shelf(String title, String overline, List<MalShelfItem> items) =>
        _section(
          gutter,
          title,
          overline: overline,
          trailing: app.malShelfLoading
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : null,
          child: _PosterRow(
            items: [for (final item in items) item.anime],
            gutter: gutter,
            progress: (i) {
              final entry = items[i].entry;
              return entry.total > 0 ? entry.watched / entry.total : null;
            },
            onOpen: (anime) {
              final item = items.firstWhere((e) => e.anime.slug == anime.slug);
              routes.detail(item.anime.slug, mal: item.entry);
            },
          ),
        );
    return [
      if (app.malWatching.isNotEmpty)
        shelf('Viendo en MyAnimeList', 'Para ti', app.malWatching),
      if (app.malPlanned.isNotEmpty)
        shelf('Por ver', 'Tu lista de MyAnimeList', app.malPlanned),
      if (app.malShelfError != null && !app.malShelfLoading)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.lg, gutter, 0),
            child: Text(
              app.malShelfError!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
    ];
  }

  Widget _section(
    double gutter,
    String title, {
    String? overline,
    String? actionLabel,
    VoidCallback? onAction,
    Widget? trailing,
    required Widget child,
  }) => SliverToBoxAdapter(
    child: NexusFadeIn(
      child: Padding(
        padding: const EdgeInsets.only(top: NexusSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 0, gutter - 8, 12),
              child: NexusSectionHeader(
                title: title,
                overline: overline,
                actionLabel: actionLabel,
                onAction: onAction,
                trailing: trailing,
              ),
            ),
            child,
          ],
        ),
      ),
    ),
  );
}

/// Destacado panorámico: ilustración, título, géneros, puntuación, sinopsis
/// breve, reproducir y biblioteca.
class _AnimeHero extends StatefulWidget {
  final AnimeTitle anime;
  final AnimeController app;
  const _AnimeHero({required this.anime, required this.app});

  @override
  State<_AnimeHero> createState() => _AnimeHeroState();
}

class _AnimeHeroState extends State<_AnimeHero> {
  bool _opening = false;

  Future<void> _play() async {
    if (_opening) return;
    setState(() => _opening = true);
    final routes = NexusAnimeRoutes.of(context);
    try {
      final detail = await widget.app.detail(widget.anime.slug);
      final episode = widget.app.resumeEpisode(detail);
      if (!mounted) return;
      if (episode == null) {
        routes.detail(widget.anime.slug);
      } else {
        routes.play(detail, episode);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo abrir. ${animeErrorText(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final anime = widget.anime;
    final app = widget.app;
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final size = MediaQuery.sizeOf(context);
    final gutter = NexusSpacing.gutter(size.width);
    final landscape = size.width > size.height;
    final height = landscape
        ? (size.height * .82).clamp(260.0, 520.0)
        : (size.width * 1.05).clamp(340.0, 560.0);
    final saved = app.isSaved(anime.slug);
    final meta = [
      if (anime.category.isNotEmpty) anime.category,
      if (anime.year.isNotEmpty) anime.year,
      if (anime.season.isNotEmpty) anime.season,
      if (anime.episodes > 0) '${anime.episodes} episodios',
    ];
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          NexusAnimeImage(anime.cover, width: 1000),
          // Degradado solo donde va el texto, para que se lea sobre la imagen.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  scope.palette.background.withAlpha(150),
                  scope.palette.background,
                ],
                stops: const [.35, .68, 1],
              ),
            ),
          ),
          Positioned(
            left: gutter,
            right: gutter,
            bottom: NexusSpacing.lg,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (anime.active)
                        const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: NexusTag(
                            'En emisión',
                            color: NexusColors.anime,
                            icon: Icons.circle,
                          ),
                        ),
                      if (anime.score != null)
                        NexusTag(
                          anime.score!.toStringAsFixed(2),
                          color: NexusColors.manga,
                          icon: Icons.star_rounded,
                        ),
                    ],
                  ),
                  const SizedBox(height: NexusSpacing.sm),
                  Text(
                    anime.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.headlineLarge,
                  ),
                  if (meta.isNotEmpty || anime.genres.isNotEmpty) ...[
                    const SizedBox(height: NexusSpacing.xs),
                    Text(
                      [...meta, ...anime.genres.take(3)].join('  ·  '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                  ],
                  if (anime.synopsis.isNotEmpty) ...[
                    const SizedBox(height: NexusSpacing.sm),
                    Text(
                      anime.synopsis,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: scope.palette.textPrimary.withAlpha(215),
                      ),
                    ),
                  ],
                  const SizedBox(height: NexusSpacing.lg),
                  Wrap(
                    spacing: NexusSpacing.sm,
                    runSpacing: NexusSpacing.sm,
                    children: [
                      FilledButton.icon(
                        onPressed: _opening ? null : () => unawaited(_play()),
                        icon: _opening
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.play_arrow_rounded),
                        label: const Text('Reproducir'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => unawaited(
                          app.updateLibrary(anime, savedValue: !saved),
                        ),
                        icon: Icon(
                          saved ? Icons.bookmark_rounded : Icons.add_rounded,
                        ),
                        label: Text(saved ? 'En tu biblioteca' : 'Biblioteca'),
                      ),
                      IconButton(
                        tooltip: 'Ver ficha',
                        onPressed: () =>
                            NexusAnimeRoutes.of(context).detail(anime.slug),
                        icon: const Icon(Icons.info_outline_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroSkeleton extends StatelessWidget {
  final double gutter;
  const _HeroSkeleton({required this.gutter});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando YomaTV',
    child: Padding(
      padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.lg, gutter, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AspectRatio(aspectRatio: 4 / 3, child: NexusSkeleton()),
          const SizedBox(height: NexusSpacing.lg),
          const NexusSkeleton(width: 220, height: 24),
          const SizedBox(height: NexusSpacing.sm),
          const NexusSkeleton(width: 160, height: 14),
          const SizedBox(height: NexusSpacing.xl),
          SizedBox(
            height: 150,
            child: Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  const Expanded(child: NexusSkeleton()),
                  if (i < 2) const SizedBox(width: NexusSpacing.md),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Episodios a medias: miniatura horizontal, episodio, progreso y tiempo
/// restante. Un toque reanuda la reproducción.
class _ContinueRow extends StatelessWidget {
  final AnimeController app;
  final double gutter;
  const _ContinueRow({required this.app, required this.gutter});

  @override
  Widget build(BuildContext context) {
    final rows = app.continuing;
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    const cardWidth = 248.0;
    return SizedBox(
      height: cardWidth * 9 / 16 + 74 * scale,
      child: ListView.separated(
        key: const PageStorageKey('nexus-anime-continue'),
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: gutter),
        itemCount: rows.length,
        separatorBuilder: (_, _) => const SizedBox(width: NexusSpacing.md),
        itemBuilder: (context, i) {
          final row = rows[i];
          final anime = AnimeTitle.fromJson(animeMap(row['anime']));
          final episode = animeMap(row['episode']);
          final duration = animeInt(row['durationMs']);
          final position = animeInt(row['positionMs']);
          final left = duration > position
              ? Duration(milliseconds: duration - position)
              : null;
          return SizedBox(
            width: cardWidth,
            child: NexusPressable(
              semanticLabel:
                  'Continuar ${anime.title}, episodio ${episode['number']}',
              onTap: () => unawaited(NexusAnimeRoutes.of(context).resume(row)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(NexusRadii.md),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          NexusAnimeImage(anime.cover, width: 500),
                          const DecoratedBox(
                            decoration: BoxDecoration(color: Color(0x33000000)),
                          ),
                          const Center(
                            child: Icon(
                              Icons.play_circle_fill_rounded,
                              size: 44,
                              color: Colors.white,
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: NexusProgressBar(
                              value: duration <= 0 ? 0 : position / duration,
                              height: 4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: NexusSpacing.sm),
                  Text(
                    anime.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                  Text(
                    [
                      'Episodio ${episode['number']}',
                      if (left != null) 'Quedan ${_remaining(left)}',
                      if (animeInt(row['updatedAt']) > 0)
                        formatTimeAgo(animeInt(row['updatedAt'])),
                    ].join(' · '),
                    maxLines: 2,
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

  static String _remaining(Duration value) =>
      value.inMinutes >= 1 ? '${value.inMinutes} min' : '${value.inSeconds} s';
}

/// Fila de pósteres verticales con título y, si se conoce, progreso.
class _PosterRow extends StatelessWidget {
  final List<AnimeTitle> items;
  final double gutter;
  final ValueChanged<AnimeTitle> onOpen;
  final double? Function(int index)? progress;
  const _PosterRow({
    required this.items,
    required this.gutter,
    required this.onOpen,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    const width = 128.0;
    return SizedBox(
      height: width * 3 / 2 + 50 * scale,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: gutter),
        itemCount: items.length.clamp(0, 30),
        separatorBuilder: (_, _) => const SizedBox(width: NexusSpacing.md),
        itemBuilder: (context, i) {
          final anime = items[i];
          final value = progress?.call(i);
          return SizedBox(
            width: width,
            child: NexusPressable(
              semanticLabel: anime.title,
              onTap: () => onOpen(anime),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(NexusRadii.md),
                    child: AspectRatio(
                      aspectRatio: 2 / 3,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          NexusAnimeImage(anime.cover, width: 300),
                          if (anime.score != null)
                            Positioned(
                              top: 6,
                              left: 6,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.black.withAlpha(170),
                                  borderRadius: BorderRadius.circular(
                                    NexusRadii.xs,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    '★ ${anime.score!.toStringAsFixed(1)}',
                                    style: text.labelSmall?.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (value != null)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: NexusProgressBar(value: value),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    anime.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelLarge,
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
