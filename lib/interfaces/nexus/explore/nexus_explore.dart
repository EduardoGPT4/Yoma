import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../features/anime/data/anime_controller.dart';
import '../../../features/anime/data/local_anime_downloads.dart';
import '../../../models/manga_list_filters.dart';
import '../../../models/online_manga.dart';
import '../../../providers/favorites_provider.dart';
import '../../../providers/source_provider.dart';
import '../../../screens/sources_screen.dart';
import '../../../services/online_catalog_service.dart';
import '../../../utils/manga_filter_utils.dart';
import '../../../utils/network_errors.dart';
import '../../../utils/title_sanitizer.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';
import '../nexus_routes.dart';
import '../nexus_select.dart';
import '../nexus_shell.dart';
import 'nexus_search_history.dart';

/// Una obra en los resultados de Explorar, igual para anime y manga.
class NexusExploreItem {
  final String key, title;
  final String? cover, meta;
  final double? score;
  final bool saved;

  /// Las portadas de anime vienen de YomaTV; las de manga, de cada fuente.
  final bool anime;
  final VoidCallback onTap;
  const NexusExploreItem({
    required this.key,
    required this.title,
    required this.onTap,
    this.cover,
    this.meta,
    this.score,
    this.saved = false,
    this.anime = false,
  });
}

/// Explorar de anime: el catálogo de YomaTV con búsqueda, sugerencias,
/// historial y los filtros que admite el servidor (formato, temporada, año,
/// género y orden). Usa el mismo estado de búsqueda que Original.
class NexusAnimeExplore extends StatefulWidget {
  const NexusAnimeExplore({super.key});

  @override
  State<NexusAnimeExplore> createState() => _NexusAnimeExploreState();
}

class _NexusAnimeExploreState extends State<NexusAnimeExplore> {
  late final AnimeController _app = NexusShellScope.of(context).anime;
  late final _query = TextEditingController(text: _app.query);
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_app.catalog == null && !_app.searching) unawaited(_app.search());
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _search(String value, {bool now = false}) {
    _app.query = value.trim();
    _debounce?.cancel();
    if (now) {
      unawaited(_app.search());
    } else {
      _debounce = Timer(const Duration(milliseconds: 400), _app.search);
    }
  }

  void _apply(void Function() change) {
    change();
    unawaited(_app.search());
  }

  int get _filterCount =>
      [
        _app.category,
        _app.season,
        _app.year,
        _app.genre,
      ].where((v) => v.isNotEmpty).length +
      (_app.order != 'recent' ? 1 : 0);

  Future<void> _filters() async {
    final meta = _app.catalog ?? _app.front;
    final result = await showModalBottomSheet<_AnimeFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AnimeFilterSheet(
        initial: _AnimeFilters(
          category: _app.category,
          season: _app.season,
          year: _app.year,
          genre: _app.genre,
          order: _app.order,
          seasonal: _app.seasonal,
        ),
        categories: meta?.categories ?? const [],
        seasons: meta?.seasons ?? const [],
        years: meta?.years ?? const [],
        genres: meta?.genres ?? const [],
      ),
    );
    if (result == null) return;
    _apply(() {
      _app
        ..category = result.category
        ..season = result.season
        ..year = result.year
        ..genre = result.genre
        ..order = result.order
        ..seasonal = result.seasonal;
    });
  }

  @override
  Widget build(BuildContext context) => NexusSelect(
    listenable: _app,
    // El catálogo se amplía en el sitio: cuenta su longitud.
    select: () => (
      _app.front,
      _app.catalog,
      _app.catalogItems.length,
      _app.error,
      _app.loading,
      _app.searching,
      _app.loadingMore,
      (
        _app.query,
        _app.category,
        _app.season,
        _app.year,
        _app.genre,
        _app.order,
        _app.seasonal,
      ),
      nexusLibraryStamp(_app),
    ),
    builder: (context) {
      final app = _app;
      final routes = NexusAnimeRoutes.of(context);
      final chips = <Widget>[
        if (app.seasonal)
          _ActiveFilter(
            'Por temporadas',
            onRemove: () => _apply(() => app.seasonal = false),
          ),
        for (final (label, value, clear) in [
          ('Formato', app.category, () => app.category = ''),
          ('Temporada', app.season, () => app.season = ''),
          ('Año', app.year, () => app.year = ''),
          ('Género', app.genre, () => app.genre = ''),
        ])
          if (value.isNotEmpty)
            _ActiveFilter(
              value,
              semanticLabel: '$label: $value',
              onRemove: () => _apply(clear),
            ),
        if (app.order != 'recent')
          _ActiveFilter(
            _animeOrders[app.order] ?? app.order,
            onRemove: () => _apply(() => app.order = 'recent'),
          ),
      ];
      return NexusExploreFrame(
        history: NexusSearchHistory.anime,
        hint: 'Buscar anime',
        controller: _query,
        onChanged: _search,
        onSubmitted: (value) => _search(value, now: true),
        titles: [for (final a in app.catalogItems) a.title],
        filterCount: _filterCount,
        onFilters: _filters,
        activeFilters: chips,
        total: app.catalog?.total,
        loading: app.searching && app.catalogItems.isEmpty,
        refreshing: app.searching && app.catalogItems.isNotEmpty,
        loadingMore: app.loadingMore,
        hasMore: app.catalog != null && app.catalog!.page < app.catalog!.pages,
        onMore: app.more,
        error: app.catalogItems.isEmpty && app.error != null
            ? animeErrorText(app.error!)
            : null,
        onRetry: app.search,
        emptyTitle: 'No hay anime para esta búsqueda',
        items: [
          for (final anime in app.catalogItems)
            NexusExploreItem(
              key: anime.slug,
              title: anime.title,
              cover: anime.cover,
              score: anime.score,
              saved: app.isSaved(anime.slug),
              anime: true,
              meta: [
                if (anime.category.isNotEmpty) anime.category,
                if (anime.year.isNotEmpty) anime.year,
                if (anime.episodes > 0) '${anime.episodes} ep.',
              ].join(' · '),
              onTap: () => routes.detail(anime.slug),
            ),
        ],
        anime: true,
      );
    },
  );
}

