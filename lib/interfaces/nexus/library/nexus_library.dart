import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../features/anime/data/anime_controller.dart';
import '../../../features/anime/models/anime_models.dart';
import '../../../models/library_entry.dart';
import '../../../providers/chapter_read_provider.dart';
import '../../../providers/favorites_provider.dart';
import '../../../providers/library_provider.dart';
import '../../../screens/myanimelist_screen.dart';
import '../../../services/manga_library_metadata.dart';
import '../../../services/myanimelist_service.dart';
import '../../../utils/title_sanitizer.dart';
import '../../interface_preferences.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';
import '../manga/nexus_manga_home.dart' show nexusIsAdult;
import '../nexus_routes.dart';
import '../nexus_shell.dart';

/// Envío a MyAnimeList de una obra, para el indicador de cada tarjeta.
enum NexusSyncBadge { none, synced, pending, error }

/// Orden de la biblioteca.
enum NexusLibrarySort {
  title('Título A–Z'),
  recent('Leído o visto recientemente'),
  progress('Progreso');

  final String label;
  const NexusLibrarySort(this.label);
}

/// Una obra de la biblioteca, igual para anime y manga.
class NexusLibraryItem {
  final String key, title;
  final String? cover;
  final bool favorite;

  /// Estado («watching», «reading», «plan_to_read»…), si se conoce.
  final String? status;
  final double? progress;
  final String? progressLabel;
  final int recent;
  final NexusSyncBadge sync;
  final bool downloaded;

  const NexusLibraryItem({
    required this.key,
    required this.title,
    this.cover,
    this.favorite = false,
    this.status,
    this.progress,
    this.progressLabel,
    this.recent = 0,
    this.sync = NexusSyncBadge.none,
    this.downloaded = false,
  });
}

/// Filtro por estado con su etiqueta. [statuses] vacío = todos.
class NexusLibraryFilter {
  final String id, label;
  final bool Function(NexusLibraryItem item) test;
  const NexusLibraryFilter(this.id, this.label, this.test);
}

/// Filtra, busca y ordena; separado de la vista para probarlo sin widgets.
List<NexusLibraryItem> nexusLibraryView(
  List<NexusLibraryItem> items, {
  String query = '',
  NexusLibraryFilter? filter,
  NexusLibrarySort sort = NexusLibrarySort.title,
}) {
  final needle = query.trim().toLowerCase();
  final result = items
      .where(
        (item) =>
            (filter == null || filter.test(item)) &&
            (needle.isEmpty ||
                TitleSanitizer.clean(
                  item.title,
                ).toLowerCase().contains(needle)),
      )
      .toList();
  String title(NexusLibraryItem item) =>
      TitleSanitizer.clean(item.title).toLowerCase();
  result.sort(
    (a, b) => switch (sort) {
      NexusLibrarySort.title => title(a).compareTo(title(b)),
      NexusLibrarySort.recent =>
        b.recent != a.recent
            ? b.recent.compareTo(a.recent)
            : title(a).compareTo(title(b)),
      NexusLibrarySort.progress =>
        (b.progress ?? -1) != (a.progress ?? -1)
            ? (b.progress ?? -1).compareTo(a.progress ?? -1)
            : title(a).compareTo(title(b)),
    },
  );
  return result;
}

/// Biblioteca de Nexus: «Mi anime» y «Mi manga», dos vistas independientes
/// sobre los mismos datos que Original (YomaTV y la biblioteca de YomaShi,
/// con los estados de MyAnimeList).
class NexusLibrary extends StatelessWidget {
  final NexusUniverse universe;
  const NexusLibrary({super.key, required this.universe});

  @override
  Widget build(BuildContext context) => universe == NexusUniverse.anime
      ? const _AnimeLibrary()
      : const _MangaLibrary();
}

// ─── Anime ──────────────────────────────────────────────────────────────

class _AnimeLibrary extends StatefulWidget {
  const _AnimeLibrary();

  @override
  State<_AnimeLibrary> createState() => _AnimeLibraryState();
}

