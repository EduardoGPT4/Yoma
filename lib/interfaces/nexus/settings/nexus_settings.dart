import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../features/anime/data/anime_controller.dart';
import '../../../features/anime/models/anime_models.dart';
import '../../../models/ui_density.dart';
import '../../../providers/density_provider.dart';
import '../../../providers/library_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../screens/automation_screen.dart';
import '../../../screens/backup_actions.dart';
import '../../../screens/history_screen.dart';
import '../../../screens/myanimelist_screen.dart';
import '../../../screens/profile_screen.dart';
import '../../../screens/sources_screen.dart';
import '../../../screens/stats_screen.dart';
import '../../../screens/storage_screen.dart';
import '../../../utils/time_format.dart';
import '../../../widgets/download_settings_panel.dart';
import '../../../widgets/home_content_layout.dart';
import '../../../widgets/reader_settings_panel.dart';
import '../../interface_preferences.dart';
import '../../interface_style_picker.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';
import '../nexus_routes.dart';
import '../nexus_shell.dart';

/// Categorías de la configuración de Nexus. Cada una agrupa los ajustes que
/// ya existen en Yoma: los valores son los mismos que en Original.
enum NexusSettingsSection {
  appearance('Apariencia', 'Interfaz, tema y densidad', Icons.palette_outlined),
  anime(
    'Anime',
    'Reproducción, idioma y velocidad',
    Icons.play_circle_outline_rounded,
  ),
  manga(
    'Manga',
    'Dirección, modo, ajuste de imagen, gestos y fuentes',
    Icons.chrome_reader_mode_outlined,
  ),
  downloads(
    'Descargas',
    'Ubicación, Wi-Fi, hilos y descarga automática de anime',
    Icons.download_outlined,
  ),
  account(
    'Cuenta y sincronización',
    'MyAnimeList y tus dispositivos',
    Icons.sync_rounded,
  ),
  data(
    'Datos y almacenamiento',
    'Biblioteca, historial, caché y copias de seguridad',
    Icons.storage_rounded,
  ),
  about(
    'Información',
    'Versión, Nexus y licencias',
    Icons.info_outline_rounded,
  );

  final String title, subtitle;
  final IconData icon;
  const NexusSettingsSection(this.title, this.subtitle, this.icon);
}

/// Índice de categorías (sin Apariencia, que el Perfil muestra entera).
class NexusSettingsIndex extends StatelessWidget {
  const NexusSettingsIndex({super.key});

  @override
  Widget build(BuildContext context) => NexusSettingsGroup(
    title: 'Más ajustes',
    children: [
      for (final section in NexusSettingsSection.values)
        if (section != NexusSettingsSection.appearance)
          NexusSettingsLink(
            icon: section.icon,
            title: section == NexusSettingsSection.about
                ? 'Yoma ${HomeContentLayout.appVersion}'
                : section.title,
            subtitle: section.subtitle,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NexusSettingsScreen(section: section),
              ),
            ),
          ),
    ],
  );
}

/// Una categoría de la configuración, en su propia página.
class NexusSettingsScreen extends StatelessWidget {
  final NexusSettingsSection section;
  const NexusSettingsScreen({super.key, required this.section});

  @override
  Widget build(BuildContext context) {
    final gutter = NexusSpacing.gutter(MediaQuery.sizeOf(context).width);
    return Scaffold(
      backgroundColor: NexusScope.of(context).palette.background,
      appBar: AppBar(title: Text(section.title)),
      body: ListView(
        key: PageStorageKey('nexus-settings-${section.name}'),
        padding: EdgeInsets.fromLTRB(
          gutter,
          NexusSpacing.sm,
          gutter,
          NexusSpacing.section,
        ),
        children: switch (section) {
          NexusSettingsSection.appearance => const [NexusAppearanceSettings()],
          NexusSettingsSection.anime => const [_AnimeSettings()],
          NexusSettingsSection.manga => const [_MangaSettings()],
          NexusSettingsSection.downloads => const [_DownloadSettings()],
          NexusSettingsSection.account => const [_AccountSettings()],
          NexusSettingsSection.data => const [_DataSettings()],
          NexusSettingsSection.about => const [_AboutSettings()],
        },
      ),
    );
  }
}