const _animeOrders = {
  'recent': 'Recién añadidos',
  'updated': 'Última actualización',
  'title': 'Nombre A–Z',
  'title_desc': 'Nombre Z–A',
  'episodes': 'Más episodios',
};

class _AnimeFilters {
  final String category, season, year, genre, order;
  final bool seasonal;
  const _AnimeFilters({
    required this.category,
    required this.season,
    required this.year,
    required this.genre,
    required this.order,
    required this.seasonal,
  });

  _AnimeFilters copyWith({
    String? category,
    String? season,
    String? year,
    String? genre,
    String? order,
    bool? seasonal,
  }) => _AnimeFilters(
    category: category ?? this.category,
    season: season ?? this.season,
    year: year ?? this.year,
    genre: genre ?? this.genre,
    order: order ?? this.order,
    seasonal: seasonal ?? this.seasonal,
  );
}

class _AnimeFilterSheet extends StatefulWidget {
  final _AnimeFilters initial;
  final List<String> categories, seasons, years, genres;
  const _AnimeFilterSheet({
    required this.initial,
    required this.categories,
    required this.seasons,
    required this.years,
    required this.genres,
  });

  @override
  State<_AnimeFilterSheet> createState() => _AnimeFilterSheetState();
}

class _AnimeFilterSheetState extends State<_AnimeFilterSheet> {
  late var _value = widget.initial;

  @override
  Widget build(BuildContext context) => _FilterSheetFrame(
    title: 'Filtros de anime',
    onReset: () => setState(
      () => _value = const _AnimeFilters(
        category: '',
        season: '',
        year: '',
        genre: '',
        order: 'recent',
        seasonal: false,
      ),
    ),
    onApply: () => Navigator.pop(context, _value),
    children: [
      _ChoiceGroup(
        title: 'Vista',
        options: const {'': 'Catálogo', 'seasonal': 'Por temporadas'},
        value: _value.seasonal ? 'seasonal' : '',
        onChanged: (v) =>
            setState(() => _value = _value.copyWith(seasonal: v.isNotEmpty)),
      ),
      _ChoiceGroup(
        title: 'Orden',
        options: _animeOrders,
        value: _value.order,
        onChanged: (v) => setState(() => _value = _value.copyWith(order: v)),
      ),
      _ChoiceGroup.list(
        title: 'Formato',
        values: widget.categories,
        value: _value.category,
        onChanged: (v) => setState(() => _value = _value.copyWith(category: v)),
      ),
      _ChoiceGroup.list(
        title: 'Temporada',
        values: widget.seasons,
        value: _value.season,
        onChanged: (v) => setState(() => _value = _value.copyWith(season: v)),
      ),
      _ChoiceGroup.list(
        title: 'Año',
        values: widget.years,
        value: _value.year,
        onChanged: (v) => setState(() => _value = _value.copyWith(year: v)),
      ),
      _ChoiceGroup.list(
        title: 'Género',
        values: widget.genres,
        value: _value.genre,
        onChanged: (v) => setState(() => _value = _value.copyWith(genre: v)),
      ),
    ],
  );
}