class _AnimeLibraryState extends State<_AnimeLibrary> {
  Map<String, NexusSyncBadge> _sync = const {};
  String? _syncFor;

  /// Envíos a MAL de cada anime: vinculado y al día, pendiente o con error.
  Future<void> _loadSync(AnimeController app, List<String> slugs) async {
    final key = '${slugs.join('|')}:${app.malError}';
    if (key == _syncFor) return;
    _syncFor = key;
    final result = <String, NexusSyncBadge>{};
    try {
      for (final slug in slugs) {
        if (await app.mal.linkOf(slug) == null) continue;
        final pending = await app.mal.hasPending(slug);
        result[slug] = !pending
            ? NexusSyncBadge.synced
            : app.malError != null
            ? NexusSyncBadge.error
            : NexusSyncBadge.pending;
      }
    } catch (_) {
      // Sin acceso a MAL no se dibuja indicador: no se sabe el estado.
      return;
    }
    if (mounted && key == _syncFor) setState(() => _sync = result);
  }

  static const _filters = [
    NexusLibraryFilter('all', 'Todo', _all),
    NexusLibraryFilter('watching', 'Viendo', _watching),
    NexusLibraryFilter('planned', 'Pendientes', _planned),
    NexusLibraryFilter('completed', 'Completados', _completed),
    NexusLibraryFilter('paused', 'En pausa', _paused),
    NexusLibraryFilter('dropped', 'Abandonados', _dropped),
    NexusLibraryFilter('favorites', 'Favoritos', _favorites),
  ];
  static bool _all(NexusLibraryItem _) => true;
  static bool _watching(NexusLibraryItem i) => i.status == 'watching';
  static bool _planned(NexusLibraryItem i) => i.status == 'planned';
  static bool _completed(NexusLibraryItem i) => i.status == 'completed';
  static bool _paused(NexusLibraryItem i) => i.status == 'paused';
  static bool _dropped(NexusLibraryItem i) => i.status == 'dropped';
  static bool _favorites(NexusLibraryItem i) => i.favorite;

