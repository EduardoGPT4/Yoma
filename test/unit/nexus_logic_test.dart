import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomashi/features/anime/models/anime_models.dart';
import 'package:yomashi/interfaces/interface_preferences.dart';
import 'package:yomashi/interfaces/nexus/downloads/nexus_downloads.dart';
import 'package:yomashi/interfaces/nexus/library/nexus_library.dart';
import 'package:yomashi/interfaces/nexus/profile/nexus_profile.dart';
import 'package:yomashi/models/chapter.dart';
import 'package:yomashi/models/download_job.dart';
import 'package:yomashi/models/online_manga.dart';

NexusLibraryItem _item(
  String title, {
  int recent = 0,
  double? progress,
  String? status,
}) => NexusLibraryItem(
  key: title,
  title: title,
  recent: recent,
  progress: progress,
  status: status,
);

void main() {
  group('InterfacePreferences', () {
    test('sin nada guardado, Original es la interfaz por defecto', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await InterfacePreferences.restore();
      expect(prefs.isLoaded, isTrue);
      expect(prefs.style, InterfaceStyle.original);
      expect(prefs.nexusTheme, NexusThemeMode.dark);
      expect(prefs.universe, NexusUniverse.anime);
    });

    test('un valor desconocido vuelve a Original', () async {
      SharedPreferences.setMockInitialValues({
        InterfacePreferences.styleKey: 'futura',
        InterfacePreferences.nexusThemeKey: 'claro',
      });
      final prefs = await InterfacePreferences.restore();
      expect(prefs.style, InterfaceStyle.original);
      expect(prefs.nexusTheme, NexusThemeMode.dark);
    });

    test('la interfaz, el tema y el universo persisten', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await InterfacePreferences.restore();
      var notified = 0;
      prefs.addListener(() => notified++);
      await prefs.setStyle(InterfaceStyle.nexus);
      await prefs.setNexusTheme(NexusThemeMode.amoled);
      await prefs.rememberUniverse(NexusUniverse.manga);
      // Repetir el mismo valor no vuelve a dibujar la app.
      await prefs.setStyle(InterfaceStyle.nexus);
      expect(notified, 2, reason: 'El universo se guarda sin notificar.');

      final again = await InterfacePreferences.restore();
      expect(again.style, InterfaceStyle.nexus);
      expect(again.nexusTheme, NexusThemeMode.amoled);
      expect(again.universe, NexusUniverse.manga);
    });
  });

  group('nexusLibraryView', () {
    final items = [
      _item('Berserk', recent: 10, progress: .2, status: 'reading'),
      _item('akira', recent: 30, progress: .9, status: 'completed'),
      _item('Chainsaw Man', recent: 20, status: 'reading'),
    ];

    test('ordena por título sin distinguir mayúsculas', () {
      expect(nexusLibraryView(items).map((e) => e.title), [
        'akira',
        'Berserk',
        'Chainsaw Man',
      ]);
    });

    test('ordena por reciente y por progreso (sin progreso al final)', () {
      expect(
        nexusLibraryView(
          items,
          sort: NexusLibrarySort.recent,
        ).map((e) => e.title),
        ['akira', 'Chainsaw Man', 'Berserk'],
      );
      expect(
        nexusLibraryView(
          items,
          sort: NexusLibrarySort.progress,
        ).map((e) => e.title),
        ['akira', 'Berserk', 'Chainsaw Man'],
      );
    });

    test('combina búsqueda y filtro', () {
      final reading = NexusLibraryFilter(
        'reading',
        'Leyendo',
        (item) => item.status == 'reading',
      );
      expect(nexusLibraryView(items, filter: reading).map((e) => e.title), [
        'Berserk',
        'Chainsaw Man',
      ]);
      expect(
        nexusLibraryView(
          items,
          filter: reading,
          query: '  CHAIN ',
        ).map((e) => e.title),
        ['Chainsaw Man'],
      );
      expect(nexusLibraryView(items, query: 'nada'), isEmpty);
    });
  });

  group('nexusActivity', () {
    test('reparte las marcas por día y descarta lo de fuera', () {
      final now = DateTime(2026, 12, 8, 21);
      int at(int daysAgo, [int hour = 12]) =>
          DateTime(2026, 12, 8 - daysAgo, hour).millisecondsSinceEpoch;
      final days = nexusActivity(
        animeTimes: [at(0), at(0, 1), at(6), at(7), at(-1)],
        mangaTimes: [at(1), at(3), at(3)],
        now: now,
      );
      expect(days, hasLength(7));
      expect(days.last.day, DateTime(2026, 12, 8));
      expect(days.first.day, DateTime(2026, 12, 2));
      expect([for (final d in days) d.anime], [1, 0, 0, 0, 0, 0, 2]);
      expect([for (final d in days) d.manga], [0, 0, 0, 2, 0, 1, 0]);
    });
  });

  group('descargas', () {
    test('agrupa los estados de la cola de anime', () {
      NexusDownloadGroup group(String state) => nexusAnimeGroup(
        AnimeDownload({
          'key': 'a:1',
          'slug': 'a',
          'number': '1',
          'state': state,
        }),
      );
      expect(group('downloading'), NexusDownloadGroup.active);
      expect(group('verifying'), NexusDownloadGroup.active);
      expect(group('queued'), NexusDownloadGroup.queued);
      expect(group('retry'), NexusDownloadGroup.queued);
      expect(group('paused'), NexusDownloadGroup.paused);
      expect(group('done'), NexusDownloadGroup.done);
      expect(group('failed'), NexusDownloadGroup.failed);
    });

    test('agrupa todos los estados de la cola de manga', () {
      final job = DownloadJob(
        id: 'nexus',
        manga: OnlineMangaDetail(
          title: 'Prueba',
          url: 'https://example.com/manga',
          chapters: [Chapter(title: '1', path: '/1', pages: const [])],
        ),
      );
      final expected = {
        DownloadJobStatus.downloading: NexusDownloadGroup.active,
        DownloadJobStatus.queued: NexusDownloadGroup.queued,
        DownloadJobStatus.paused: NexusDownloadGroup.paused,
        DownloadJobStatus.completed: NexusDownloadGroup.done,
        DownloadJobStatus.failed: NexusDownloadGroup.failed,
        DownloadJobStatus.stopped: NexusDownloadGroup.failed,
      };
      expect(expected.keys, unorderedEquals(DownloadJobStatus.values));
      for (final entry in expected.entries) {
        job.status = entry.key;
        expect(nexusMangaGroup(job), entry.value, reason: entry.key.name);
      }
    });

    test('formatea tamaños', () {
      const mb = 1024 * 1024;
      expect(nexusBytes(0), '0 MB');
      expect(nexusBytes(-5), '0 MB');
      expect(nexusBytes(mb ~/ 2), '0.5 MB');
      expect(nexusBytes(250 * mb), '250 MB');
      expect(nexusBytes(1536 * mb), '1.5 GB');
    });
  });
}