/// Explorar de manga: busca en la fuente activa y pagina. Las fuentes solo
/// buscan por título, así que el estado, el tipo, el género y el orden se
/// aplican a lo ya cargado (se indica en los filtros).
class NexusMangaExplore extends StatefulWidget {
  const NexusMangaExplore({super.key});

  @override
  State<NexusMangaExplore> createState() => _NexusMangaExploreState();
}

class _NexusMangaExploreState extends State<NexusMangaExplore> {
  static const _pageSize = 24;
  final _query = TextEditingController();
  Timer? _debounce;
  final _items = <OnlineMangaSummary>[];
  int _page = 0, _generation = 0;
  bool _loading = false, _loadingMore = false, _hasMore = false;
  String? _error, _boundSource, _boundLanguages;
  var _filters = const NexusMangaFilters();

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  /// Vuelve a cargar si cambia la fuente o los idiomas de MangaDex.
  void _watchSource(SourceProvider source) {
    if (!source.isLoaded) return;
    final languages = source.mangaDexLanguages.join(',');
    if (source.activeId == _boundSource && languages == _boundLanguages) {
      return;
    }
    _boundSource = source.activeId;
    _boundLanguages = languages;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _load({bool more = false}) async {
    final source = _boundSource;
    if (source == null || (more && (_loadingMore || !_hasMore))) return;
    final generation = more ? _generation : ++_generation;
    final page = more ? _page + 1 : 1;
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
        _items.clear();
      }
    });
    try {
      final query = _query.text.trim();
      final result = await OnlineCatalogService.fetchCatalogPageForSource(
        source,
        page: page,
        postsPerPage: _pageSize,
        search: query.isEmpty ? null : query,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        final known = {for (final item in _items) item.url};
        _items.addAll(result.items.where((item) => known.add(item.url)));
        _page = page;
        _hasMore = result.hasNext && result.items.isNotEmpty;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = NetworkErrors.friendly(error));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = _loadingMore = false);
      }
    }
  }

  void _search(String _, {bool now = false}) {
    _debounce?.cancel();
    if (now) {
      unawaited(_load());
    } else {
      _debounce = Timer(const Duration(milliseconds: 450), () {
        if (mounted) unawaited(_load());
      });
    }
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<NexusMangaFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MangaFilterSheet(
        initial: _filters,
        types: nexusMangaValues(_items, (m) => m.type),
        genres: nexusMangaValues(_items, (m) => m.genres),
      ),
    );
    if (result != null) setState(() => _filters = result);
  }

  @override
  Widget build(BuildContext context) {
    final source = context.watch<SourceProvider>();
    final favorites = context.watch<FavoritesProvider>();
    _watchSource(source);
    final shown = nexusFilterManga(_items, _filters, favorites);
    final chips = <Widget>[
      if (_filters.status != null)
        _ActiveFilter(
          _mangaStatuses[_filters.status] ?? _filters.status!,
          onRemove: () =>
              setState(() => _filters = _filters.copyWith(clearStatus: true)),
        ),
      if (_filters.type != null)
        _ActiveFilter(
          _filters.type!,
          onRemove: () =>
              setState(() => _filters = _filters.copyWith(clearType: true)),
        ),
      if (_filters.genre != null)
        _ActiveFilter(
          _filters.genre!,
          onRemove: () =>
              setState(() => _filters = _filters.copyWith(clearGenre: true)),
        ),
      if (_filters.favoritesOnly)
        _ActiveFilter(
          'En mi biblioteca',
          onRemove: () => setState(
            () => _filters = _filters.copyWith(favoritesOnly: false),
          ),
        ),
      if (_filters.sort != MangaSortOption.catalog)
        _ActiveFilter(
          _mangaSorts[_filters.sort]!,
          onRemove: () => setState(
            () => _filters = _filters.copyWith(sort: MangaSortOption.catalog),
          ),
        ),
    ];
    return NexusExploreFrame(
      history: NexusSearchHistory.manga,
      hint: source.isLoaded
          ? 'Buscar en ${source.active.name}'
          : 'Buscar manga',
      controller: _query,
      onChanged: _search,
      onSubmitted: (value) => _search(value, now: true),
      titles: [for (final m in _items) m.title],
      filterCount: chips.length,
      onFilters: _openFilters,
      activeFilters: chips,
      leading: source.isLoaded
          ? ActionChip(
              avatar: Icon(source.active.icon, size: 16),
              label: Text(source.active.name),
              tooltip: 'Cambiar fuente',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SourcesScreen()),
              ),
            )
          : null,
      loading: _loading || !source.isLoaded,
      refreshing: false,
      loadingMore: _loadingMore,
      hasMore: _hasMore,
      onMore: () => _load(more: true),
      error: _error,
      onRetry: _load,
      emptyTitle: _items.isEmpty
          ? 'No hay manga para esta búsqueda'
          : 'Ningún resultado cargado cumple los filtros',
      items: [
        for (final manga in shown)
          NexusExploreItem(
            key: manga.url,
            title: TitleSanitizer.clean(manga.title),
            cover: manga.coverUrl,
            saved: favorites.isFavorite(manga.url),
            meta: [
              ?manga.type,
              if (manga.chapterCount != null) '${manga.chapterCount} cap.',
              if (manga.status case final status? when status.isNotEmpty)
                _mangaStatuses[MangaFilterUtils.normalizedStatus(status)] ??
                    status,
            ].join(' · '),
            onTap: () => NexusMangaRoutes.detail(context, manga.url),
          ),
      ],
      anime: false,
    );
  }
}