  @override
  Widget build(BuildContext context) {
    final app = NexusShellScope.of(context).anime;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final watched = <String, int>{};
        final recent = <String, int>{};
        for (final row in app.positions.values) {
          final slug = '${row['slug']}';
          if (row['watched'] == true) watched[slug] = (watched[slug] ?? 0) + 1;
          final at = animeInt(row['updatedAt']);
          if (at > (recent[slug] ?? 0)) recent[slug] = at;
        }
        final items = [
          for (final row in app.saved.values)
            if (row['saved'] == true || row['favorite'] == true)
              () {
                final anime = AnimeTitle.fromJson(animeMap(row['anime']));
                final seen = watched[anime.slug] ?? 0;
                return NexusLibraryItem(
                  key: anime.slug,
                  title: anime.title,
                  cover: anime.cover,
                  favorite: row['favorite'] == true,
                  status: '${row['status'] ?? 'planned'}',
                  progress: anime.episodes > 0 ? seen / anime.episodes : null,
                  progressLabel: anime.episodes > 0
                      ? '$seen de ${anime.episodes} episodios'
                      : seen > 0
                      ? '$seen episodios vistos'
                      : null,
                  recent: recent[anime.slug] ?? 0,
                  sync: _sync[anime.slug] ?? NexusSyncBadge.none,
                );
              }(),
        ];
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_loadSync(app, [for (final i in items) i.key])),
        );
        return _NexusLibraryView(
          title: 'Mi anime',
          storageKey: 'anime',
          items: items,
          filters: _filters,
          animeCovers: true,
          emptyDetail:
              'Guarda títulos desde Inicio o Explorar para tenerlos aquí.',
          onOpen: (item) => NexusAnimeRoutes.of(context).detail(item.key),
          onEdit: (item) => _edit(context, app, item.key),
          footer: app.malStatus,
        );
      },
    );
  }

  /// Estado, puntuación, favorito y notas sin salir de la biblioteca. Son
  /// los mismos campos que la biblioteca de YomaTV.
  Future<void> _edit(
    BuildContext context,
    AnimeController app,
    String slug,
  ) async {
    final row = app.saved[slug];
    if (row == null) return;
    final anime = AnimeTitle.fromJson(animeMap(row['anime']));
    var status = '${row['status'] ?? 'planned'}';
    var score = animeInt(row['score']).clamp(0, 10).toDouble();
    var favorite = row['favorite'] == true;
    final notes = TextEditingController(text: '${row['notes'] ?? ''}');
    const labels = {
      'planned': 'Pendiente',
      'watching': 'Viendo',
      'completed': 'Completado',
      'paused': 'En pausa',
      'dropped': 'Abandonado',
    };
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, set) => Padding(
          padding: EdgeInsets.fromLTRB(
            NexusSpacing.xl,
            0,
            NexusSpacing.xl,
            NexusSpacing.xl + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  anime.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(sheet).textTheme.titleLarge,
                ),
                const SizedBox(height: NexusSpacing.lg),
                Text('Estado', style: Theme.of(sheet).textTheme.labelLarge),
                const SizedBox(height: NexusSpacing.sm),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final value in ['planned', 'watching'])
                      ChoiceChip(
                        label: Text(labels[value]!),
                        selected: status == value,
                        onSelected: (_) => set(() => status = value),
                      ),
                    // Un estado anterior se conserva hasta elegir otro, como
                    // en YomaTV; ya no se ofrece.
                    if (status != 'planned' && status != 'watching')
                      ChoiceChip(
                        label: Text(labels[status] ?? status),
                        selected: true,
                        onSelected: (_) {},
                      ),
                  ],
                ),
                const SizedBox(height: NexusSpacing.lg),
                Text(
                  score == 0
                      ? 'Sin puntuación'
                      : 'Puntuación: ${score.toInt()}',
                  style: Theme.of(sheet).textTheme.labelLarge,
                ),
                Slider(
                  value: score,
                  max: 10,
                  divisions: 10,
                  label: score == 0 ? 'Sin puntuación' : '${score.toInt()}',
                  onChanged: (v) => set(() => score = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Favorito'),
                  value: favorite,
                  onChanged: (v) => set(() => favorite = v),
                ),
                TextField(
                  controller: notes,
                  maxLines: 3,
                  maxLength: 4000,
                  decoration: const InputDecoration(labelText: 'Notas'),
                ),
                const SizedBox(height: NexusSpacing.sm),
                Text(
                  'Se guarda en Yoma y en tu cuenta. MyAnimeList recibe los '
                  'episodios que ves, no esta puntuación.',
                  style: Theme.of(sheet).textTheme.bodySmall,
                ),
                const SizedBox(height: NexusSpacing.lg),
                FilledButton(
                  onPressed: () => Navigator.pop(sheet, 'save'),
                  child: const Text('Guardar'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(sheet, 'remove'),
                  child: const Text('Quitar de la biblioteca'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final text = notes.text;
    notes.dispose();
    if (action == 'save') {
      await app.updateLibrary(
        anime,
        status: status,
        score: score.toInt(),
        favorite: favorite,
        notes: text,
      );
    } else if (action == 'remove') {
      await app.updateLibrary(anime, savedValue: false, favorite: false);
    }
  }
}

// ─── Manga ──────────────────────────────────────────────────────────────

class _MangaLibrary extends StatefulWidget {
  const _MangaLibrary();

  @override
  State<_MangaLibrary> createState() => _MangaLibraryState();
}

class _MangaLibraryState extends State<_MangaLibrary>
    with WidgetsBindingObserver {
  MangaLibraryMetadata _metadata = const MangaLibraryMetadata();
  bool _adult = false;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MyAnimeListService.shared.changes.addListener(_reload);
    MyAnimeListService.shared.client.sessionChanges.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    MyAnimeListService.shared.changes.removeListener(_reload);
    MyAnimeListService.shared.client.sessionChanges.removeListener(_reload);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  void _reload() => unawaited(_load());

  Future<void> _load() async {
    final gen = ++_generation;
    try {
      final value = await MangaLibraryMetadata.load();
      if (mounted && gen == _generation) {
        setState(() {
          _metadata = value;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted && gen == _generation) {
        setState(
          () => _error =
              'No se pudo consultar MyAnimeList ni las novedades. Desliza '
              'hacia abajo para reintentar.',
        );
      }
    }
  }

  static bool _all(NexusLibraryItem _) => true;
  // Sin estado de MAL, haber empezado a leer cuenta como «Leyendo», igual
  // que en la biblioteca de YomaShi.
  static bool _reading(NexusLibraryItem i) =>
      i.status == 'reading' || (i.status == null && i.recent > 0);
  static bool _plan(NexusLibraryItem i) => i.status == 'plan_to_read';
  static bool _completed(NexusLibraryItem i) => i.status == 'completed';
  static bool _onHold(NexusLibraryItem i) => i.status == 'on_hold';
  static bool _dropped(NexusLibraryItem i) => i.status == 'dropped';
  static bool _favorites(NexusLibraryItem i) => i.favorite;
  static bool _downloaded(NexusLibraryItem i) => i.downloaded;

  static const _filters = [
    NexusLibraryFilter('all', 'Todo', _all),
    NexusLibraryFilter('reading', 'Leyendo', _reading),
    NexusLibraryFilter('plan_to_read', 'Pendientes', _plan),
    NexusLibraryFilter('completed', 'Completados', _completed),
    NexusLibraryFilter('on_hold', 'En pausa', _onHold),
    NexusLibraryFilter('dropped', 'Abandonados', _dropped),
    NexusLibraryFilter('favorites', 'Favoritos', _favorites),
    NexusLibraryFilter('downloaded', 'Descargados', _downloaded),
  ];

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final favorites = context.watch<FavoritesProvider>();
    final read = context.watch<ChapterReadProvider>();
    final entries = LibraryEntry.combine(
      local: library.mangas,
      favorites: favorites.entries,
      progress: library.getRecentProgress(),
      sourceLinks: _metadata.links,
    ).where((entry) => nexusIsAdult(entry) == _adult).toList();
    final byKey = {for (final entry in entries) entry.key: entry};
    final items = [
      for (final entry in entries)
        () {
          final local = entry.local;
          final readCount =
              local?.chapters
                  .where(
                    (c) =>
                        read.isRead(c.sourceUrl ?? c.path) ||
                        read.isRead(c.path),
                  )
                  .length ??
              0;
          final total = local?.chapters.length ?? 0;
          final progress = entry.progress;
          return NexusLibraryItem(
            key: entry.key,
            title: entry.title,
            cover: entry.cover,
            favorite: entry.favorite != null,
            status: _metadata.statuses[entry.key],
            progress: total > 0 ? readCount / total : null,
            progressLabel: total > 0
                ? '$readCount de $total capítulos'
                : progress != null
                ? '${TitleSanitizer.chapterLabel(progress.chapterTitle)} · '
                      'Pág. ${progress.pageIndex + 1}'
                : null,
            recent: progress?.updatedAt ?? 0,
            sync: switch (_metadata.sync[entry.key]) {
              MangaSyncState.synced => NexusSyncBadge.synced,
              MangaSyncState.pending => NexusSyncBadge.pending,
              MangaSyncState.error => NexusSyncBadge.error,
              null => NexusSyncBadge.none,
            },
            downloaded: entry.downloaded,
          );
        }(),
    ];
    return _NexusLibraryView(
      title: _adult ? 'Mi manga · +18' : 'Mi manga',
      storageKey: 'manga',
      items: items,
      filters: _filters,
      animeCovers: false,
      onRefresh: () async {
        await library.rescan();
        await _load();
      },
      emptyDetail: _adult
          ? 'No hay galerías +18 guardadas. Guárdalas desde +18 Hitomi.la.'
          : 'Guarda mangas con el corazón o léelos para tenerlos aquí.',
      extraFilter: FilterChip(
        label: const Text('+18'),
        selected: _adult,
        tooltip: 'Estantería +18 (Hitomi.la), aparte del resto',
        onSelected: (value) => setState(() => _adult = value),
      ),
      onOpen: (item) {
        final entry = byKey[item.key];
        if (entry != null) unawaited(NexusMangaRoutes.open(context, entry));
      },
      onEdit: (item) {
        final entry = byKey[item.key];
        if (entry != null) unawaited(_actions(context, entry, favorites));
      },
      footer: _error,
    );
  }

  /// Acciones rápidas de una obra sin salir de la biblioteca.
  Future<void> _actions(
    BuildContext context,
    LibraryEntry entry,
    FavoritesProvider favorites,
  ) async {
    final local = entry.local;
    final status = _metadata.statuses[entry.key];
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NexusSpacing.xl,
                0,
                NexusSpacing.xl,
                NexusSpacing.sm,
              ),
              child: Text(
                TitleSanitizer.clean(entry.title),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
            ),
            if (status != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: NexusSpacing.xl,
                ),
                child: Text(
                  'En MyAnimeList: ${MyAnimeListScreen.statesLabel(status)}',
                  style: Theme.of(sheet).textTheme.bodySmall,
                ),
              ),
            if (entry.progress != null)
              ListTile(
                leading: const Icon(Icons.menu_book_rounded),
                title: const Text('Continuar leyendo'),
                onTap: () => Navigator.pop(sheet, 'resume'),
              ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('Ver ficha y capítulos'),
              onTap: () => Navigator.pop(sheet, 'open'),
            ),
            ListTile(
              leading: Icon(
                entry.favorite != null
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
              ),
              title: Text(
                entry.favorite != null
                    ? 'Quitar de favoritos'
                    : 'Añadir a favoritos',
              ),
              onTap: () => Navigator.pop(sheet, 'favorite'),
            ),
            // El estado y los capítulos leídos en MAL se cambian con la
            // misma ventana que en Original (MAL no guarda aquí puntuación
            // de manga: la integración de Yoma solo envía estado y capítulos).
            if (local != null)
              ListTile(
                leading: const Icon(Icons.sync_alt_rounded),
                title: const Text('Estado en MyAnimeList'),
                subtitle: const Text('Vincular, estado y capítulos leídos'),
                onTap: () => Navigator.pop(sheet, 'mal'),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'resume':
        await NexusMangaRoutes.open(context, entry, resume: true);
      case 'open':
        if (local != null) {
          await NexusMangaRoutes.open(context, entry);
        } else {
          NexusMangaRoutes.detail(context, entry.key);
        }
      case 'favorite':
        await (entry.favorite != null
            ? favorites.removeMany(entry.favoriteKeys)
            : favorites.toggle(
                key: entry.key,
                title: entry.title,
                coverPath: entry.cover,
              ));
      case 'mal':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MyAnimeListScreen(manga: local),
          ),
        );
        _reload();
    }
  }
}

