import 'package:flutter/material.dart';

/// Tipo de integración de una fuente de manga.
enum MangaSourceKind { api, scraping }

/// Fuente modular de catálogo online (scraping o API).
class MangaSource {
  final String id;
  final String name;
  final String subtitle;
  final MangaSourceKind kind;
  final String languageLabel;
  final IconData icon;

  const MangaSource({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.kind,
    required this.languageLabel,
    required this.icon,
  });

  String get kindLabel => switch (kind) {
    MangaSourceKind.api => 'API oficial',
    MangaSourceKind.scraping => 'Scraping',
  };

  String get detailLine => languageLabel;
}

/// Catálogo de fuentes conocidas por la app (v2.0).
class MangaSources {
  static const String defaultId = 'lectortmo';

  static const List<MangaSource> all = <MangaSource>[
    MangaSource(
      id: 'mangadex',
      name: 'MangaDex',
      subtitle: 'Catálogo global con API oficial',
      kind: MangaSourceKind.api,
      languageLabel: 'Varios idiomas · Seleccionables',
      icon: Icons.menu_book_rounded,
    ),
    MangaSource(
      id: 'inmanga',
      name: 'InManga',
      subtitle: 'Catálogo en español (inmanga.com)',
      kind: MangaSourceKind.scraping,
      languageLabel: 'Español',
      icon: Icons.language_rounded,
    ),
    MangaSource(
      id: 'lectortmo',
      name: 'TuMangaOnline / Lectortmo',
      subtitle: 'Catálogo en español (zonatmo.org)',
      kind: MangaSourceKind.scraping,
      languageLabel: 'Español',
      icon: Icons.public_rounded,
    ),
    MangaSource(
      id: 'zonatmo_to',
      name: 'ZonaTMO',
      subtitle: 'Catálogo en español (zonatmo.to)',
      kind: MangaSourceKind.scraping,
      languageLabel: 'Español',
      icon: Icons.language_rounded,
    ),
    MangaSource(
      id: 'manhwaweb',
      name: 'ManhwaWeb',
      subtitle: 'Catálogo en español (manhwaweb.com)',
      kind: MangaSourceKind.scraping,
      languageLabel: 'Español',
      icon: Icons.travel_explore_rounded,
    ),
    MangaSource(
      id: 'leercapitulo',
      name: 'LeerCapitulo',
      subtitle: 'Catálogo en español (leercapitulo.co)',
      kind: MangaSourceKind.scraping,
      languageLabel: 'Español',
      icon: Icons.auto_stories_rounded,
    ),
    MangaSource(
      id: 'mangaoni',
      name: 'MangaOni',
      subtitle: 'Catálogo en español (manga-oni.com)',
      kind: MangaSourceKind.scraping,
      languageLabel: 'Español',
      icon: Icons.local_library_rounded,
    ),
    MangaSource(
      id: 'mangalect',
      name: 'MangaLect',
      subtitle: 'Catálogo en español (mangalect.org)',
      kind: MangaSourceKind.scraping,
      languageLabel: 'Español',
      icon: Icons.import_contacts_rounded,
    ),
    MangaSource(
      id: 'lectormanga',
      name: 'Lectormanga',
      subtitle: 'Catálogo en español (lector-mangas.lat)',
      kind: MangaSourceKind.scraping,
      languageLabel: 'Español',
      icon: Icons.chrome_reader_mode_rounded,
    ),
  ];

  /// No forma parte de [all]: el apartado +18 no es una fuente del catálogo normal.
  static const MangaSource hitomi = MangaSource(
    id: 'hitomi',
    name: 'Hitomi.la',
    subtitle: 'Galerías +18',
    kind: MangaSourceKind.scraping,
    languageLabel: 'Varios idiomas',
    icon: Icons.eighteen_up_rating_rounded,
  );

  static String shortLabel(String id) {
    switch (id) {
      case 'lectortmo':
      case 'tmo':
        return 'TMO';
      case 'zonatmo_to':
        return 'ZonaTMO';
      case 'mangadex':
        return 'MangaDex';
      case 'inmanga':
        return 'InManga';
      case 'manhwaweb':
      case 'yupmanga':
        return 'ManhwaWeb';
      case 'leercapitulo':
        return 'LeerCapitulo';
      case 'mangaoni':
        return 'MangaOni';
      case 'mangalect':
        return 'MangaLect';
      case 'lectormanga':
        return 'Lectormanga';
      case 'hitomi':
        return 'Hitomi.la';
      default:
        return id;
    }
  }

  /// Color propio de cada fuente: nombre y borde de los mangas descargados y
  /// filtro «Fuentes descargadas» de la Biblioteca. Distintos entre sí y
  /// legibles sobre el fondo oscuro de Yoma.
  static Color color(String? id) {
    switch (id) {
      case 'inmanga':
        return const Color(0xFF4CAF50); // verde
      case 'lectortmo':
      case 'tmo':
        return const Color(0xFF42A5F5); // azul
      case 'zonatmo_to':
        return const Color(0xFFAB47BC); // morado
      case 'mangadex':
        return const Color(0xFFFF9800); // naranja
      case 'manhwaweb':
      case 'yupmanga':
        return const Color(0xFF26C6DA); // cian
      case 'leercapitulo':
        return const Color(0xFFFFD54F); // amarillo
      case 'mangaoni':
        return const Color(0xFFEF5350); // rojo
      case 'mangalect':
        return const Color(0xFFD4E157); // lima
      case 'lectormanga':
        return const Color(0xFF7986CB); // índigo
      case 'hitomi':
        return const Color(0xFFF48FB1); // rosa
      default:
        return const Color(0xFF9E9E9E); // gris: carpeta sin fuente
    }
  }

  /// Nombre corto para mostrar bajo el título; `null` es una carpeta propia.
  static String label(String? id) =>
      id == null ? 'Carpeta local' : shortLabel(id);

  static MangaSource byId(String id) {
    if (id == 'hitomi') return hitomi;
    final normalized = id == 'yupmanga' ? 'manhwaweb' : id;
    for (final source in all) {
      if (source.id == normalized) {
        return source;
      }
    }
    return all.firstWhere((s) => s.id == defaultId);
  }
}
