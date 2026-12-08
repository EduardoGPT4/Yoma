import '../data/library_store.dart';
import '../models/content_identity.dart';
import '../utils/preferences.dart';
import 'myanimelist_service.dart';

/// Estado de sincronización con MyAnimeList de una obra de la biblioteca.
enum MangaSyncState { synced, pending, error }

/// Datos de la biblioteca de manga que no están en los providers: vínculos
/// de carpetas con fuentes, capítulos nuevos de favoritos y lo que dice
/// MyAnimeList de cada obra. La usan la Biblioteca de YomaShi y Nexus.
class MangaLibraryMetadata {
  final Map<String, String> links;
  final List<Map<String, dynamic>> updates;

  /// Estado de lectura en MAL («reading», «completed»…) por clave canónica.
  final Map<String, String> statuses;

  /// Envíos a MAL por clave canónica: pendiente, con error o al día.
  final Map<String, MangaSyncState> sync;

  const MangaLibraryMetadata({
    this.links = const {},
    this.updates = const [],
    this.statuses = const {},
    this.sync = const {},
  });

  static Future<MangaLibraryMetadata> load({
    MyAnimeListService? service,
  }) async {
    final links = await PreferencesService.getMangaSourceLinks();
    final store = await LibraryStore.ensureInitialized();
    final updates = await store.readRecords('favorite_updates');
    final mal = service ?? MyAnimeListService.shared;
    final auth = await mal.client.credentials.load();
    final owner = (auth?['profile'] as Map?)?['id'];
    final connected = auth?['connected'] == true && owner != null;
    final mappings = {
      for (final row in await store.readRecords('mal_links')) row['id']: row,
    };
    bool current(Map<String, dynamic> row) {
      final mapping = mappings[row['id']];
      return connected &&
          row['owner'] == owner &&
          mapping?['owner'] == owner &&
          row['version'] == mapping?['version'];
    }

    final statuses = <String, String>{};
    final sync = <String, MangaSyncState>{};
    for (final row in await store.readRecords('mal_sync')) {
      if (!current(row)) continue;
      final key = ContentIdentity.canonical(row['id'] as String);
      if (row['status'] is String) statuses[key] = row['status'] as String;
      if (row['syncedAt'] != null && row['sentChapters'] == row['chapters']) {
        sync[key] = MangaSyncState.synced;
      }
    }
    for (final row in await store.readRecords('mal_pending')) {
      if (!current(row)) continue;
      sync[ContentIdentity.canonical(
        row['id'] as String,
      )] = row['error'] is String
          ? MangaSyncState.error
          : MangaSyncState.pending;
    }
    return MangaLibraryMetadata(
      links: links,
      updates: updates,
      statuses: statuses,
      sync: sync,
    );
  }
}
