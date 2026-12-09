import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/anime/data/anime_controller.dart';
import '../../providers/density_provider.dart';
import '../../providers/chapter_read_provider.dart';
import '../../providers/download_queue_provider.dart';
import '../../providers/profile_provider.dart';
import '../../models/ui_density.dart';
import '../../screens/myanimelist_screen.dart';
import '../../widgets/app_metrics.dart';
import '../../widgets/mal_login_prompt.dart';
import '../../widgets/profile_avatar.dart';
import '../interface_preferences.dart';
import 'anime/nexus_anime_home.dart';
import 'design/nexus_components.dart';
import 'design/nexus_theme.dart';
import 'design/nexus_tokens.dart';
import 'downloads/nexus_downloads.dart';
import 'explore/nexus_explore.dart';
import 'library/nexus_library.dart';
import 'manga/nexus_manga_home.dart';
import 'notices/nexus_notices.dart';
import 'notices/nexus_notices_screen.dart';
import 'nexus_routes.dart';
import 'profile/nexus_profile.dart';

/// Destinos de la barra inferior de Nexus.
abstract final class NexusTab {
  static const home = 0;
  static const explore = 1;
  static const library = 2;
  static const downloads = 3;
  static const profile = 4;

  /// Inicio, Explorar y Biblioteca cambian con el universo; Descargas y
  /// Perfil son compartidas y neutras.
  static bool byUniverse(int tab) => tab <= library;
}

/// Lo que las pantallas de Nexus piden al shell.
class NexusShellScope extends InheritedWidget {
  final NexusShellState shell;
  final NexusUniverse universe;
  final int tab;
  const NexusShellScope({
    super.key,
    required this.shell,
    required this.universe,
    required this.tab,
    required super.child,
  });

  static NexusShellState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NexusShellScope>()!.shell;

  static NexusShellState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NexusShellScope>()?.shell;

  @override
  bool updateShouldNotify(NexusShellScope old) =>
      universe != old.universe || tab != old.tab;
}

/// Pinta [child] con el tema de [universe] aunque se abra desde un destino
/// neutro (Descargas o Perfil): una ficha o el reproductor de anime siempre
/// son violetas y el lector siempre ámbar.
class NexusUniverseTheme extends StatelessWidget {
  final NexusUniverse universe;
  final Widget child;
  const NexusUniverseTheme({
    super.key,
    required this.universe,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final mode = context.select<InterfacePreferences, NexusThemeMode>(
      (p) => p.nexusTheme,
    );
    final density = context.select<DensityProvider, UiDensity>(
      (p) => p.density,
    );
    final palette = NexusPalette.of(mode);
    final accent = NexusColors.accentOf(universe);
    final shell = NexusShellScope.maybeOf(context);
    final theme =
        shell?._theme(mode, density, accent) ??
        buildNexusTheme(
          accent,
          palette,
          density == UiDensity.comfortable
              ? AppMetrics.comfortable
              : AppMetrics.compact,
        );
    return NexusScope(
      palette: palette,
      accent: accent,
      universe: universe,
      child: Theme(data: theme, child: child),
    );
  }
}

/// Interfaz Nexus: barra inferior de cinco destinos y dos universos
/// (Anime y Manga) con navegación propia. Cada universo y la zona compartida
/// tienen su Navigator: al cambiar de universo se conservan la ficha
/// abierta y el desplazamiento de cada uno.
class NexusShell extends StatefulWidget {
  final AnimeController Function() animeControllerOf;
  const NexusShell({super.key, required this.animeControllerOf});

