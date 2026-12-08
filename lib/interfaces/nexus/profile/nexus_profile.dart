import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../features/anime/data/anime_controller.dart';
import '../../../features/anime/data/local_anime_downloads.dart';
import '../../../features/anime/models/anime_models.dart';
import '../../../models/ui_density.dart';
import '../../../providers/chapter_read_provider.dart';
import '../../../providers/density_provider.dart';
import '../../../providers/favorites_provider.dart';
import '../../../providers/library_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../screens/myanimelist_screen.dart';
import '../../../screens/profile_screen.dart';
import '../../../services/manga_library_metadata.dart';
import '../../../services/myanimelist_service.dart';
import '../../../utils/network_errors.dart';
import '../../../utils/time_format.dart';
import '../../../widgets/home_content_layout.dart';
import '../../../widgets/profile_avatar.dart';
import '../../interface_preferences.dart';
import '../../interface_style_picker.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';
import '../manga/nexus_manga_home.dart' show nexusIsAdult;
import '../nexus_routes.dart';
import '../nexus_shell.dart';
import '../../../models/library_entry.dart';

/// Actividad de un día: episodios tocados y obras leídas.
class NexusDayActivity {
  final DateTime day;
  final int anime, manga;
  const NexusDayActivity(this.day, this.anime, this.manga);
}

/// Últimos [days] días (el último es hoy) con lo que se vio y leyó en Yoma.
/// Sale de las marcas de tiempo guardadas: no estima nada.
List<NexusDayActivity> nexusActivity({
  required Iterable<int> animeTimes,
  required Iterable<int> mangaTimes,
  required DateTime now,
  int days = 7,
}) {
  final today = DateTime(now.year, now.month, now.day);
  int index(int millis) {
    final date = DateTime.fromMillisecondsSinceEpoch(millis);
    return today.difference(DateTime(date.year, date.month, date.day)).inDays;
  }

  final anime = List.filled(days, 0), manga = List.filled(days, 0);
  for (final t in animeTimes) {
    final i = index(t);
    if (i >= 0 && i < days) anime[days - 1 - i]++;
  }
  for (final t in mangaTimes) {
    final i = index(t);
    if (i >= 0 && i < days) manga[days - 1 - i]++;
  }
  return [
    for (var i = 0; i < days; i++)
      NexusDayActivity(
        today.subtract(Duration(days: days - 1 - i)),
        anime[i],
        manga[i],
      ),
  ];
}

/// Perfil de Nexus: MyAnimeList como protagonista, estadísticas reales,
/// sincronización y configuración por categorías. Es una pantalla neutra,
/// fuera de los universos.
class NexusProfile extends StatefulWidget {
  const NexusProfile({super.key});

  @override
  State<NexusProfile> createState() => _NexusProfileState();
}

class _NexusProfileState extends State<NexusProfile> {
  MangaLibraryMetadata _metadata = const MangaLibraryMetadata();
  bool _connected = false, _syncing = false;
  DateTime? _lastSync;

  @override
  void initState() {
    super.initState();
    MyAnimeListService.shared.changes.addListener(_reload);
    MyAnimeListService.shared.client.sessionChanges.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    MyAnimeListService.shared.changes.removeListener(_reload);
    MyAnimeListService.shared.client.sessionChanges.removeListener(_reload);
    super.dispose();
  }

  void _reload() => unawaited(_load());

  Future<void> _load() async {
    try {
      final auth = await MyAnimeListService.shared.client.credentials.load();
      final metadata = await MangaLibraryMetadata.load();
      if (!mounted) return;
      setState(() {
        _connected = auth?['connected'] == true;
        _metadata = metadata;
      });
    } catch (_) {
      // Sin credenciales legibles se muestra la sesión como no iniciada.
    }
  }

  /// Sincronización manual: envía lo pendiente de manga y anime y vuelve a
  /// leer las listas de MyAnimeList.
  Future<void> _syncNow(AnimeController anime) async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final messenger = ScaffoldMessenger.of(context);
    final profile = context.read<ProfileProvider>();
    String? failure;
    Future<void> step(Future<void> Function() work) async {
      try {
        await work();
      } catch (e) {
        failure ??= NetworkErrors.friendly(e);
      }
    }

