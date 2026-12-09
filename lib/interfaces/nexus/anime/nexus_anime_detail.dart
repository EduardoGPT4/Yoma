import 'dart:async';

import 'package:flutter/material.dart';

import '../../../features/anime/data/anime_controller.dart';
import '../../../features/anime/data/local_anime_downloads.dart';
import '../../../features/anime/models/anime_models.dart';
import '../../../features/anime/screens/anime_detail_screen.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';
import 'nexus_anime_edit.dart';

/// Secciones de la ficha de anime.
enum NexusAnimeSection {
  episodes('Episodios'),
  seasons('Temporadas'),
  similar('Similares'),
  info('Información');

  final String label;
  const NexusAnimeSection(this.label);
}

/// Ficha cinematográfica de anime. Los datos y las acciones son los de
/// YomaTV ([AnimeController]): reproducir, biblioteca, descargas, estado y
/// vínculo con MyAnimeList.
class NexusAnimeDetail extends StatefulWidget {
  final AnimeController app;
  final String slug;
  final void Function(AnimeDetail, AnimeEpisode) play;
  final ValueChanged<String> open;
  final VoidCallback web, myAnimeList;
  const NexusAnimeDetail({
    super.key,
    required this.app,
    required this.slug,
    required this.play,
    required this.open,
    required this.web,
    required this.myAnimeList,
  });

  @override
  State<NexusAnimeDetail> createState() => _NexusAnimeDetailState();
}

class _NexusAnimeDetailState extends State<NexusAnimeDetail> {
  late Future<AnimeDetail> _detail = widget.app.detail(widget.slug);
  AnimeDetail? _shown;
  var _section = NexusAnimeSection.episodes;
  late String _language = '${widget.app.settings['language'] ?? 'SUB'}';
  bool _reverse = false, _unwatched = false, _selecting = false;
  final _selected = <int>{};

  @override
  void initState() {
    super.initState();
    widget.app.addListener(_refreshed);
  }

  @override
  void dispose() {
    widget.app.removeListener(_refreshed);
    super.dispose();
  }

  /// La ficha guardada se muestra al instante y se cambia al actualizarse.
  void _refreshed() {
    final latest = widget.app.details[widget.slug];
    if (latest == null || identical(latest, _shown)) return;
    _shown = latest;
    setState(() {
      _detail = Future.value(latest);
    });
  }

  Future<void> _download(
    AnimeDetail detail,
    List<AnimeEpisode> episodes,
  ) async {
    if (episodes.isEmpty) return;
    final queued = await enqueueAnimeEpisodes(
      widget.app,
      detail,
      episodes,
      _language,
      ScaffoldMessenger.of(context),
    );
    if (queued && mounted) {
      setState(() {
        _selected.clear();
        _selecting = false;
      });
    }
  }