  @override
  State<NexusShell> createState() => NexusShellState();
}

class NexusShellState extends State<NexusShell>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late NexusUniverse _universe;
  final _tab = ValueNotifier<int>(NexusTab.home);
  final _visited = <int>{};
  final _navigators = List.generate(3, (_) => GlobalKey<NavigatorState>());
  final _depth = List.generate(3, (_) => _NexusDepthObserver());
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: NexusMotion.slow,
    value: 1,
  );
  AnimeController? _anime;

  /// Avisos locales (campana de la barra superior).
  late final NexusNoticeCenter notices = NexusNoticeCenter(
    downloads: context.read<DownloadQueueProvider>(),
    reads: context.read<ChapterReadProvider>(),
  );

  /// Controlador de YomaTV compartido con Original. Se crea al necesitarlo:
  /// quien abre Nexus en Manga no descarga el catálogo de anime.
  AnimeController get anime {
    final created = _anime == null;
    final controller = _anime ??= widget.animeControllerOf();
    if (created) {
      // Se avisa tras el cuadro: el primer uso suele ocurrir durante build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _updateAnimeActive();
        if (mounted) notices.attachAnime(controller);
      });
    }
    return controller;
  }

  NexusUniverse get universe => _universe;
  int get tab => _tab.value;

  /// Navigator del destino activo: 0 Anime, 1 Manga, 2 compartido.
  int get _slot => NexusTab.byUniverse(_tab.value)
      ? (_universe == NexusUniverse.anime ? 0 : 1)
      : 2;

  @override
  void initState() {
    super.initState();
    _universe = context.read<InterfacePreferences>().universe;
    _visited.add(_slot);
    WidgetsBinding.instance.addObserver(this);
    for (final observer in _depth) {
      observer.pages.addListener(_depthChanged);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(notices.refresh());
      MalLoginPrompt.maybeShow(
        context,
        onLogin: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const MyAnimeListScreen(autoConnect: true),
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // El controlador de YomaTV es del administrador de interfaces: solo se
    // le dice que ya no está a la vista.
    _anime?.setActive(false);
    notices.dispose();
    for (final observer in _depth) {
      observer.dispose();
    }
    _tab.dispose();
    _enter.dispose();
    super.dispose();
  }

  void _depthChanged() {
    if (mounted) setState(() {});
  }

  /// YomaTV consulta la cola nativa y MAL solo mientras se ve anime.
  bool get _animeVisible =>
      _universe == NexusUniverse.anime || _tab.value == NexusTab.downloads;

  void _updateAnimeActive() {
    if (!mounted) return;
    _anime?.setActive(_animeVisible);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(notices.refresh());
    final anime = _anime;
    if (state != AppLifecycleState.resumed || anime == null) return;
    if (_animeVisible) {
      anime.setActive(true);
    } else {
      // Lo visto sin conexión se envía a MAL al volver (sin pendientes no
      // hace ninguna petición), como en Original.
      unawaited(anime.syncMal());
      unawaited(anime.syncAccount());
    }
  }

  void _transition() {
    if (NexusMotion.reduced(context)) {
      _enter.value = 1;
    } else {
      _enter.forward(from: 0);
    }
  }

  /// Cambia de universo conservando la navegación y el desplazamiento de
  /// cada uno.
  void switchUniverse(NexusUniverse value) {
    if (value == _universe) return;
    setState(() {
      _universe = value;
      // Desde Descargas o Perfil, cambiar de universo lleva a su contenido.
      if (!NexusTab.byUniverse(_tab.value)) _tab.value = NexusTab.home;
      _visited.add(_slot);
    });
    _transition();
    _updateAnimeActive();
    unawaited(context.read<InterfacePreferences>().rememberUniverse(value));
  }

  void selectTab(int value) {
    if (value == _tab.value) {
      // Tocar de nuevo el destino activo vuelve a su pantalla principal.
      _navigators[_slot].currentState?.popUntil((route) => route.isFirst);
      return;
    }
    final before = _slot;
    FocusScope.of(context).unfocus();
    setState(() {
      _tab.value = value;
      _visited.add(_slot);
    });
    if (before != _slot) _transition();
    _updateAnimeActive();
  }

  /// Abre el centro de avisos en el destino activo.
  void showNotices() => unawaited(
    _navigators[_slot].currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => NexusNoticesScreen(center: notices),
      ),
    ),
  );

  /// Lleva a Inicio de [value] y, ya construido su Navigator, ejecuta
  /// [action] con él (para abrir una ficha en su universo).
  void openInUniverse(
    NexusUniverse value,
    void Function(NavigatorState navigator) action,
  ) {
    switchUniverse(value);
    if (_tab.value != NexusTab.home) selectTab(NexusTab.home);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = _navigators[_slot].currentState;
      if (!mounted || navigator == null) return;
      navigator.popUntil((route) => route.isFirst);
      action(navigator);
    });
  }

  int get _activeDepth => _depth[_slot].pages.value;

  /// Atrás: primero la página abierta del destino, después Inicio y por
  /// último la salida de la app.
  bool get _canPop => _activeDepth <= 1 && _tab.value == NexusTab.home;

  Future<void> _back() async {
    final navigator = _navigators[_slot].currentState;
    if (navigator != null && await navigator.maybePop()) return;
    if (_tab.value != NexusTab.home) selectTab(NexusTab.home);
  }

  final Map<(NexusThemeMode, UiDensity, Color), ThemeData> _themes = {};
  ThemeData _theme(NexusThemeMode mode, UiDensity density, Color accent) =>
      _themes[(mode, density, accent)] ??= buildNexusTheme(
        accent,
        NexusPalette.of(mode),
        density == UiDensity.comfortable
            ? AppMetrics.comfortable
            : AppMetrics.compact,
      );

  @override
  Widget build(BuildContext context) {
    final mode = context.select<InterfacePreferences, NexusThemeMode>(
      (p) => p.nexusTheme,
    );
    final density = context.select<DensityProvider, UiDensity>(
      (p) => p.density,
    );
    final palette = NexusPalette.of(mode);
    final accent = NexusColors.accentOf(_universe);
    final universeTheme = _theme(mode, density, accent);
    final showChrome = _activeDepth <= 1;
    final topBar = showChrome && NexusTab.byUniverse(_tab.value);
    final duration = NexusMotion.of(context, NexusMotion.slow);
    return PopScope(
      canPop: _canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: NexusShellScope(
        shell: this,
        universe: _universe,
        tab: _tab.value,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: accent),
          duration: duration,
          curve: NexusMotion.curve,
          builder: (context, color, _) => NexusScope(
            palette: palette,
            accent: color ?? accent,
            universe: _universe,
            child: AnimatedTheme(
              data: universeTheme,
              duration: duration,
              child: Scaffold(
                backgroundColor: palette.background,
                body: Column(
                  children: [
                    if (topBar) _NexusTopBar(universe: _universe),
                    Expanded(
                      child: MediaQuery.removePadding(
                        context: context,
                        removeTop: topBar,
                        child: _content(mode, density),
                      ),
                    ),
                  ],
                ),
                bottomNavigationBar: showChrome ? _navigationBar() : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(NexusThemeMode mode, UiDensity density) {
    final palette = NexusPalette.of(mode);
    Widget slot(int index) {
      if (!_visited.contains(index)) return const SizedBox.shrink();
      final universe = index == 0
          ? NexusUniverse.anime
          : index == 1
          ? NexusUniverse.manga
          : null;
      final accent = universe == null
          ? NexusColors.neutral
          : NexusColors.accentOf(universe);
      final navigator = Navigator(
        key: _navigators[index],
        observers: [_depth[index]],
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => ValueListenableBuilder<int>(
            valueListenable: _tab,
            builder: (context, tab, _) =>
                _NexusTabStack(slot: index, tab: tab, universe: universe),
          ),
        ),
      );
      final active = index == _slot;
      return Offstage(
        offstage: !active,
        child: TickerMode(
          enabled: active,
          child: ExcludeFocus(
            excluding: !active,
            child: NexusScope(
              palette: palette,
              accent: accent,
              universe: universe,
              child: Theme(
                data: _theme(mode, density, accent),
                child: _entering(universe, navigator, active),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(children: [for (var i = 0; i < 3; i++) slot(i)]);
  }

  /// Anime entra como un plano de cine (aparece y se asienta); Manga como
  /// una página que llega desde el borde izquierdo, su lado en el selector.
  /// La estructura no cambia al activarse: el Navigator conserva su estado.
  Widget _entering(NexusUniverse? universe, Widget child, bool active) =>
      AnimatedBuilder(
        animation: _enter,
        child: child,
        builder: (context, child) {
          final t = active ? NexusMotion.curve.transform(_enter.value) : 1.0;
          final Offset offset = universe == NexusUniverse.manga
              ? Offset(-24 * (1 - t), 0)
              : Offset(0, 8 * (1 - t));
          return Opacity(
            opacity: .35 + .65 * t,
            child: Transform.translate(offset: offset, child: child),
          );
        },
      );

  /// Con YomaTV abierto, el aviso de descargas también sigue su cola.
  Widget _navigationBar() => ListenableBuilder(
    listenable: _anime ?? _tab,
    builder: (context, _) => _navigationBarContent(context),
  );

  /// Usa el contexto del builder: `select` solo vale durante su build.
  Widget _navigationBarContent(BuildContext context) {
    final downloads = context.select<DownloadQueueProvider, int>(
      (queue) => queue.jobs
          .where(
            (job) =>
                job.status == DownloadJobStatus.downloading ||
                job.status == DownloadJobStatus.queued,
          )
          .length,
    );
    final animeActive = _anime == null
        ? 0
        : _anime!.downloads
              .where(
                (d) => {
                  'queued',
                  'retry',
                  'downloading',
                  'verifying',
                }.contains(d.state),
              )
              .length;
    final pending = downloads + animeActive;
    Widget badge(Widget icon) =>
        pending == 0 ? icon : Badge(label: Text('$pending'), child: icon);
    return NavigationBar(
      selectedIndex: _tab.value,
      onDestinationSelected: selectTab,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      destinations: [
        const NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded),
          label: 'Inicio',
        ),
        const NavigationDestination(
          icon: Icon(Icons.explore_outlined),
          selectedIcon: Icon(Icons.explore_rounded),
          label: 'Explorar',
        ),
        const NavigationDestination(
          icon: Icon(Icons.bookmarks_outlined),
          selectedIcon: Icon(Icons.bookmarks_rounded),
          label: 'Biblioteca',
        ),
        NavigationDestination(
          icon: badge(const Icon(Icons.download_outlined)),
          selectedIcon: badge(const Icon(Icons.download_rounded)),
          label: 'Descargas',
          tooltip: pending == 0 ? 'Descargas' : 'Descargas: $pending en curso',
        ),
        const NavigationDestination(
          icon: Icon(Icons.person_outline_rounded),
          selectedIcon: Icon(Icons.person_rounded),
          label: 'Perfil',
        ),
      ],
    );
  }
}

/// Pantallas principales de un Navigator. Solo se construyen las visitadas;
/// las demás conservan su estado fuera de escena.
class _NexusTabStack extends StatefulWidget {
  final int slot, tab;
  final NexusUniverse? universe;
  const _NexusTabStack({
    required this.slot,
    required this.tab,
    required this.universe,
  });

  @override
  State<_NexusTabStack> createState() => _NexusTabStackState();
}

class _NexusTabStackState extends State<_NexusTabStack> {
  final _built = <int>{};

  int get _index => widget.slot == 2
      ? (widget.tab - NexusTab.downloads).clamp(0, 1)
      : widget.tab.clamp(0, 2);

  Widget _page(BuildContext context, int index) {
    if (widget.slot == 2) {
      return index == 0 ? const NexusDownloads() : const NexusProfile();
    }
    final anime = widget.universe == NexusUniverse.anime;
    return switch (index) {
      0 => anime ? const NexusAnimeHome() : const NexusMangaHome(),
      1 => anime ? const NexusAnimeExplore() : const NexusMangaExplore(),
      _ => NexusLibrary(universe: widget.universe!),
    };
  }

  @override
  Widget build(BuildContext context) {
    final index = _index;
    // Fuera de su zona (p. ej. Perfil con el Navigator de Anime detrás) se
    // deja de mostrar, pero se conserva la última pantalla elegida.
    _built.add(index);
    final count = widget.slot == 2 ? 2 : 3;
    return IndexedStack(
      index: index,
      children: [
        for (var i = 0; i < count; i++)
          if (_built.contains(i))
            TickerMode(
              enabled: i == index,
              child: ExcludeFocus(
                excluding: i != index,
                child: _page(context, i),
              ),
            )
          else
            const SizedBox.shrink(),
      ],
    );
  }
}

/// Encabezado de las pantallas de contenido: Yoma · Nexus, selector de
/// universo, un acceso propio del universo y el perfil.
class _NexusTopBar extends StatelessWidget {
  final NexusUniverse universe;
  const _NexusTopBar({required this.universe});

  @override
  Widget build(BuildContext context) {
    final shell = NexusShellScope.of(context);
    final scope = NexusScope.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final gutter = NexusSpacing.gutter(width);
    final wide = width >= 480;
    final text = Theme.of(context).textTheme;
    final profile = context.watch<ProfileProvider>();
    final anime = universe == NexusUniverse.anime;
    return ColoredBox(
      color: scope.palette.background,
      child: SafeArea(
        bottom: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: NexusSizes.topBarHeight),
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 4, gutter - 8, 4),
            child: Row(
              children: [
                Semantics(
                  label: 'Yoma Nexus',
                  excludeSemantics: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(NexusRadii.sm),
                        child: Image.asset(
                          'assets/branding/3-AniManga.png',
                          width: 28,
                          height: 28,
                          cacheWidth: 84,
                        ),
                      ),
                      if (wide) ...[
                        const SizedBox(width: NexusSpacing.sm),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Yoma', style: text.titleSmall),
                            Text(
                              'NEXUS',
                              style: text.labelSmall?.copyWith(
                                color: scope.accent,
                                fontSize: 9,
                                letterSpacing: 2,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: NexusSpacing.md),
                Expanded(
                  child: Align(
                    alignment: wide ? Alignment.center : Alignment.centerLeft,
                    child: NexusUniverseSwitch(
                      value: universe,
                      onChanged: shell.switchUniverse,
                    ),
                  ),
                ),
                NexusNoticeBell(
                  center: shell.notices,
                  onPressed: shell.showNotices,
                ),
                IconButton(
                  tooltip: anime
                      ? 'Horario de emisión'
                      : 'Historial de lectura',
                  onPressed: () => anime
                      ? NexusAnimeRoutes.of(context).schedule()
                      : NexusMangaRoutes.history(context),
                  icon: Icon(
                    anime
                        ? Icons.calendar_month_outlined
                        : Icons.history_rounded,
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Perfil',
                  excludeSemantics: true,
                  child: InkResponse(
                    radius: 24,
                    onTap: () => shell.selectTab(NexusTab.profile),
                    child: SizedBox.square(
                      dimension: NexusSizes.touch,
                      child: Center(
                        child: SizedBox.square(
                          dimension: 30,
                          child: FittedBox(
                            child: ProfileAvatar(profile: profile),
                          ),
                        ),
                      ),
                    ),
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

/// Cuenta las páginas abiertas en el Navigator de un destino.
class _NexusDepthObserver extends NavigatorObserver {
  final pages = ValueNotifier<int>(0);
  int _count = 0;
  bool _disposed = false;

  void _change(Route<dynamic> route, int delta) {
    if (route is! PageRoute) return;
    _count += delta;
    // La ruta inicial se anuncia durante build; se publica tras el cuadro.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) pages.value = _count;
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _change(route, 1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _change(route, -1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _change(route, -1);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _change(oldRoute, -1);
    if (newRoute != null) _change(newRoute, 1);
  }

  void dispose() {
    _disposed = true;
    pages.dispose();
  }
}