/// Apariencia: interfaz, tema, densidad; lo que Nexus no permite cambiar
/// se indica como tal.
class NexusAppearanceSettings extends StatelessWidget {
  const NexusAppearanceSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final preferences = context.watch<InterfacePreferences>();
    final density = context.watch<DensityProvider>();
    final text = Theme.of(context).textTheme;
    return NexusSettingsGroup(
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

class _AnimeSettings extends StatelessWidget {
  const _AnimeSettings();

  @override
  Widget build(BuildContext context) {
    final shell = NexusShellScope.of(context);
    final app = shell.anime;
    final routes = NexusAnimeRoutes.of(context);
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final language = '${app.settings['language'] ?? 'SUB'}'.toUpperCase();
        final speed = (app.settings['speed'] as num?)?.toDouble() ?? 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NexusSettingsGroup(
              title: 'Reproducción',
              children: [
                SwitchListTile(
                  title: const Text('Reproducir al abrir un episodio'),
                  value: app.settings['autoplay'] != false,
                  onChanged: (v) => app.saveSetting('autoplay', v),
                ),
                SwitchListTile(
                  title: const Text('Pasar al siguiente episodio al terminar'),
                  subtitle: const Text('Con 5 segundos para cancelarlo.'),
                  value: app.settings['autonext'] != false,
                  onChanged: (v) => app.saveSetting('autonext', v),
                ),
                Padding(
                  padding: const EdgeInsets.all(NexusSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Audio e idioma preferido', style: text.titleSmall),
                      const SizedBox(height: NexusSpacing.sm),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: [
                          for (final code in const ['SUB', 'LAT', 'DUB'])
                            ButtonSegment(
                              value: code,
                              label: Text(animeLanguageLabel(code)),
                            ),
                        ],
                        selected: {
                          const ['SUB', 'LAT', 'DUB'].contains(language)
                              ? language
                              : 'SUB',
                        },
                        onSelectionChanged: (v) =>
                            app.saveSetting('language', v.single),
                      ),
                      const SizedBox(height: NexusSpacing.lg),
                      Text('Velocidad predeterminada', style: text.titleSmall),
                      const SizedBox(height: NexusSpacing.sm),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final v in const [.5, .75, 1.0, 1.25, 1.5, 2.0])
                            ChoiceChip(
                              label: Text('${v}x'),
                              selected: speed == v,
                              onSelected: (_) => app.saveSetting('speed', v),
                            ),
                        ],
                      ),
                      const SizedBox(height: NexusSpacing.lg),
                      Text(
                        'Calidad y subtítulos: los fija cada servidor de '
                        'vídeo; YomaTV no permite elegirlos.',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            NexusSettingsGroup(
              title: 'YomaTV',
              children: [
                NexusSettingsLink(
                  icon: Icons.history_rounded,
                  title: 'Historial, caché del catálogo y web',
                  subtitle:
                      '${app.history.length} episodios en el historial de '
                      'reproducción',
                  onTap: routes.settings,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _MangaSettings extends StatelessWidget {
  const _MangaSettings();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const NexusSettingsGroup(
        title: 'Lector',
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: NexusSpacing.md),
            child: ReaderSettingsPanel(),
          ),
        ],
      ),
      NexusSettingsGroup(
        title: 'Catálogo',
        children: [
          NexusSettingsLink(
            icon: Icons.travel_explore_rounded,
            title: 'Fuentes',
            subtitle: 'De dónde salen Explorar y las fichas de manga',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SourcesScreen()),
            ),
          ),
        ],
      ),
      const _Note(
        'Precarga: el lector prepara solo las páginas vecinas y la detiene '
        'en segundo plano; no tiene ajuste.',
      ),
    ],
  );
}

class _DownloadSettings extends StatelessWidget {
  const _DownloadSettings();

