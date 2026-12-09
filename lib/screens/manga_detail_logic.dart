import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/download_storage.dart';
import '../models/online_manga.dart';
import '../models/reading_progress.dart';
import '../models/content_identity.dart';
import '../providers/chapter_read_provider.dart';
import '../providers/download_queue_provider.dart';
import '../providers/library_provider.dart';
import '../services/download_events.dart';
import '../services/mal_auto_link.dart';
import '../services/mal_reading_sync.dart';
import '../services/myanimelist_service.dart';
import '../services/online_catalog_service.dart';
import '../utils/network_errors.dart';
import '../utils/title_sanitizer.dart';
import 'reader_screen.dart';

/// Lógica de la ficha de un manga online: cargarla, marcar capítulos,
/// cargar más, descargar y abrir el lector donde se quedó. La comparten la
/// ficha de Original y la de Nexus, que solo cambian la presentación.
mixin MangaDetailLogic<T extends StatefulWidget> on State<T> {
  late Future<OnlineMangaDetail> detailFuture;
  StreamSubscription<String>? _downloadEvents;
  Map<String, String> downloadStates = {};
  bool loadingMoreChapters = false;

  /// Dirección de la ficha en su fuente.
  String get mangaUrl;

  /// Fuente de la ficha, si se conoce.
  String? get sourceId;

  @override
  void initState() {
    super.initState();
    detailFuture = OnlineCatalogService.fetchMangaDetail(
      mangaUrl,
      sourceId: sourceId,
    );
    detailFuture.then((detail) {
      if (mounted) unawaited(refreshDownloadStates(detail));
      applyMalReading(detail);
    }, onError: (Object _) {});
    _downloadEvents = DownloadEvents.completedFolders.listen((_) {
      detailFuture.then((detail) {
        if (mounted) unawaited(refreshDownloadStates(detail));
      }, onError: (Object _) {});
    });
  }

  @override
  void dispose() {
    unawaited(_downloadEvents?.cancel());
    super.dispose();
  }

  /// Los capítulos que MyAnimeList ya tiene leídos se marcan como leídos.
  void applyMalReading(OnlineMangaDetail detail) {
    if (!mounted) return;
    final reads = context.read<ChapterReadProvider>();
    final manga = detail.toOfflineManga();
    unawaited(
      MalReadingSync.shared
          .apply(manga, detail.chapters, reads)
          .catchError((Object error) {
            debugPrint('MAL → YomaShi: $error');
            return 0;
          })
          // Si no está en tu lista de MAL, se busca en todo MAL y se
          // vincula solo con una coincidencia exacta de nombre.
          .then((_) => MalAutoLink.shared.run([manga]))
          .catchError((Object error) {
            debugPrint('MAL vínculo automático: $error');
            return 0;
          }),
    );
  }

  Future<void> refreshDownloadStates(OnlineMangaDetail detail) async {
    final root = context.read<DownloadQueueProvider>().downloadRoot;
    if (root == null) return;
    try {
      final states = await DownloadStorage().chapterStates(root, detail);
      if (mounted) setState(() => downloadStates = states);
    } catch (error) {
      debugPrint('Estado de descarga: $error');
    }
  }

  Future<void> toggleChapterRead(OnlineMangaDetail detail, int index) async {
    final chapter = detail.chapters[index];
    final reads = context.read<ChapterReadProvider>();
    final wasRead = reads.isRead(chapter.path);
    await MyAnimeListService.shared
        .registerManga(detail.toOfflineManga(), chapters: [chapter])
        .catchError((_) {});
    if (!mounted) return;
    await reads.toggle(chapter.path);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            wasRead
                ? 'Capítulo marcado como no leído'
                : 'Capítulo marcado como leído',
          ),
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () {
              if (wasRead) {
                unawaited(reads.markRead(chapter.path));
              } else {
                unawaited(reads.markUnread(chapter.path));
              }
            },
          ),
        ),
      );
  }

  Future<void> loadMoreChapters(
    OnlineMangaDetail detail, {
    bool all = false,
  }) async {
    if (loadingMoreChapters) return;
    setState(() => loadingMoreChapters = true);
    try {
      final next = all
          ? await OnlineCatalogService.completeDetail(detail)
          : await OnlineCatalogService.loadMoreChapters(detail);
      if (mounted) {
        setState(() {
          detailFuture = Future.value(next);
        });
      }
      applyMalReading(next);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(NetworkErrors.friendly(error))));
      }
    } finally {
      if (mounted) setState(() => loadingMoreChapters = false);
    }
  }

  Future<void> downloadOptions(OnlineMangaDetail detail) async {
    if (detail.hasMoreChapters) {
      await loadMoreChapters(detail, all: true);
      detail = await detailFuture;
      if (detail.hasMoreChapters || !mounted) return;
    }
    final read = context.read<ChapterReadProvider>();
    final library = context.read<LibraryProvider>();
    final downloader = context.read<DownloadQueueProvider>();
    try {
      await _ensureDownloadRoot(downloader, library);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(NetworkErrors.friendly(error))));
      }
      return;
    }
    await refreshDownloadStates(detail);
    if (!mounted) return;
    final option = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in <(String, String)>[
              ('missing', 'Solo capítulos faltantes'),
              ('unread', 'Solo no leídos'),
              ('next', 'Siguientes N capítulos'),
              ('range', 'Elegir rango'),
              ('all', 'Todos los capítulos'),
            ])
              ListTile(
                title: Text(item.$2),
                onTap: () => Navigator.pop(sheetContext, item.$1),
              ),
          ],
        ),
      ),
    );
    if (option == null || !mounted) return;
    var selected = {for (var i = 0; i < detail.chapters.length; i++) i};
    if (option == 'missing') {
      selected.removeWhere(
        (i) => downloadStates[detail.chapters[i].path] == 'Descargado',
      );
    }
    if (option == 'unread') {
      selected.removeWhere((i) => read.isRead(detail.chapters[i].path));
    }
    if (option == 'range' || option == 'next') {
      final from = TextEditingController(
        text: option == 'next'
            ? (continueChapterIndex(detail, library) + 1).toString()
            : '1',
      );
      final to = TextEditingController(
        text: option == 'next' ? '10' : detail.chapters.length.toString(),
      );
      final range = await showDialog<(int, int)>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            option == 'next' ? 'Siguientes capítulos' : 'Rango de capítulos',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: from,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Desde (posición en la lista)',
                ),
              ),
              TextField(
                controller: to,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: option == 'next'
                      ? 'Cantidad'
                      : 'Hasta (posición en la lista)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, (
                int.tryParse(from.text) ?? 0,
                int.tryParse(to.text) ?? 0,
              )),
              child: const Text('Descargar'),
            ),
          ],
        ),
      );
      from.dispose();
      to.dispose();
      if (range == null) return;
      final last = option == 'next' ? range.$1 + range.$2 - 1 : range.$2;
      if (range.$1 < 1 ||
          last < range.$1 ||
          range.$1 > detail.chapters.length) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Rango inválido.')));
        }
        return;
      }
      selected = {
        for (
          var i = range.$1 - 1;
          i < last.clamp(0, detail.chapters.length);
          i++
        )
          i,
      };
    }
    if (selected.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No hay capítulos pendientes para esa selección.'),
          ),
        );
      }
      return;
    }
    if (mounted) await downloadManga(detail, chapterIndexes: selected);
  }

  Future<void> _ensureDownloadRoot(
    DownloadQueueProvider downloader,
    LibraryProvider library,
  ) async {
    if (downloader.downloadFolderPath == null) {
      final selected = await downloader.chooseDownloadRoot();
      if (!selected || downloader.downloadFolderPath == null) {
        throw StateError('Carpeta de descargas no configurada.');
      }
      await library.addLibraryPath(downloader.downloadFolderPath!);
    }
  }

  Future<void> downloadManga(
    OnlineMangaDetail detail, {
    Set<int>? chapterIndexes,
  }) async {
    final downloader = context.read<DownloadQueueProvider>();
    final library = context.read<LibraryProvider>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      await _ensureDownloadRoot(downloader, library);
      await downloader.enqueueManga(detail, chapterIndexes: chapterIndexes);

      if (mounted) {
        final count = chapterIndexes?.length ?? detail.chapters.length;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              chapterIndexes == null
                  ? 'Manga agregado a la cola de descargas.'
                  : '$count capítulo(s) agregados a la cola.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(NetworkErrors.friendly(error))),
        );
      }
    }
  }

  void openReader(
    OnlineMangaDetail detail,
    int chapterIndex, {
    int pageIndex = 0,
  }) {
    final manga = detail.toOfflineManga();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          manga: manga,
          initialChapterIndex: chapterIndex,
          initialPageIndex: pageIndex,
          openedFromDetail: true,
        ),
      ),
    );
  }

  Future<void> resumeReader(
    OnlineMangaDetail detail,
    String path,
    int page,
  ) async {
    if (loadingMoreChapters) return;
    setState(() => loadingMoreChapters = true);
    try {
      final next = await OnlineCatalogService.resolveChapter(detail, path);
      if (!mounted) return;
      setState(() {
        detailFuture = Future.value(next);
      });
      applyMalReading(next);
      openReader(
        next,
        next.chapters.indexWhere((c) => c.path == path),
        pageIndex: page,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(NetworkErrors.friendly(error))));
      }
    } finally {
      if (mounted) setState(() => loadingMoreChapters = false);
    }
  }

  /// Progreso de esta obra, o del mismo título leído en otra fuente o en
  /// una descarga.
  ReadingProgress? progressOf(
    OnlineMangaDetail detail,
    LibraryProvider library,
  ) => library.progressFor(detail.url, detail.title);

  int progressChapterIndex(OnlineMangaDetail detail, ReadingProgress p) =>
      LibraryProvider.chapterIndexFor(p, [
        for (final chapter in detail.chapters)
          (ref: chapter.path, title: chapter.title),
      ]);

  int continueChapterIndex(OnlineMangaDetail detail, LibraryProvider library) {
    final progress = progressOf(detail, library);
    if (progress == null) return 0;
    final index = progressChapterIndex(detail, progress);
    return index < 0 ? 0 : index;
  }

  int continuePageIndex(OnlineMangaDetail detail, LibraryProvider library) {
    final progress = progressOf(detail, library);
    return progress?.pageIndex ?? 0;
  }

  /// Retoma un progreso guardado en otra fuente: busca el capítulo con el
  /// mismo número, cargando más capítulos si aún no aparece.
  Future<void> resumeFromOtherSource(
    OnlineMangaDetail detail,
    ReadingProgress progress,
  ) async {
    if (loadingMoreChapters) return;
    setState(() => loadingMoreChapters = true);
    try {
      var next = detail;
      var index = progressChapterIndex(next, progress);
      while (index < 0 && next.hasMoreChapters) {
        next = await OnlineCatalogService.loadMoreChapters(next);
        index = progressChapterIndex(next, progress);
      }
      if (!mounted) return;
      if (!identical(next, detail)) {
        setState(() => detailFuture = Future.value(next));
        applyMalReading(next);
      }
      if (index < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Esta fuente no tiene ${TitleSanitizer.chapterLabel(progress.chapterTitle)}; se abre el primero.',
            ),
          ),
        );
        openReader(next, 0);
      } else {
        openReader(next, index, pageIndex: progress.pageIndex);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(NetworkErrors.friendly(error))));
      }
    } finally {
      if (mounted) setState(() => loadingMoreChapters = false);
    }
  }

  /// Vuelve a pedir la ficha tras un error.
  void retryDetail() => setState(() {
    detailFuture = OnlineCatalogService.fetchMangaDetail(
      mangaUrl,
      sourceId: sourceId,
    );
  });

  /// «Leer» o «Continuar»: donde se quedó en esta fuente, el mismo capítulo
  /// leído en otra fuente o el primero.
  void readNow(OnlineMangaDetail detail) {
    final library = context.read<LibraryProvider>();
    final progress = progressOf(detail, library);
    final sameSource =
        progress != null &&
        ContentIdentity.canonical(progress.mangaPath) ==
            ContentIdentity.canonical(detail.url);
    if (progress != null && sameSource) {
      unawaited(
        resumeReader(
          detail,
          progress.chapterPath,
          continuePageIndex(detail, library),
        ),
      );
    } else if (progress != null) {
      unawaited(resumeFromOtherSource(detail, progress));
    } else {
      openReader(detail, 0);
    }
  }
}