// ─── Vista común ────────────────────────────────────────────────────────

class _NexusLibraryView extends StatefulWidget {
  final String title, storageKey, emptyDetail;
  final List<NexusLibraryItem> items;
  final List<NexusLibraryFilter> filters;
  final bool animeCovers;
  final ValueChanged<NexusLibraryItem> onOpen, onEdit;
  final Future<void> Function()? onRefresh;
  final Widget? extraFilter;
  final String? footer;
  const _NexusLibraryView({
    required this.title,
    required this.storageKey,
    required this.items,
    required this.filters,
    required this.animeCovers,
    required this.emptyDetail,
    required this.onOpen,
    required this.onEdit,
    this.onRefresh,
    this.extraFilter,
    this.footer,
  });

  @override
  State<_NexusLibraryView> createState() => _NexusLibraryViewState();
}

class _NexusLibraryViewState extends State<_NexusLibraryView> {
  final _search = TextEditingController();
  String _filter = 'all';
  NexusLibrarySort _sort = NexusLibrarySort.recent;
  bool _grid = true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    final gutter = NexusSpacing.gutter(width);
    final counts = {
      for (final f in widget.filters) f.id: widget.items.where(f.test).length,
    };
    // Los estados sin obras no se ofrecen (salvo los básicos).
    final filters = widget.filters
        .where(
          (f) => (counts[f.id] ?? 0) > 0 || f.id == 'all' || f.id == _filter,
        )
        .toList();
    final filter = widget.filters.firstWhere(
      (f) => f.id == _filter,
      orElse: () => widget.filters.first,
    );
    final visible = nexusLibraryView(
      widget.items,
      query: _search.text,
      filter: filter,
      sort: _sort,
    );
    final header = SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.lg, gutter, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.headlineMedium,
                  ),
                ),
                PopupMenuButton<NexusLibrarySort>(
                  tooltip: 'Ordenar',
                  icon: const Icon(Icons.sort_rounded),
                  initialValue: _sort,
                  onSelected: (value) => setState(() => _sort = value),
                  itemBuilder: (_) => [
                    for (final value in NexusLibrarySort.values)
                      CheckedPopupMenuItem(
                        value: value,
                        checked: value == _sort,
                        child: Text(value.label),
                      ),
                  ],
                ),
                IconButton(
                  tooltip: _grid ? 'Ver como lista' : 'Ver como cuadrícula',
                  onPressed: () => setState(() => _grid = !_grid),
                  icon: Icon(
                    _grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                  ),
                ),
              ],
            ),
            Text(
              '${widget.items.length} '
              '${widget.items.length == 1 ? 'obra' : 'obras'}',
              style: text.bodySmall,
            ),
            const SizedBox(height: NexusSpacing.md),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar en ${widget.title.toLowerCase()}',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Borrar búsqueda',
                        onPressed: () => setState(_search.clear),
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: NexusSpacing.sm),
          ],
        ),
      ),
    );
    final chips = SliverToBoxAdapter(
      child: SizedBox(
        height: 48 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5),
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: gutter),
          children: [
            for (final f in filters)
              Padding(
                padding: const EdgeInsets.only(right: NexusSpacing.sm),
                child: Center(
                  child: ChoiceChip(
                    label: Text('${f.label} · ${counts[f.id] ?? 0}'),
                    selected: _filter == f.id,
                    onSelected: (_) => setState(() => _filter = f.id),
                  ),
                ),
              ),
            if (widget.extraFilter != null) Center(child: widget.extraFilter),
          ],
        ),
      ),
    );
    final Widget body;
    if (visible.isEmpty) {
      final empty = widget.items.isEmpty;
      body = SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: NexusMessage(
            icon: empty
                ? Icons.collections_bookmark_outlined
                : Icons.search_off,
            title: empty ? 'Tu biblioteca está vacía' : 'Sin resultados',
            detail: empty
                ? widget.emptyDetail
                : 'Ninguna obra coincide con la búsqueda o el filtro.',
            actionLabel: empty ? 'Explorar' : 'Quitar filtros',
            onAction: empty
                ? () => NexusShellScope.of(context).selectTab(NexusTab.explore)
                : () => setState(() {
                    _filter = 'all';
                    _search.clear();
                  }),
          ),
        ),
      );
    } else if (_grid) {
      body = SliverPadding(
        padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.md, gutter, 0),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 150,
            mainAxisSpacing: NexusSpacing.lg,
            crossAxisSpacing: NexusSpacing.md,
            childAspectRatio:
                .52 / MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4),
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => _GridTile(
              item: visible[i],
              animeCovers: widget.animeCovers,
              onOpen: widget.onOpen,
              onEdit: widget.onEdit,
            ),
            childCount: visible.length,
          ),
        ),
      );
    } else {
      body = SliverList.builder(
        itemCount: visible.length,
        itemBuilder: (context, i) => _ListTile(
          item: visible[i],
          animeCovers: widget.animeCovers,
          gutter: gutter,
          onOpen: widget.onOpen,
          onEdit: widget.onEdit,
        ),
      );
    }
    final scroll = CustomScrollView(
      key: PageStorageKey('nexus-library-${widget.storageKey}'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        header,
        chips,
        body,
        if (widget.footer != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.lg, gutter, 0),
              child: Text(
                widget.footer!,
                style: text.bodySmall?.copyWith(
                  color: scope.palette.textSecondary,
                ),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: NexusSpacing.section)),
      ],
    );
    return widget.onRefresh == null
        ? scroll
        : RefreshIndicator(onRefresh: widget.onRefresh!, child: scroll);
  }
}