const _mangaStatuses = {'ongoing': 'En publicación', 'completed': 'Finalizado'};
const _mangaSorts = {
  MangaSortOption.catalog: 'Orden de la fuente',
  MangaSortOption.titleAsc: 'Título A–Z',
  MangaSortOption.titleDesc: 'Título Z–A',
  MangaSortOption.chaptersDesc: 'Más capítulos',
};

/// Filtros de Explorar manga. Se aplican a lo cargado de la fuente.
class NexusMangaFilters {
  final String? status, type, genre;
  final bool favoritesOnly;
  final MangaSortOption sort;
  const NexusMangaFilters({
    this.status,
    this.type,
    this.genre,
    this.favoritesOnly = false,
    this.sort = MangaSortOption.catalog,
  });

  NexusMangaFilters copyWith({
    String? status,
    bool clearStatus = false,
    String? type,
    bool clearType = false,
    String? genre,
    bool clearGenre = false,
    bool? favoritesOnly,
    MangaSortOption? sort,
  }) => NexusMangaFilters(
    status: clearStatus ? null : status ?? this.status,
    type: clearType ? null : type ?? this.type,
    genre: clearGenre ? null : genre ?? this.genre,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
    sort: sort ?? this.sort,
  );
}

/// Aplica [filters] con los mismos criterios que Original
/// ([MangaFilterUtils.filterOnlineMangas]) y, además, el género.
List<OnlineMangaSummary> nexusFilterManga(
  List<OnlineMangaSummary> items,
  NexusMangaFilters filters,
  FavoritesProvider favorites,
) {
  final genre = filters.genre?.toLowerCase();
  return MangaFilterUtils.filterOnlineMangas(
    items: genre == null
        ? items
        : [
            for (final item in items)
              if (item.genres.any((g) => g.toLowerCase() == genre)) item,
          ],
    filters: MangaListFilters(
      favoritesOnly: filters.favoritesOnly,
      status: filters.status,
      type: filters.type,
      sort: filters.sort,
    ),
    favorites: favorites,
  );
}