  Future<void> _downloadOptions(AnimeDetail detail) async {
    final app = widget.app;
    final missing = [
      for (final episode in detail.episodes)
        if (app.downloaded(episode, _language) == null) episode,
    ];
    final unwatched = [
      for (final episode in missing)
        if (app.positions[episode.key]?['watched'] != true) episode,
    ];
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              NexusSpacing.xl,
              0,
              NexusSpacing.xl,
              NexusSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Descargar episodios',
                  style: Theme.of(sheet).textTheme.titleLarge,
                ),
                const SizedBox(height: NexusSpacing.md),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    for (final code in ['SUB', 'LAT', 'DUB'])
                      ButtonSegment(
                        value: code,
                        label: Text(
                          animeLanguageLabel(code),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  selected: {_language},
                  onSelectionChanged: (value) {
                    set(() {});
                    setState(() => _language = value.single);
                  },
                ),
                const SizedBox(height: NexusSpacing.sm),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  enabled: unwatched.isNotEmpty,
                  leading: const Icon(Icons.playlist_play_rounded),
                  title: const Text('Los que no has visto'),
                  subtitle: Text('${unwatched.length} episodios'),
                  onTap: () => Navigator.pop(sheet, 'unwatched'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  enabled: missing.isNotEmpty,
                  leading: const Icon(Icons.download_rounded),
                  title: const Text('Todos los que faltan'),
                  subtitle: Text('${missing.length} episodios'),
                  onTap: () => Navigator.pop(sheet, 'missing'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.checklist_rounded),
                  title: const Text('Elegir episodios'),
                  onTap: () => Navigator.pop(sheet, 'choose'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'unwatched':
        await _download(detail, unwatched);
      case 'missing':
        await _download(detail, missing);
      case 'choose':
        setState(() {
          _section = NexusAnimeSection.episodes;
          _selecting = true;
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FutureBuilder<AnimeDetail>(
      future: _detail,
      builder: (context, snapshot) {
        if (snapshot.hasError && !snapshot.hasData) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: NexusMessage(
                icon: Icons.wifi_off_rounded,
                title: 'No se pudo abrir la ficha',
                detail: animeErrorText(snapshot.error!),
                actionLabel: 'Reintentar',
                onAction: () => setState(
                  () => _detail = widget.app.detail(widget.slug, refresh: true),
                ),
              ),
            ),
          );
        }
        final detail = snapshot.data;
        if (detail == null) return const _DetailSkeleton();
        return ListenableBuilder(
          listenable: widget.app,
          builder: (context, _) => _content(context, detail),
        );
      },
    ),
  );

  Widget _content(BuildContext context, AnimeDetail detail) {
    final app = widget.app;
    final anime = detail.anime;
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    final gutter = NexusSpacing.gutter(width);
    final resume = app.resumeEpisode(detail);
    final started = app.history.any((row) => row['slug'] == anime.slug);
    final saved = app.isSaved(anime.slug);
    final row = app.saved[anime.slug];
    final watched = detail.episodes
        .where((e) => app.positions[e.key]?['watched'] == true)
        .length;
    final sections = [
      NexusAnimeSection.episodes,
      if (detail.seasons.length > 1) NexusAnimeSection.seasons,
      NexusAnimeSection.similar,
      NexusAnimeSection.info,
    ];
    if (!sections.contains(_section)) _section = NexusAnimeSection.episodes;
    final status = anime.airing.isNotEmpty
        ? anime.airing
        : anime.active
        ? 'En emisión'
        : '';
    return CustomScrollView(
      key: PageStorageKey('nexus-anime:${anime.slug}'),
      slivers: [
        SliverAppBar(
          pinned: true,
          stretch: true,
          expandedHeight: (width * 9 / 16).clamp(200.0, 360.0),
          backgroundColor: scope.palette.background,
          title: Text(
            anime.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: 'Ver en la web',
              onPressed: widget.web,
              icon: const Icon(Icons.open_in_browser_rounded),
            ),
          ],
          flexibleSpace: FlexibleSpaceBar(
            collapseMode: CollapseMode.parallax,
            background: Stack(
              fit: StackFit.expand,
              children: [
                NexusAnimeImage(
                  anime.cover,
                  width: 1080,
                  alignment: Alignment.topCenter,
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        NexusColors.scrim.withValues(alpha: .45),
                        scope.palette.background.withValues(alpha: .15),
                        scope.palette.background,
                      ],
                      stops: const [0, .55, 1],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 0),
          sliver: SliverList.list(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    width: (width * .26).clamp(88.0, 140.0),
                    child: AspectRatio(
                      aspectRatio: 2 / 3,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(NexusRadii.sm),
                        child: NexusAnimeImage(anime.cover, width: 400),
                      ),
                    ),
                  ),
                  const SizedBox(width: NexusSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          anime.title,
                          style: text.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                          ),
                        ),
                        if (anime.alternatives.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              anime.alternatives.first,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: NexusSpacing.md),
              Wrap(
                spacing: NexusSpacing.sm,
                runSpacing: NexusSpacing.sm,
                children: [
                  if (anime.score != null)
                    NexusTag(
                      'MAL ${anime.score!.toStringAsFixed(2)}',
                      icon: Icons.star_rounded,
                      color: const Color(0xFFFFD27A),
                    ),
                  if (status.isNotEmpty)
                    NexusTag(status, color: anime.active ? scope.accent : null),
                  if (anime.category.isNotEmpty) NexusTag(anime.category),
                  if (anime.season.isNotEmpty || anime.year.isNotEmpty)
                    NexusTag(
                      [
                        anime.season,
                        anime.year,
                      ].where((v) => v.isNotEmpty).join(' '),
                    ),
                  if (detail.episodes.isNotEmpty || anime.episodes > 0)
                    NexusTag(
                      '${detail.episodes.isNotEmpty ? detail.episodes.length : anime.episodes} episodios',
                    ),
                ],
              ),
              const SizedBox(height: NexusSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: resume == null
                          ? null
                          : () => widget.play(detail, resume),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        resume == null
                            ? 'Sin episodios'
                            : started
                            ? 'Continuar · Ep. ${resume.number}'
                            : 'Reproducir · Ep. ${resume.number}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: NexusSpacing.sm),
              Wrap(
                spacing: NexusSpacing.sm,
                runSpacing: NexusSpacing.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: () =>
                        app.updateLibrary(anime, savedValue: !saved),
                    icon: Icon(
                      saved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_add_outlined,
                    ),
                    label: Text(saved ? 'En tu biblioteca' : 'Añadir'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => nexusEditAnime(context, app, anime),
                    icon: const Icon(Icons.tune_rounded),
                    label: Text(
                      row != null && animeInt(row['score']) > 0
                          ? 'Estado · ★ ${animeInt(row['score'])}'
                          : 'Estado y puntuación',
                    ),
                  ),
                  if (app.supportedDownloads)
                    OutlinedButton.icon(
                      onPressed: detail.episodes.isEmpty
                          ? null
                          : () => _downloadOptions(detail),
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Descargar'),
                    ),
                ],
              ),
              const SizedBox(height: NexusSpacing.md),
              AnimeMalLinkTile(
                controller: app,
                slug: anime.slug,
                openMal: widget.myAnimeList,
              ),
              if (anime.synopsis.isNotEmpty)
                NexusExpandableText(
                  anime.synopsis,
                  lines: 4,
                  style: text.bodyMedium?.copyWith(height: 1.55),
                ),
              if (anime.genres.isNotEmpty) ...[
                const SizedBox(height: NexusSpacing.md),
                Wrap(
                  spacing: NexusSpacing.sm,
                  runSpacing: NexusSpacing.sm,
                  children: [for (final g in anime.genres) NexusTag(g)],
                ),
              ],
              if (detail.warning.isNotEmpty) ...[
                const SizedBox(height: NexusSpacing.md),
                Text(
                  detail.warning,
                  style: text.bodySmall?.copyWith(color: NexusColors.error),
                ),
              ],
              const SizedBox(height: NexusSpacing.xl),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<NexusAnimeSection>(
                  showSelectedIcon: false,
                  segments: [
                    for (final section in sections)
                      ButtonSegment(value: section, label: Text(section.label)),
                  ],
                  selected: {_section},
                  onSelectionChanged: (value) =>
                      setState(() => _section = value.single),
                ),
              ),
              const SizedBox(height: NexusSpacing.md),
            ],
          ),
        ),
        ...switch (_section) {
          NexusAnimeSection.episodes => _episodes(
            context,
            detail,
            gutter,
            watched,
          ),
          NexusAnimeSection.seasons => [
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              sliver: SliverList.list(
                children: [
                  for (final season in detail.seasons)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        season.slug == anime.slug
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: season.slug == anime.slug ? scope.accent : null,
                      ),
                      title: Text(season.label),
                      subtitle: season.category.isEmpty
                          ? null
                          : Text(season.category),
                      trailing: season.slug == anime.slug
                          ? const Text('Abierta')
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: season.slug == anime.slug
                          ? null
                          : () => widget.open(season.slug),
                    ),
                ],
              ),
            ),
          ],
          NexusAnimeSection.similar => [
            SliverToBoxAdapter(
              child: _SimilarList(
                app: app,
                detail: detail,
                gutter: gutter,
                open: widget.open,
              ),
            ),
          ],
          NexusAnimeSection.info => [
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              sliver: SliverList.list(
                children: [
                  for (final (label, value) in [
                    ('Formato', anime.category),
                    ('Estado', status),
                    ('Temporada', anime.season),
                    ('Año', anime.year),
                    (
                      'Episodios',
                      detail.episodes.isEmpty
                          ? (anime.episodes > 0 ? '${anime.episodes}' : '')
                          : '${detail.episodes.length} publicados · $watched vistos',
                    ),
                    (
                      'Puntuación en MAL',
                      anime.score == null
                          ? ''
                          : anime.score!.toStringAsFixed(2),
                    ),
                    ('Géneros', anime.genres.join(', ')),
                    ('Otros títulos', anime.alternatives.join('\n')),
                  ])
                    if (value.isNotEmpty) _InfoRow(label: label, value: value),
                  Padding(
                    padding: const EdgeInsets.only(top: NexusSpacing.md),
                    child: Text(
                      'Datos de YomaTV. La fuente no indica estudio ni '
                      'duración de los episodios.',
                      style: text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        },
        const SliverToBoxAdapter(child: SizedBox(height: NexusSpacing.section)),
      ],
    );
  }

  List<Widget> _episodes(
    BuildContext context,
    AnimeDetail detail,
    double gutter,
    int watched,
  ) {
    final app = widget.app;
    final text = Theme.of(context).textTheme;
    var episodes = [
      for (final episode in detail.episodes)
        if (!_unwatched || app.positions[episode.key]?['watched'] != true)
          episode,
    ];
    if (_reverse) episodes = episodes.reversed.toList();
    return [
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        sliver: SliverToBoxAdapter(
          child: Wrap(
            spacing: NexusSpacing.sm,
            runSpacing: NexusSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$watched de ${detail.episodes.length} vistos',
                style: text.bodySmall,
              ),
              FilterChip(
                label: const Text('Sin ver'),
                selected: _unwatched,
                onSelected: (v) => setState(() => _unwatched = v),
              ),
              IconButton(
                tooltip: _reverse
                    ? 'Del primero al último'
                    : 'Del último al primero',
                onPressed: () => setState(() => _reverse = !_reverse),
                icon: const Icon(Icons.swap_vert_rounded),
              ),
              if (app.supportedDownloads)
                _selecting
                    ? FilledButton.icon(
                        onPressed: _selected.isEmpty
                            ? null
                            : () => _download(detail, [
                                for (final e in detail.episodes)
                                  if (_selected.contains(e.id)) e,
                              ]),
                        icon: const Icon(Icons.download_rounded),
                        label: Text('Descargar ${_selected.length}'),
                      )
                    : TextButton(
                        onPressed: () => setState(() => _selecting = true),
                        child: const Text('Seleccionar'),
                      ),
              if (_selecting)
                TextButton(
                  onPressed: () => setState(() {
                    _selecting = false;
                    _selected.clear();
                  }),
                  child: const Text('Cancelar'),
                ),
            ],
          ),
        ),
      ),
      if (detail.episodes.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(gutter),
            child: const NexusMessage(
              compact: true,
              icon: Icons.hourglass_empty_rounded,
              title: 'Aún no hay episodios',
              detail: 'La fuente todavía no ha publicado ninguno.',
            ),
          ),
        ),
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        sliver: SliverList.builder(
          itemCount: episodes.length,
          itemBuilder: (context, i) => _EpisodeTile(
            app: app,
            detail: detail,
            episode: episodes[i],
            language: _language,
            selected: _selecting ? _selected.contains(episodes[i].id) : null,
            onTap: () {
              final episode = episodes[i];
              if (_selecting) {
                setState(() {
                  if (!_selected.remove(episode.id)) _selected.add(episode.id);
                });
              } else {
                widget.play(detail, episode);
              }
            },
            onDownload: () => _download(detail, [episodes[i]]),
          ),
        ),
      ),
    ];
  }
}

