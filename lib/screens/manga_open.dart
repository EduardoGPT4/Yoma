import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/content_identity.dart';
import '../models/library_entry.dart';
import '../providers/library_provider.dart';
import '../services/online_catalog_service.dart';
import 'online_manga_detail_screen.dart';
import 'reader_screen.dart';

/// Abre un manga de la biblioteca: el lector donde se quedó (descargado o en
/// la fuente) o, si no hay lectura, su ficha. La usan la Biblioteca de
/// YomaShi y Nexus. Los errores se propagan para que cada pantalla los
/// muestre a su manera.
///
/// [detailPage] cambia la ficha que se abre (Nexus tiene la suya).
Future<void> openLibraryEntry(
  BuildContext context,
  LibraryEntry entry, {
  bool resume = false,
  Widget Function(String url)? detailPage,
}) async {
  final navigator = Navigator.of(context);
  final library = context.read<LibraryProvider>();
  final local = entry.local;
  final remoteResume =
      entry.progress != null &&
      ContentIdentity.isRemote(entry.key) &&
      (resume || local != null) &&
      (local == null ||
          !local.chapters.any(
            (c) =>
                ContentIdentity.canonical(c.sourceUrl ?? c.path) ==
                ContentIdentity.canonical(entry.progress!.chapterPath),
          ));
  if (local != null && !remoteResume) {
    final position = library.resumePosition(local);
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          manga: local,
          initialChapterIndex: position.chapterIndex,
          initialPageIndex: position.pageIndex,
        ),
      ),
    );
  } else if (remoteResume) {
    final progress = entry.progress!;
    var detail = await OnlineCatalogService.fetchMangaDetail(entry.key);
    detail = await OnlineCatalogService.resolveChapter(
      detail,
      progress.chapterPath,
    );
    final index = detail.chapters.indexWhere(
      (c) =>
          ContentIdentity.canonical(c.path) ==
          ContentIdentity.canonical(progress.chapterPath),
    );
    if (!context.mounted) return;
    if (index < 0) {
      throw StateError(
        'El capítulo guardado ya no está disponible en esta fuente.',
      );
    }
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          manga: detail.toOfflineManga(),
          initialChapterIndex: index,
          initialPageIndex: progress.pageIndex,
        ),
      ),
    );
  } else {
    await navigator.push(
      MaterialPageRoute(
        builder: (_) =>
            detailPage?.call(entry.key) ??
            OnlineMangaDetailScreen(mangaUrl: entry.key),
      ),
    );
  }
}