/// Valores distintos de [pick] en [items] (sin repetir mayúsculas), en
/// orden alfabético: los filtros solo ofrecen lo que hay.
List<String> nexusMangaValues(
  List<OnlineMangaSummary> items,
  Object? Function(OnlineMangaSummary) pick,
) {
  final values = <String, String>{};
  for (final item in items) {
    final value = pick(item);
    for (final text in value is List ? value : [value]) {
      if (text is String && text.trim().isNotEmpty) {
        values.putIfAbsent(text.trim().toLowerCase(), () => text.trim());
      }
    }
  }
  return values.values.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}

class _MangaFilterSheet extends StatefulWidget {
  final NexusMangaFilters initial;
  final List<String> types, genres;
  const _MangaFilterSheet({
    required this.initial,
    required this.types,
    required this.genres,
  });

  @override
  State<_MangaFilterSheet> createState() => _MangaFilterSheetState();
}

class _MangaFilterSheetState extends State<_MangaFilterSheet> {
  late var _value = widget.initial;

  @override
  Widget build(BuildContext context) => _FilterSheetFrame(
    title: 'Filtros de manga',
    note:
        'La fuente solo busca por título: estos filtros se aplican a los '
        'resultados cargados. Al bajar se cargan más.',
    onReset: () => setState(() => _value = const NexusMangaFilters()),
    onApply: () => Navigator.pop(context, _value),
    children: [
      _ChoiceGroup(
        title: 'Orden',
        options: {for (final e in _mangaSorts.entries) e.key.name: e.value},
        value: _value.sort.name,
        onChanged: (v) => setState(
          () =>
              _value = _value.copyWith(sort: MangaSortOption.values.byName(v)),
        ),
      ),
      _ChoiceGroup(
        title: 'Estado de publicación',
        options: {'': 'Todos', ..._mangaStatuses},
        value: _value.status ?? '',
        onChanged: (v) => setState(
          () => _value = _value.copyWith(status: v, clearStatus: v.isEmpty),
        ),
      ),
      _ChoiceGroup.list(
        title: 'Tipo',
        values: widget.types,
        value: _value.type ?? '',
        onChanged: (v) => setState(
          () => _value = _value.copyWith(type: v, clearType: v.isEmpty),
        ),
      ),
      _ChoiceGroup.list(
        title: 'Género',
        values: widget.genres,
        value: _value.genre ?? '',
        onChanged: (v) => setState(
          () => _value = _value.copyWith(genre: v, clearGenre: v.isEmpty),
        ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Solo los de mi biblioteca'),
        value: _value.favoritesOnly,
        onChanged: (v) =>
            setState(() => _value = _value.copyWith(favoritesOnly: v)),
      ),
    ],
  );
}

/// Marco común de Explorar: buscador con sugerencias e historial, filtros
/// activos, cambio cuadrícula/lista y resultados con carga progresiva.
class NexusExploreFrame extends StatefulWidget {
  final NexusSearchHistory history;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String> onChanged, onSubmitted;
  final List<String> titles;
  final int filterCount;
  final VoidCallback onFilters;
  final List<Widget> activeFilters;
  final Widget? leading;
  final int? total;
  final bool loading, refreshing, loadingMore, hasMore, anime;
  final Future<void> Function() onMore, onRetry;
  final String? error;
  final String emptyTitle;
  final List<NexusExploreItem> items;

  const NexusExploreFrame({
    super.key,
    required this.history,
    required this.hint,
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
    required this.titles,
    required this.filterCount,
    required this.onFilters,
    required this.activeFilters,
    this.leading,
    this.total,
    required this.loading,
    required this.refreshing,
    required this.loadingMore,
    required this.hasMore,
    required this.onMore,
    required this.error,
    required this.onRetry,
    required this.emptyTitle,
    required this.items,
    required this.anime,
  });

  /// Preferencia cuadrícula/lista, compartida por los dos universos.
  static final grid = ValueNotifier<bool>(true);

  @override
  State<NexusExploreFrame> createState() => _NexusExploreFrameState();
}

class _NexusExploreFrameState extends State<NexusExploreFrame> {
  final _focus = FocusNode();
  List<String> _history = const [];

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    unawaited(_loadHistory());
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final values = await widget.history.load();
    if (mounted) setState(() => _history = values);
  }

  Future<void> _remember(String query) async {
    final values = await widget.history.add(query);
    if (mounted) setState(() => _history = values);
  }

  void _pick(String value) {
    widget.controller.text = value;
    widget.controller.selection = TextSelection.collapsed(offset: value.length);
    _focus.unfocus();
    widget.onSubmitted(value);
    unawaited(_remember(value));
  }