class _EpisodeTile extends StatelessWidget {
  final AnimeController app;
  final AnimeDetail detail;
  final AnimeEpisode episode;
  final String language;
  final bool? selected;
  final VoidCallback onTap, onDownload;
  const _EpisodeTile({
    required this.app,
    required this.detail,
    required this.episode,
    required this.language,
    required this.selected,
    required this.onTap,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final p = app.positions[episode.key];
    final watched = p?['watched'] == true;
    final position = animeInt(p?['positionMs']);
    final duration = animeInt(p?['durationMs']);
    final download = app.downloaded(episode, language);
    final progress = !watched && duration > 0 ? position / duration : null;
    final status = [
      if (watched) p?['source'] == 'mal' ? 'Visto en MAL' : 'Visto',
      if (!watched && position > 0) 'Vas por el min ${position ~/ 60000}',
      if (download != null)
        download.ready ? 'Descargado' : animeDownloadStateLabel(download.state),
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(NexusRadii.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: NexusSpacing.sm),
        child: Row(
          children: [
            if (selected != null)
              Checkbox(value: selected, onChanged: (_) => onTap()),
            Container(
              width: 56,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: watched
                    ? scope.accent.withValues(alpha: .18)
                    : scope.palette.elevated,
                borderRadius: BorderRadius.circular(NexusRadii.xs),
              ),
              child: watched
                  ? Icon(Icons.check_rounded, color: scope.accent, size: 20)
                  : Text(episode.number, style: text.titleSmall),
            ),
            const SizedBox(width: NexusSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Episodio ${episode.number}', style: text.titleSmall),
                  if (status.isNotEmpty)
                    Text(
                      status,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                  if (progress != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: NexusProgressBar(
                        value: progress,
                        semanticsLabel: 'Progreso del episodio',
                      ),
                    ),
                ],
              ),
            ),
            if (selected == null)
              PopupMenuButton<String>(
                tooltip: 'Opciones del episodio ${episode.number}',
                onSelected: (action) async {
                  if (action == 'watched') {
                    await app.mark(detail.anime, episode, !watched);
                  } else if (action == 'download') {
                    onDownload();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'watched',
                    child: Text(watched ? 'Marcar sin ver' : 'Marcar visto'),
                  ),
                  if (app.supportedDownloads && download == null)
                    const PopupMenuItem(
                      value: 'download',
                      child: Text('Descargar'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _SimilarList extends StatefulWidget {
  final AnimeController app;
  final AnimeDetail detail;
  final double gutter;
  final ValueChanged<String> open;
  const _SimilarList({
    required this.app,
    required this.detail,
    required this.gutter,
    required this.open,
  });

  @override
  State<_SimilarList> createState() => _SimilarListState();
}

class _SimilarListState extends State<_SimilarList> {
  late Future<List<AnimeTitle>> _items = widget.app.similar(widget.detail);

  @override
  void didUpdateWidget(covariant _SimilarList old) {
    super.didUpdateWidget(old);
    if (!identical(old.detail, widget.detail)) {
      _items = widget.app.similar(widget.detail);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<AnimeTitle>>(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(NexusSpacing.xl),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      final items = snapshot.data ?? const <AnimeTitle>[];
      if (items.isEmpty) {
        return const NexusMessage(
          compact: true,
          icon: Icons.travel_explore_rounded,
          title: 'Sin animes similares',
          detail: 'No hay otros títulos con un nombre parecido en YomaTV.',
        );
      }
      final text = Theme.of(context).textTheme;
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: widget.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Títulos de YomaTV con un nombre parecido.',
              style: text.bodySmall,
            ),
            for (final anime in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(
                  width: 44,
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(NexusRadii.xs),
                      child: NexusAnimeImage(anime.cover, width: 160),
                    ),
                  ),
                ),
                title: Text(
                  anime.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    anime.category,
                    anime.year,
                  ].where((v) => v.isNotEmpty).join(' · '),
                ),
                onTap: () => widget.open(anime.slug),
              ),
          ],
        ),
      );
    },
  );
}

class _InfoRow extends StatelessWidget {
  final String label, value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NexusSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(label, style: text.bodySmall)),
          Expanded(child: Text(value, style: text.bodyMedium)),
        ],
      ),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Semantics(
      label: 'Cargando ficha',
      child: ListView(
        padding: const EdgeInsets.all(NexusSpacing.xl),
        children: const [
          NexusSkeleton(height: 180, radius: NexusRadii.md),
          SizedBox(height: NexusSpacing.lg),
          NexusSkeleton(width: 220, height: 24),
          SizedBox(height: NexusSpacing.sm),
          NexusSkeleton(width: 160, height: 16),
          SizedBox(height: NexusSpacing.xl),
          NexusSkeleton(height: 48, radius: NexusRadii.pill),
        ],
      ),
    ),
  );
}