class _SyncIcon extends StatelessWidget {
  final NexusSyncBadge sync;
  const _SyncIcon(this.sync);

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String label) = switch (sync) {
      NexusSyncBadge.synced => (
        Icons.cloud_done_rounded,
        NexusColors.synced,
        'Sincronizado con MyAnimeList',
      ),
      NexusSyncBadge.pending => (
        Icons.cloud_upload_rounded,
        NexusColors.manga,
        'Pendiente de enviar a MyAnimeList',
      ),
      NexusSyncBadge.error => (
        Icons.cloud_off_rounded,
        NexusColors.error,
        'Error al enviar a MyAnimeList',
      ),
      NexusSyncBadge.none => (Icons.cloud_outlined, Colors.transparent, ''),
    };
    if (sync == NexusSyncBadge.none) return const SizedBox.shrink();
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

Widget _cover(NexusLibraryItem item, bool anime, int size) => anime
    ? NexusAnimeImage(item.cover ?? '', width: size)
    : NexusMangaImage(item.cover, size: size);

class _GridTile extends StatelessWidget {
  final NexusLibraryItem item;
  final bool animeCovers;
  final ValueChanged<NexusLibraryItem> onOpen, onEdit;
  const _GridTile({
    required this.item,
    required this.animeCovers,
    required this.onOpen,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return NexusPressable(
      semanticLabel: [
        TitleSanitizer.clean(item.title),
        ?item.progressLabel,
        if (item.favorite) 'favorito',
      ].join(', '),
      onTap: () => onOpen(item),
      onLongPress: () => onEdit(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(NexusRadii.md),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _cover(item, animeCovers, 300),
                  if (item.progress != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: NexusProgressBar(value: item.progress!),
                    ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Material(
                      type: MaterialType.transparency,
                      child: IconButton(
                        tooltip: 'Estado y acciones',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withAlpha(140),
                          foregroundColor: Colors.white,
                        ),
                        iconSize: 18,
                        onPressed: () => onEdit(item),
                        icon: const Icon(Icons.more_horiz_rounded),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  TitleSanitizer.clean(item.title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelLarge,
                ),
              ),
              _SyncIcon(item.sync),
            ],
          ),
          if (item.progressLabel != null)
            Text(
              item.progressLabel!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _ListTile extends StatelessWidget {
  final NexusLibraryItem item;
  final bool animeCovers;
  final double gutter;
  final ValueChanged<NexusLibraryItem> onOpen, onEdit;
  const _ListTile({
    required this.item,
    required this.animeCovers,
    required this.gutter,
    required this.onOpen,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scope = NexusScope.of(context);
    return NexusPressable(
      radius: 0,
      semanticLabel: TitleSanitizer.clean(item.title),
      onTap: () => onOpen(item),
      onLongPress: () => onEdit(item),
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, 8, gutter - 8, 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(NexusRadii.sm),
              child: SizedBox(
                width: 52,
                height: 76,
                child: _cover(item, animeCovers, 160),
              ),
            ),
            const SizedBox(width: NexusSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          TitleSanitizer.clean(item.title),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall,
                        ),
                      ),
                      if (item.favorite)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.favorite_rounded,
                            size: 14,
                            color: scope.accent,
                            semanticLabel: 'Favorito',
                          ),
                        ),
                      const SizedBox(width: 4),
                      _SyncIcon(item.sync),
                    ],
                  ),
                  if (item.progressLabel != null)
                    Text(
                      item.progressLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                  if (item.progress != null) ...[
                    const SizedBox(height: 6),
                    NexusProgressBar(value: item.progress!),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Estado y acciones',
              onPressed: () => onEdit(item),
              icon: const Icon(Icons.more_vert_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