  void _submit(String value) {
    widget.onSubmitted(value);
    unawaited(_remember(value));
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final gutter = NexusSpacing.gutter(width);
    final query = widget.controller.text;
    final suggesting = _focus.hasFocus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.md, gutter, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Borrar búsqueda',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              widget.controller.clear();
                              widget.onSubmitted('');
                              setState(() {});
                            },
                          ),
                  ),
                  onChanged: (value) {
                    widget.onChanged(value);
                    setState(() {});
                  },
                  onSubmitted: (value) {
                    _submit(value);
                    _focus.unfocus();
                  },
                ),
              ),
              const SizedBox(width: NexusSpacing.sm),
              IconButton.filledTonal(
                tooltip: widget.filterCount == 0
                    ? 'Filtros'
                    : 'Filtros: ${widget.filterCount} activos',
                onPressed: widget.onFilters,
                icon: Badge(
                  isLabelVisible: widget.filterCount > 0,
                  label: Text('${widget.filterCount}'),
                  child: const Icon(Icons.tune_rounded),
                ),
              ),
            ],
          ),
        ),
        if (widget.refreshing || (widget.loading && widget.items.isNotEmpty))
          const Padding(
            padding: EdgeInsets.only(top: NexusSpacing.sm),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        Expanded(
          child: suggesting
              ? _SuggestionPanel(
                  gutter: gutter,
                  query: query,
                  history: _history,
                  suggestions: nexusSuggestions(
                    query: query,
                    history: _history,
                    titles: widget.titles,
                  ),
                  onPick: _pick,
                  onRemove: (value) async {
                    final values = await widget.history.remove(value);
                    if (mounted) setState(() => _history = values);
                  },
                  onClear: () async {
                    final values = await widget.history.clear();
                    if (mounted) setState(() => _history = values);
                  },
                )
              : ValueListenableBuilder<bool>(
                  valueListenable: NexusExploreFrame.grid,
                  builder: (context, grid, _) =>
                      _results(context, gutter, grid),
                ),
        ),
      ],
    );
  }

  Widget _results(BuildContext context, double gutter, bool grid) {
    final text = Theme.of(context).textTheme;
    final header = Padding(
      padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.sm, gutter, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Wrap(
              spacing: NexusSpacing.sm,
              runSpacing: NexusSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ?widget.leading,
                ...widget.activeFilters,
                if (widget.total != null && widget.total! > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      '${widget.total} títulos',
                      style: text.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: grid ? 'Ver como lista' : 'Ver como cuadrícula',
            onPressed: () => NexusExploreFrame.grid.value = !grid,
            icon: Icon(
              grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
            ),
          ),
        ],
      ),
    );
    final Widget body;
    if (widget.loading && widget.items.isEmpty) {
      body = SliverPadding(
        padding: EdgeInsets.all(gutter),
        sliver: const SliverToBoxAdapter(child: _ResultsSkeleton()),
      );
    } else if (widget.error != null && widget.items.isEmpty) {
      body = SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: NexusMessage(
            icon: Icons.wifi_off_rounded,
            title: 'No se pudo buscar',
            detail: widget.error,
            actionLabel: 'Reintentar',
            onAction: () => unawaited(widget.onRetry()),
          ),
        ),
      );
    } else if (widget.items.isEmpty) {
      body = SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: NexusMessage(
            icon: Icons.search_off_rounded,
            title: widget.emptyTitle,
            detail: 'Prueba con otro título o quita algún filtro.',
          ),
        ),
      );
    } else if (grid) {
      body = SliverPadding(
        padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.md, gutter, 0),
        sliver: _CoverGrid(items: widget.items, anime: widget.anime),
      );
    } else {
      body = SliverPadding(
        padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.sm, gutter, 0),
        sliver: SliverList.separated(
          itemCount: widget.items.length,
          separatorBuilder: (_, _) => const SizedBox(height: NexusSpacing.sm),
          itemBuilder: (context, i) => _CoverListTile(item: widget.items[i]),
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.extentAfter < 600 &&
            widget.hasMore &&
            !widget.loadingMore &&
            widget.items.isNotEmpty) {
          unawaited(widget.onMore());
        }
        return false;
      },
      child: CustomScrollView(
        key: PageStorageKey('nexus-explore-${widget.anime}'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(child: header),
          body,
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(NexusSpacing.xl),
              child: widget.loadingMore
                  ? const Center(child: CircularProgressIndicator())
                  : widget.hasMore && widget.items.isNotEmpty
                  ? Center(
                      child: OutlinedButton(
                        onPressed: () => unawaited(widget.onMore()),
                        child: const Text('Cargar más'),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestionPanel extends StatelessWidget {
  final double gutter;
  final String query;
  final List<String> history, suggestions;
  final ValueChanged<String> onPick, onRemove;
  final VoidCallback onClear;
  const _SuggestionPanel({
    required this.gutter,
    required this.query,
    required this.history,
    required this.suggestions,
    required this.onPick,
    required this.onRemove,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final showHistory = query.trim().isEmpty;
    final values = showHistory ? history : suggestions;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(gutter, NexusSpacing.md, gutter, 0),
      children: [
        if (showHistory)
          Row(
            children: [
              Expanded(
                child: Text(
                  'BÚSQUEDAS RECIENTES',
                  style: text.labelSmall?.copyWith(
                    color: scope.palette.textSecondary,
                  ),
                ),
              ),
              if (history.isNotEmpty)
                TextButton(onPressed: onClear, child: const Text('Borrar')),
            ],
          ),
        if (values.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: NexusSpacing.lg),
            child: Text(
              showHistory
                  ? 'Aún no has buscado nada.'
                  : 'Pulsa buscar para ver los resultados.',
              style: text.bodyMedium?.copyWith(
                color: scope.palette.textSecondary,
              ),
            ),
          ),
        for (final value in values)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              history.contains(value)
                  ? Icons.history_rounded
                  : Icons.search_rounded,
              color: scope.palette.textSecondary,
            ),
            title: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => onPick(value),
            trailing: history.contains(value)
                ? IconButton(
                    tooltip: 'Quitar del historial',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => onRemove(value),
                  )
                : const Icon(Icons.north_west_rounded, size: 18),
          ),
      ],
    );
  }
}

class _ActiveFilter extends StatelessWidget {
  final String label;
  final String? semanticLabel;
  final VoidCallback onRemove;
  const _ActiveFilter(this.label, {required this.onRemove, this.semanticLabel});

  @override
  Widget build(BuildContext context) => InputChip(
    label: Text(label, overflow: TextOverflow.ellipsis),
    tooltip: semanticLabel,
    deleteButtonTooltipMessage: 'Quitar filtro',
    onDeleted: onRemove,
  );
}

class _CoverGrid extends StatelessWidget {
  final List<NexusExploreItem> items;
  final bool anime;
  const _CoverGrid({required this.items, required this.anime});

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = (width / 150).ceil().clamp(2, 8);
        const spacing = NexusSpacing.md;
        final tile = (width - spacing * (columns - 1)) / columns;
        return SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: NexusSpacing.lg,
            mainAxisExtent: tile * 1.5 + 58 * scale,
          ),
          itemCount: items.length,
          itemBuilder: (context, i) => NexusCoverTile(item: items[i]),
        );
      },
    );
  }
}