  @override
  Widget build(BuildContext context) {
    final app = NexusShellScope.of(context).anime;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final enabled = app.supportedDownloads;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const NexusSettingsGroup(
              title: 'Manga',
              children: [
                Padding(
                  padding: EdgeInsets.all(NexusSpacing.sm),
                  child: DownloadSettingsPanel(),
                ),
              ],
            ),
            NexusSettingsGroup(
              title: 'Anime',
              children: [
                SwitchListTile(
                  title: const Text('Descargar solo con Wi-Fi'),
                  value: app.wifiOnly,
                  onChanged: enabled
                      ? (v) => unawaited(app.downloadControl('wifi', value: v))
                      : null,
                ),
                SwitchListTile(
                  title: const Text('Descargar lo que estás viendo'),
                  subtitle: const Text(
                    'Los próximos episodios sin ver de tus animes en '
                    '«Viendo», de la biblioteca y de MyAnimeList, en tu '
                    'idioma preferido.',
                  ),
                  value: app.autoDownload,
                  onChanged: enabled
                      ? (v) => unawaited(app.setAutoDownload(enabled: v))
                      : null,
                ),
                if (app.autoDownload && enabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      NexusSpacing.lg,
                      0,
                      NexusSpacing.lg,
                      NexusSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        const Expanded(child: Text('Episodios por adelantado')),
                        SegmentedButton<int>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 1, label: Text('1')),
                            ButtonSegment(value: 2, label: Text('2')),
                            ButtonSegment(value: 3, label: Text('3')),
                          ],
                          selected: {app.autoDownloadAhead},
                          onSelectionChanged: (v) =>
                              unawaited(app.setAutoDownload(ahead: v.single)),
                        ),
                      ],
                    ),
                  ),
                SwitchListTile(
                  title: const Text('Borrar los episodios vistos'),
                  subtitle: const Text(
                    'Una semana después de verlos, aquí, en otro dispositivo '
                    'o en MyAnimeList.',
                  ),
                  value: app.autoDeleteWatched,
                  onChanged: enabled
                      ? (v) => unawaited(app.setAutoDownload(deleteWatched: v))
                      : null,
                ),
              ],
            ),
            _Note(
              enabled
                  ? 'Calidad: se descarga la que ofrece cada servidor; no se '
                        'puede elegir. La ubicación de las descargas de anime '
                        'la gestiona Android.'
                  : 'Las descargas de anime no están disponibles en este '
                        'dispositivo.',
            ),
          ],
        );
      },
    );
  }
}

class _AccountSettings extends StatelessWidget {
  const _AccountSettings();