    await step(() => MyAnimeListService.shared.flush(force: true));
    await step(profile.refreshMyAnimeList);
    await step(anime.syncMal);
    await step(() => anime.syncAccount(force: true));
    await step(() => anime.loadMalShelf(force: true));
    await _load();
    if (!mounted) return;
    setState(() {
      _syncing = false;
      if (failure == null) _lastSync = DateTime.now();
    });
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          failure == null
              ? 'Sincronizado con MyAnimeList.'
              : 'No se pudo sincronizar todo. $failure',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final anime = NexusShellScope.of(context).anime;
    return ListenableBuilder(
      listenable: anime,
      builder: (context, _) => _content(context, anime),
    );
  }

  Widget _content(BuildContext context, AnimeController anime) {
    final profile = context.watch<ProfileProvider>();
    final library = context.watch<LibraryProvider>();
    final favorites = context.watch<FavoritesProvider>();
    final reads = context.watch<ChapterReadProvider>();
    final width = MediaQuery.sizeOf(context).width;
    final gutter = NexusSpacing.gutter(width);
    final routes = NexusAnimeRoutes.of(context);

    // Anime: lo reproducido o marcado en el teléfono (lo que solo vino de
    // MAL no se vio aquí y no cuenta para el tiempo).
    final positions = anime.positions.values;
    final watched = positions.where((p) => p['watched'] == true).length;
    var watchedMs = 0;
    for (final p in positions) {
      if (p['source'] == 'mal') continue;
      watchedMs += p['watched'] == true
          ? animeInt(p['durationMs'])
          : animeInt(p['positionMs']);
    }
    final animeSaved = anime.saved.values
        .where((r) => r['saved'] == true || r['favorite'] == true)
        .toList();
    final animeWatching = animeSaved
        .where((r) => r['status'] == 'watching')
        .length;
    final entries = LibraryEntry.combine(
      local: library.mangas,
      favorites: favorites.entries,
      progress: library.getRecentProgress(),
      sourceLinks: _metadata.links,
    ).where((e) => !nexusIsAdult(e)).toList();
    final mangaReading = entries.where((e) => e.progress != null).length;
    final pending = _metadata.sync.values
        .where((s) => s == MangaSyncState.pending)
        .length;
    final errors = _metadata.sync.values
        .where((s) => s == MangaSyncState.error)
        .length;
    final activity = nexusActivity(
      animeTimes: positions
          .where((p) => p['source'] != 'mal')
          .map((p) => animeInt(p['updatedAt'])),
      mangaTimes: library.getRecentProgress().map((p) => p.updatedAt),
      now: DateTime.now(),
    );

    return CustomScrollView(
      key: const PageStorageKey('nexus-profile'),
      slivers: [
        SliverSafeArea(
          bottom: false,
          sliver: SliverPadding(
            padding: EdgeInsets.fromLTRB(
              gutter,
              NexusSpacing.lg,
              gutter,
              NexusSpacing.section,
            ),
            sliver: SliverList.list(
              children: [
                _AccountCard(
                  profile: profile,
                  connected: _connected,
                  onManage: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          MyAnimeListScreen(autoConnect: !_connected),
                    ),
                  ),
                ),
                const SizedBox(height: NexusSpacing.xl),
                const NexusSectionHeader(
                  title: 'Estadísticas',
                  overline: 'En este teléfono',
                ),
                const SizedBox(height: NexusSpacing.md),
                _StatsGrid(
                  stats: [
                    _Stat('Episodios vistos', '$watched', NexusColors.anime),
                    _Stat(
                      'Tiempo viendo anime',
                      _duration(watchedMs),
                      NexusColors.anime,
                    ),
                    _Stat(
                      'Anime en biblioteca',
                      '${animeSaved.length}',
                      NexusColors.anime,
                      detail: '$animeWatching viendo',
                    ),
                    _Stat(
                      'Capítulos leídos',
                      '${reads.totalReadChapters}',
                      NexusColors.manga,
                    ),
                    _Stat(
                      'Manga en biblioteca',
                      '${entries.length}',
                      NexusColors.manga,
                      detail: '$mangaReading empezados',
                    ),
                    if (_connected)
                      _Stat(
                        'Viendo en MAL',
                        '${anime.malWatching.length}',
                        NexusColors.myAnimeList,
                        detail: '${anime.malPlanned.length} por ver',
                      ),
                  ],
                ),
                const SizedBox(height: NexusSpacing.lg),
                _ActivityChart(days: activity),
                const SizedBox(height: NexusSpacing.xl),
                const NexusSectionHeader(
                  title: 'Sincronización',
                  overline: 'MyAnimeList',
                ),
                const SizedBox(height: NexusSpacing.sm),
                _SyncPanel(
                  connected: _connected,
                  syncing: _syncing,
                  pending: pending,
                  errors: errors,
                  animeStatus: anime.malStatus,
                  listUpdated: anime.malShelfSavedAt,
                  lastSync: _lastSync,
                  onSync: () => unawaited(_syncNow(anime)),
                  onAnimeConflicts: routes.myAnimeList,
                  onMangaPending: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MyAnimeListScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: NexusSpacing.xl),
                const NexusSectionHeader(title: 'Configuración'),
                const SizedBox(height: NexusSpacing.sm),
                const _AppearanceSettings(),
                const SizedBox(height: NexusSpacing.lg),
                _SettingsGroup(
                  title: 'Anime',
                  children: [
                    _SettingsLink(
                      icon: Icons.play_circle_outline_rounded,
                      title: 'Reproducción',
                      subtitle:
                          'Reproducción automática, siguiente episodio, '
                          'velocidad, historial y caché del catálogo',
                      onTap: routes.settings,
                    ),
                  ],
                ),
                _SettingsGroup(
                  title: 'Manga, descargas y datos',
                  children: [
                    _SettingsLink(
                      icon: Icons.chrome_reader_mode_outlined,
                      title: 'Lector',
                      subtitle:
                          'Dirección, modo, ajuste de imagen, zoom, '
                          'página doble y gestos',
                      onTap: () => _openSettings(context, 'lector'),
                    ),
                    _SettingsLink(
                      icon: Icons.download_outlined,
                      title: 'Descargas',
                      subtitle: 'Ubicación, solo con Wi-Fi, hilos y velocidad',
                      onTap: () => _openSettings(context, 'descargas'),
                    ),
                    _SettingsLink(
                      icon: Icons.storage_rounded,
                      title: 'Datos y almacenamiento',
                      subtitle: 'Caché, historial, exportar y restaurar copias',
                      onTap: () => _openSettings(context, ''),
                    ),
                  ],
                ),
                _SettingsGroup(
                  title: 'Información',
                  children: [
                    _SettingsLink(
                      icon: Icons.info_outline_rounded,
                      title: 'Yoma ${HomeContentLayout.appVersion}',
                      subtitle: 'Sobre Nexus, créditos y licencias',
                      onTap: () => _about(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static String _duration(int millis) {
    final minutes = millis ~/ 60000;
    if (minutes < 60) return '$minutes min';
    final hours = minutes / 60;
    return hours >= 100
        ? '${hours.round()} h'
        : '${hours.toStringAsFixed(1)} h';
  }

  /// Los ajustes de YomaShi (lector, descargas, copias) son compartidos:
  /// Nexus abre la misma pantalla, ya filtrada.
  void _openSettings(BuildContext context, String query) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ProfileScreen(settingsMode: true, initialSettingsQuery: query),
      ),
    ),
  );

  void _about(BuildContext context) => showAboutDialog(
    context: context,
    applicationName: 'Yoma',
    applicationVersion: HomeContentLayout.appVersion,
    applicationLegalese: 'YomaShi (manga) y YomaTV (anime) en una instalación.',
    children: const [
      SizedBox(height: 16),
      Text(
        'Nexus es la interfaz alternativa de Yoma: dos universos, Anime y '
        'Manga, con su propia composición. Comparte con Original la '
        'biblioteca, el progreso, las descargas y la cuenta de '
        'MyAnimeList; puedes volver a Original cuando quieras desde '
        'Configuración → Apariencia.',
      ),
      SizedBox(height: 12),
      Text(
        'Datos de anime de YomaTV y de manga de las fuentes que elijas. '
        'Listas y progreso: MyAnimeList.',
      ),
    ],
  );
}

class _AccountCard extends StatelessWidget {
  final ProfileProvider profile;
  final bool connected;
  final VoidCallback onManage;
  const _AccountCard({
    required this.profile,
    required this.connected,
    required this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final linked = profile.usesMyAnimeListIdentity;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(NexusRadii.lg),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            NexusColors.myAnimeList.withAlpha(linked ? 110 : 50),
            scope.palette.surface,
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(NexusSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ProfileAvatar(profile: profile),
                const SizedBox(width: NexusSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            linked
                                ? Icons.check_circle_rounded
                                : Icons.cloud_off_rounded,
                            size: 14,
                            color: linked
                                ? NexusColors.synced
                                : scope.palette.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              linked
                                  ? 'Conectado con MyAnimeList'
                                  : connected
                                  ? 'Sesión de MyAnimeList sin perfil'
                                  : 'Sin sesión de MyAnimeList',
                              style: text.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!linked) ...[
              const SizedBox(height: NexusSpacing.md),
              Text(
                'Conecta tu cuenta para guardar tu progreso y tus listas, y '
                'usarlos en otros dispositivos y en la web.',
                style: text.bodySmall,
              ),
            ],
            const SizedBox(height: NexusSpacing.md),
            FilledButton.icon(
              onPressed: onManage,
              icon: Icon(linked ? Icons.manage_accounts_rounded : Icons.login),
              label: Text(linked ? 'Gestionar cuenta' : 'Conectar MyAnimeList'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat {
  final String label, value;
  final String? detail;
  final Color color;
  const _Stat(this.label, this.value, this.color, {this.detail});
}

class _StatsGrid extends StatelessWidget {
  final List<_Stat> stats;
  const _StatsGrid({required this.stats});

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 560 ? 3 : 2;
        final width =
            (box.maxWidth - NexusSpacing.md * (columns - 1)) / columns;
        return Wrap(
          spacing: NexusSpacing.md,
          runSpacing: NexusSpacing.md,
          children: [
            for (final stat in stats)
              SizedBox(
                width: width,
                child: Semantics(
                  label:
                      '${stat.label}: ${stat.value}'
                      '${stat.detail == null ? '' : ', ${stat.detail}'}',
                  excludeSemantics: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scope.palette.surface,
                      borderRadius: BorderRadius.circular(NexusRadii.md),
                      border: Border(
                        left: BorderSide(color: stat.color, width: 3),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(NexusSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stat.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.headlineSmall,
                          ),
                          Text(
                            stat.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall,
                          ),
                          if (stat.detail != null)
                            Text(
                              stat.detail!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelSmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Barras de los últimos 7 días: violeta anime, ámbar manga.
class _ActivityChart extends StatelessWidget {
  final List<NexusDayActivity> days;
  const _ActivityChart({required this.days});

  static const _weekdays = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
  static const double _barArea = 72;

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final peak = days.fold<int>(
      1,
      (max, d) => d.anime + d.manga > max ? d.anime + d.manga : max,
    );
    final total = days.fold<int>(0, (sum, d) => sum + d.anime + d.manga);
    return Semantics(
      label:
          'Actividad de los últimos 7 días: '
          '${days.map((d) => '${d.anime} de anime y ${d.manga} de manga').join('; ')}',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scope.palette.surface,
          borderRadius: BorderRadius.circular(NexusRadii.md),
        ),
        child: Padding(
          padding: const EdgeInsets.all(NexusSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Últimos 7 días', style: text.titleSmall),
              Text(
                total == 0
                    ? 'Sin actividad esta semana.'
                    : 'Episodios abiertos y obras leídas por día.',
                style: text.bodySmall,
              ),
              const SizedBox(height: NexusSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final day in days)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Barras apiladas: la suma nunca pasa del máximo.
                            SizedBox(
                              height: _barArea,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    height: _barArea * day.manga / peak,
                                    color: NexusColors.manga,
                                  ),
                                  Container(
                                    height: _barArea * day.anime / peak,
                                    color: NexusColors.anime,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _weekdays[day.day.weekday - 1],
                              style: text.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: NexusSpacing.sm),
              Row(
                children: [
                  _legend(text, NexusColors.anime, 'Anime'),
                  const SizedBox(width: NexusSpacing.lg),
                  _legend(text, NexusColors.manga, 'Manga'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legend(TextTheme text, Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 8, height: 8, color: color),
      const SizedBox(width: 6),
      Text(label, style: text.bodySmall),
    ],
  );
}

class _SyncPanel extends StatelessWidget {
  final bool connected, syncing;
  final int pending, errors;
  final String? animeStatus;
  final DateTime? listUpdated, lastSync;
  final VoidCallback onSync, onAnimeConflicts, onMangaPending;
  const _SyncPanel({
    required this.connected,
    required this.syncing,
    required this.pending,
    required this.errors,
    required this.animeStatus,
    required this.listUpdated,
    required this.lastSync,
    required this.onSync,
    required this.onAnimeConflicts,
    required this.onMangaPending,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    if (!connected) {
      return NexusMessage(
        compact: true,
        icon: Icons.sync_disabled_rounded,
        title: 'Sesión no iniciada',
        detail:
            'Sin MyAnimeList, el progreso se guarda solo en este teléfono y '
            'se enviará cuando conectes tu cuenta.',
      );
    }
    final updated = lastSync ?? listUpdated;
    // Material (no DecoratedBox) para que se vea la pulsación de las filas.
    return Material(
      color: scope.palette.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NexusRadii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(
              Icons.verified_user_outlined,
              color: NexusColors.synced,
            ),
            title: const Text('Sesión iniciada'),
            subtitle: Text(
              [
                'Sincronización automática al abrir Yoma y al volver a ella',
                if (updated != null)
                  'Última: ${formatTimeAgo(updated.millisecondsSinceEpoch)}',
              ].join('\n'),
            ),
          ),
          ListTile(
            leading: Icon(
              errors > 0
                  ? Icons.cloud_off_rounded
                  : pending > 0
                  ? Icons.cloud_upload_rounded
                  : Icons.cloud_done_rounded,
              color: errors > 0
                  ? NexusColors.error
                  : pending > 0
                  ? NexusColors.manga
                  : NexusColors.synced,
            ),
            title: Text(
              errors > 0
                  ? '$errors ${errors == 1 ? 'manga con error' : 'mangas con error'}'
                  : pending > 0
                  ? '$pending ${pending == 1 ? 'cambio pendiente' : 'cambios pendientes'} de manga'
                  : 'Manga al día',
            ),
            subtitle: errors + pending > 0
                ? const Text('Revisa los envíos y resuelve los errores')
                : null,
            trailing: errors + pending > 0
                ? const Icon(Icons.chevron_right_rounded)
                : null,
            onTap: errors + pending > 0 ? onMangaPending : null,
          ),
          ListTile(
            leading: const Icon(Icons.play_circle_outline_rounded),
            title: const Text('Anime'),
            subtitle: Text(
              animeStatus == null
                  ? 'Episodios vistos al día'
                  : animeErrorText(animeStatus!),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: onAnimeConflicts,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NexusSpacing.lg,
              0,
              NexusSpacing.lg,
              NexusSpacing.lg,
            ),
            child: OutlinedButton.icon(
              onPressed: syncing ? null : onSync,
              icon: syncing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded),
              label: Text(syncing ? 'Sincronizando…' : 'Sincronizar ahora'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NexusSpacing.lg,
              0,
              NexusSpacing.lg,
              NexusSpacing.lg,
            ),
            child: Text(
              'MyAnimeList guarda tus listas, estados y capítulos o episodios '
              'vistos. La posición exacta, las páginas, las descargas y las '
              'preferencias se quedan en Yoma.',
              style: text.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// Apariencia: interfaz, tema, densidad; lo que Nexus no permite cambiar
/// se indica como tal.
class _AppearanceSettings extends StatelessWidget {
  const _AppearanceSettings();

  @override
  Widget build(BuildContext context) {
    final preferences = context.watch<InterfacePreferences>();
    final density = context.watch<DensityProvider>();
    final text = Theme.of(context).textTheme;
    return _SettingsGroup(
      title: 'Apariencia',
      children: [
        Padding(
          padding: const EdgeInsets.all(NexusSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Estilo de interfaz', style: text.titleSmall),
              const SizedBox(height: NexusSpacing.md),
              const InterfaceStylePicker(),
              const SizedBox(height: NexusSpacing.xl),
              Text('Tema', style: text.titleSmall),
              const SizedBox(height: NexusSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mode in NexusThemeMode.values)
                    ChoiceChip(
                      label: Text(mode.label),
                      tooltip: mode.description,
                      selected: preferences.nexusTheme == mode,
                      onSelected: (_) =>
                          unawaited(preferences.setNexusTheme(mode)),
                    ),
                  const ChoiceChip(
                    label: Text('Claro · no disponible'),
                    tooltip: 'Yoma no tiene tema claro',
                    selected: false,
                    onSelected: null,
                  ),
                ],
              ),
              const SizedBox(height: NexusSpacing.lg),
              Text('Densidad de contenido', style: text.titleSmall),
              const SizedBox(height: NexusSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in UiDensity.values)
                    ChoiceChip(
                      label: Text(
                        option == UiDensity.compact ? 'Compacta' : 'Cómoda',
                      ),
                      selected: density.density == option,
                      onSelected: (_) => unawaited(density.setDensity(option)),
                    ),
                ],
              ),
              const SizedBox(height: NexusSpacing.lg),
              Text(
                'Colores de acento: en Nexus son fijos (violeta para anime, '
                'ámbar para manga). El color elegido en Original se conserva '
                'para Original.\n'
                'Tamaño de texto y animaciones: siguen los ajustes de '
                'Android (tamaño de fuente y «Quitar animaciones»).',
                style: text.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _SettingsGroup({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: NexusSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: 4,
              bottom: NexusSpacing.sm,
              top: NexusSpacing.sm,
            ),
            child: Text(
              title.toUpperCase(),
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
          Material(
            color: scope.palette.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NexusRadii.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsLink extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const _SettingsLink({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}