/// Portada vertical con título y datos, como las estanterías de Inicio.
class NexusCoverTile extends StatelessWidget {
  final NexusExploreItem item;
  const NexusCoverTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    return NexusPressable(
      semanticLabel: [item.title, ?item.meta].join('. '),
      onTap: item.onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(NexusRadii.sm),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _cover(item, 300),
                  if (item.score != null || item.saved)
                    Positioned(
                      top: NexusSpacing.xs,
                      right: NexusSpacing.xs,
                      child: _CoverBadge(item: item, accent: scope.accent),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.titleSmall?.copyWith(height: 1.15),
          ),
          if (item.meta != null && item.meta!.isNotEmpty)
            Text(
              item.meta!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall,
            ),
        ],
      ),
    );
  }
}

Widget _cover(NexusExploreItem item, int size) => item.anime
    ? NexusAnimeImage(item.cover ?? '', width: size)
    : NexusMangaImage(item.cover, size: size);

class _CoverBadge extends StatelessWidget {
  final NexusExploreItem item;
  final Color accent;
  const _CoverBadge({required this.item, required this.accent});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: NexusColors.scrim.withValues(alpha: .72),
      borderRadius: BorderRadius.circular(NexusRadii.pill),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (item.saved)
            Icon(
              Icons.bookmark_rounded,
              size: 14,
              color: accent,
              semanticLabel: 'En tu biblioteca',
            ),
          if (item.saved && item.score != null) const SizedBox(width: 4),
          if (item.score != null) ...[
            const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFFD27A)),
            const SizedBox(width: 2),
            Text(
              item.score!.toStringAsFixed(1),
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: Colors.white),
            ),
          ],
        ],
      ),
    ),
  );
}