  @override
  Widget build(BuildContext context) {
    final app = NexusShellScope.of(context).anime;
    final routes = NexusAnimeRoutes.of(context);
    final profile = context.watch<ProfileProvider>();
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexusSettingsGroup(
            title: 'MyAnimeList',
            children: [
              ListTile(
                leading: const Icon(Icons.account_circle_outlined),
                title: Text(
                  profile.usesMyAnimeListIdentity
                      ? 'Conectado como ${profile.displayName}'
                      : 'Sin conectar',
                ),
                subtitle: Text(
                  profile.usesMyAnimeListIdentity
                      ? 'Una sola sesión para anime y manga'
                      : 'Conecta tu cuenta para sincronizar listas y progreso',
                ),
              ),
              NexusSettingsLink(
                icon: Icons.live_tv_rounded,
                title: 'Anime en MyAnimeList',
                subtitle:
                    app.malStatus ?? 'Lista, episodios vistos y diferencias',
                onTap: routes.myAnimeList,
              ),
              NexusSettingsLink(
                icon: Icons.menu_book_rounded,
                title: 'Manga en MyAnimeList',
                subtitle: profile.usesMyAnimeListIdentity
                    ? 'Lectura, pendientes y sesión'
                    : 'Conectar tu cuenta',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MyAnimeListScreen(
                      autoConnect: !profile.usesMyAnimeListIdentity,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (profile.usesMyAnimeListIdentity)
            NexusSettingsGroup(
              title: 'Tus dispositivos',
              children: [
                ListTile(
                  leading: app.accountSyncing
                      ? const SizedBox.square(
                          dimension: 24,
                          child: Padding(
                            padding: EdgeInsets.all(2),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : const Icon(Icons.devices_rounded),
                  title: const Text('Biblioteca en tus dispositivos'),
                  subtitle: Text(
                    app.accountSyncError ??
                        (app.accountSync.unsupported
                            ? 'Disponible al activarse el servidor nuevo. '
                                  'Toca para reintentar.'
                            : app.accountSyncedAt == null
                            ? 'Comparte tu anime y tu manga online con tus '
                                  'otros dispositivos.'
                            : 'Al día · '
                                  '${formatTimeAgo(app.accountSyncedAt!.millisecondsSinceEpoch)}'),
                  ),
                  onTap: app.accountSyncing
                      ? null
                      : () => unawaited(app.syncAccount(force: true)),
                ),
              ],
            ),
          const _Note(
            'Los cambios se envían a MyAnimeList al hacerlos; lo que no llega '
            'queda pendiente y puedes reenviarlo desde Perfil → '
            'Sincronización. No hay un ajuste para desactivarlo.',
          ),
        ],
      ),
    );
  }
}

class _DataSettings extends StatelessWidget {
  const _DataSettings();

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final app = NexusShellScope.of(context).anime;
    void push(Widget page) => unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NexusSettingsGroup(
          title: 'Biblioteca de manga',
          children: [
            SwitchListTile(
              value: library.autoRescanEnabled,
              onChanged: library.setAutoRescanEnabled,
              title: const Text('Detectar cambios automáticos'),
              subtitle: const Text('Vigila la carpeta y actualiza la lista.'),
            ),
            NexusSettingsLink(
              icon: Icons.create_new_folder_outlined,
              title: 'Carpetas y archivos CBZ/ZIP',
              subtitle: 'Agregar carpetas o importar archivos',
              onTap: () => push(
                const ProfileScreen(
                  settingsMode: true,
                  initialSettingsQuery: 'biblioteca',
                ),
              ),
            ),
            NexusSettingsLink(
              icon: Icons.history_rounded,
              title: 'Historial de lectura',
              subtitle: 'Lo último que abriste',
              onTap: () => push(const HistoryScreen()),
            ),
            NexusSettingsLink(
              icon: Icons.bar_chart_rounded,
              title: 'Estadísticas de lectura',
              subtitle: 'Obras y páginas leídas',
              onTap: () => push(const StatsScreen()),
            ),
            NexusSettingsLink(
              icon: Icons.auto_awesome_outlined,
              title: 'Automatización y copias',
              subtitle: 'Novedades y lectura sin conexión',
              onTap: () => push(const AutomationScreen()),
            ),
          ],
        ),
        NexusSettingsGroup(
          title: 'Almacenamiento',
          children: [
            NexusSettingsLink(
              icon: Icons.sd_storage_outlined,
              title: 'Espacio y caché de manga',
              subtitle: 'Espacio, caché y capítulos descargados',
              onTap: () => push(const StorageScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text('Limpiar caché del catálogo de anime'),
              subtitle: const Text(
                'Conserva biblioteca, historial y videos descargados.',
              ),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                await app.store.clearMetadataCache();
                messenger.showSnackBar(
                  const SnackBar(content: Text('Caché del catálogo borrada.')),
                );
              },
            ),
          ],
        ),
        NexusSettingsGroup(
          title: 'Copias de seguridad',
          children: [
            ListTile(
              leading: const Icon(Icons.upload_file_outlined),
              title: const Text('Exportar copia de seguridad'),
              onTap: () => unawaited(exportBackupFile(context)),
            ),
            ListTile(
              leading: const Icon(Icons.download_for_offline_outlined),
              title: const Text('Importar copia de seguridad'),
              onTap: () => unawaited(importBackupFile(context)),
            ),
            ListTile(
              leading: const Icon(Icons.bug_report_outlined),
              title: const Text('Exportar diagnóstico'),
              onTap: () => unawaited(exportDiagnosticsFile(context)),
            ),
          ],
        ),
      ],
    );
  }
}

class _AboutSettings extends StatelessWidget {
  const _AboutSettings();

  @override
  Widget build(BuildContext context) => NexusSettingsGroup(
    title: 'Información',
    children: [
      NexusSettingsLink(
        icon: Icons.info_outline_rounded,
        title: 'Yoma ${HomeContentLayout.appVersion}',
        subtitle: 'Sobre Nexus y créditos',
        onTap: () => nexusShowAbout(context),
      ),
      NexusSettingsLink(
        icon: Icons.description_outlined,
        title: 'Licencias',
        subtitle: 'Bibliotecas de código abierto que usa Yoma',
        onTap: () => showLicensePage(
          context: context,
          applicationName: 'Yoma',
          applicationVersion: HomeContentLayout.appVersion,
        ),
      ),
    ],
  );
}

/// Acerca de Yoma, con lo que es Nexus.
void nexusShowAbout(BuildContext context) => showAboutDialog(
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

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, NexusSpacing.md),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

/// Grupo de ajustes: rótulo y superficie redondeada.
class NexusSettingsGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const NexusSettingsGroup({
    super.key,
    required this.title,
    required this.children,
  });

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
            child: Semantics(
              header: true,
              child: Text(
                title.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall,
              ),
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

class NexusSettingsLink extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const NexusSettingsLink({
    super.key,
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