class _CoverListTile extends StatelessWidget {
  final NexusExploreItem item;
  const _CoverListTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    return NexusPressable(
      semanticLabel: [item.title, ?item.meta].join('. '),
      onTap: item.onTap,
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: AspectRatio(
              aspectRatio: 2 / 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(NexusRadii.xs),
                child: _cover(item, 160),
              ),
            ),
          ),
          const SizedBox(width: NexusSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
                if (item.meta != null && item.meta!.isNotEmpty)
                  Text(
                    item.meta!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall,
                  ),
              ],
            ),
          ),
          if (item.score != null)
            Padding(
              padding: const EdgeInsets.only(left: NexusSpacing.sm),
              child: Text(
                '★ ${item.score!.toStringAsFixed(1)}',
                style: text.labelMedium,
              ),
            ),
          if (item.saved)
            Padding(
              padding: const EdgeInsets.only(left: NexusSpacing.sm),
              child: Icon(
                Icons.bookmark_rounded,
                size: 18,
                color: scope.accent,
                semanticLabel: 'En tu biblioteca',
              ),
            ),
        ],
      ),
    );
  }
}

class _ResultsSkeleton extends StatelessWidget {
  const _ResultsSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando resultados',
    child: Wrap(
      spacing: NexusSpacing.md,
      runSpacing: NexusSpacing.lg,
      children: List.generate(
        6,
        (_) =>
            const NexusSkeleton(width: 104, height: 156, radius: NexusRadii.sm),
      ),
    ),
  );
}

/// Hoja de filtros: título, grupos de opciones y Aplicar/Restablecer.
class _FilterSheetFrame extends StatelessWidget {
  final String title;
  final String? note;
  final VoidCallback onReset, onApply;
  final List<Widget> children;
  const _FilterSheetFrame({
    required this.title,
    required this.onReset,
    required this.onApply,
    required this.children,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .75,
      minChildSize: .4,
      maxChildSize: .95,
      builder: (context, scroll) => SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(
                  NexusSpacing.xl,
                  0,
                  NexusSpacing.xl,
                  NexusSpacing.lg,
                ),
                children: [
                  Text(title, style: text.titleLarge),
                  if (note != null) ...[
                    const SizedBox(height: NexusSpacing.sm),
                    Text(note!, style: text.bodySmall),
                  ],
                  const SizedBox(height: NexusSpacing.lg),
                  ...children,
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NexusSpacing.xl,
                NexusSpacing.sm,
                NexusSpacing.xl,
                NexusSpacing.lg,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onReset,
                      child: const Text('Restablecer'),
                    ),
                  ),
                  const SizedBox(width: NexusSpacing.md),
                  Expanded(
                    child: FilledButton(
                      onPressed: onApply,
                      child: const Text('Aplicar'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Un grupo de opciones excluyentes. Sin opciones no ocupa espacio.
class _ChoiceGroup extends StatelessWidget {
  final String title;
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;
  const _ChoiceGroup({
    required this.title,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  /// Opciones sacadas de una lista, con «Todos» delante.
  _ChoiceGroup.list({
    required this.title,
    required List<String> values,
    required this.value,
    required this.onChanged,
  }) : options = values.isEmpty
           ? const {}
           : {
               '': 'Todos',
               for (final v in {...values, ?_nonEmpty(value)}) v: v,
             };

  static String? _nonEmpty(String value) => value.isEmpty ? null : value;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: NexusSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: NexusSpacing.sm),
          Wrap(
            spacing: NexusSpacing.sm,
            runSpacing: NexusSpacing.xs,
            children: [
              for (final entry in options.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: entry.key == value,
                  onSelected: (_) => onChanged(entry.key),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
