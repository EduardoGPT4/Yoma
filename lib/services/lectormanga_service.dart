import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../models/catalog_page.dart';
import '../models/chapter.dart';
import '../models/online_manga.dart';
import '../utils/app_failure.dart';
import '../utils/title_sanitizer.dart';
import 'content_exclusions.dart';
import 'source_http_client.dart';

/// Cliente de Lectormanga (https://lector-mangas.lat).
///
/// - Catálogo y búsqueda: `GET cdn.zerocomics.net/comics?page=&search=`, la
///   misma petición que hace el buscador del sitio. Devuelve la biblioteca en
///   HTML; las obras están en `.manga-grid`.
/// - Novedades: `GET /feed.xml` (RSS de los últimos capítulos).
/// - Ficha: `GET /comics/{slug}`, con todos los capítulos en `#chapters-list`.
/// - Páginas: `GET /comics/{slug}/capitulo-{número}`; las imágenes están en
///   el HTML (`.reader-pages img`), en `media.lector-mangas.lat`.
class LectormangaService {
  static const String baseUrl = 'https://lector-mangas.lat';
  static const String listUrl = 'https://cdn.zerocomics.net/comics';

  static const Map<String, String> _defaultHeaders = <String, String>{
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/xml,*/*;q=0.8',
    'Accept-Language': 'es-ES,es;q=0.9,en;q=0.8',
    'Referer': '$baseUrl/',
  };

  static final SourceHttpClient _httpClient = SourceHttpClient()
    ..idleTimeout = const Duration(seconds: 25)
    ..connectionTimeout = const Duration(seconds: 20);

  static final RegExp _slugPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$');
  static final RegExp _numberPattern = RegExp(r'^\d+(?:\.\d+)?$');
  static final RegExp _chapterSegment = RegExp(r'^capitulo-(.+)$');

  /// Rutas de `/comics/...` que no son obras.
  static const Set<String> _reservedSlugs = {'genre', 'status'};

  static List<String> _siteSegments(String ref) {
    final cleaned = ref.trim();
    if (cleaned.isEmpty) return const <String>[];
    final uri = Uri.tryParse(
      cleaned.startsWith('http')
          ? cleaned
          : '$baseUrl${cleaned.startsWith('/') ? cleaned : '/$cleaned'}',
    );
    final host = uri?.host.toLowerCase() ?? '';
    if (host != 'lector-mangas.lat' && host != 'www.lector-mangas.lat') {
      return const <String>[];
    }
    return uri!.pathSegments.where((part) => part.isNotEmpty).toList();
  }

  static String? _slug(List<String> segments) {
    if (segments.length < 2 || segments[0] != 'comics') return null;
    final slug = segments[1];
    if (!_slugPattern.hasMatch(slug) ||
        _reservedSlugs.contains(slug.toLowerCase())) {
      return null;
    }
    return slug;
  }

  /// URL canónica de la ficha. Acepta también la de un capítulo.
  static String? mangaUrl(String ref) {
    final segments = _siteSegments(ref);
    final slug = _slug(segments);
    if (slug == null) return null;
    if (segments.length == 2) return '$baseUrl/comics/$slug';
    if (segments.length == 3 && _chapterSegment.hasMatch(segments[2])) {
      return '$baseUrl/comics/$slug';
    }
    return null;
  }

  static String? chapterUrl(String ref) {
    final segments = _siteSegments(ref);
    final slug = _slug(segments);
    if (slug == null || segments.length != 3) return null;
    final raw = _chapterSegment.firstMatch(segments[2])?.group(1);
    final number = raw == null ? null : chapterNumber(raw);
    if (number == null) return null;
    return '$baseUrl/comics/$slug/capitulo-$number';
  }

  /// `007` → `7`, `10.50` → `10.5`.
  static String? chapterNumber(String raw) {
    final value = raw.trim();
    if (!_numberPattern.hasMatch(value)) return null;
    final trimmed = value.contains('.')
        ? value
              .replaceFirst(RegExp(r'0+$'), '')
              .replaceFirst(RegExp(r'\.$'), '')
        : value;
    return trimmed.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  }

  static String _text(Element? element) =>
      element?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';

  static String? _absolute(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    if (value.startsWith('https://') || value.startsWith('http://')) {
      return value;
    }
    if (value.startsWith('//')) return 'https:$value';
    return '$baseUrl${value.startsWith('/') ? value : '/$value'}';
  }

  static List<String> _genres(Iterable<String> raw) {
    final seen = <String>{};
    return <String>[
      for (final genre in raw.map((genre) => genre.trim()))
        if (genre.isNotEmpty && seen.add(genre.toLowerCase())) genre,
    ];
  }

  static bool _excluded(Iterable<String> genres) =>
      genres.any(ContentExclusions.matches);

  static Future<String> _getText(
    Uri uri, {
    Map<String, String> extra = const <String, String>{},
  }) async {
    final request = await _httpClient.getUrl(uri);
    _defaultHeaders.forEach(request.headers.set);
    extra.forEach(request.headers.set);
    final response = await request.close();
    final bytes = await response.fold<List<int>>(<int>[], (buffer, chunk) {
      buffer.addAll(chunk);
      return buffer;
    });
    return utf8.decode(bytes, allowMalformed: true);
  }

  static Future<Document> _getDocument(Uri uri) async =>
      html_parser.parse(await _getText(uri));

  static Future<List<int>> downloadBytes(String url, {String? referer}) async {
    final request = await _httpClient.getUrl(Uri.parse(url));
    request.headers.set('User-Agent', _defaultHeaders['User-Agent']!);
    request.headers.set('Accept', 'image/avif,image/webp,image/*,*/*;q=0.8');
    request.headers.set('Referer', '$baseUrl/');
    final response = await request.close();
    final bytes = await response.fold<List<int>>(<int>[], (buffer, chunk) {
      buffer.addAll(chunk);
      return buffer;
    });
    if (bytes.isEmpty) {
      throw const AppFailure(FailureKind.parsing, 'Lectormanga: imagen vacía.');
    }
    return bytes;
  }

  static Future<CatalogPage> fetchCatalogPage({
    int page = 1,
    int postsPerPage = 12,
    String? search,
  }) async {
    final safePage = page < 1 ? 1 : page;
    final query = search?.trim() ?? '';
    if (query.isNotEmpty && ContentExclusions.matches(query)) {
      return CatalogPage(items: const [], currentPage: safePage, totalPages: 1);
    }
    final html = await _getText(
      Uri.parse(listUrl).replace(
        queryParameters: <String, String>{
          'page': '$safePage',
          if (query.isNotEmpty) 'search': query,
        },
      ),
      // Lo mismo que envía el buscador del sitio.
      extra: const <String, String>{
        'Accept': 'text/html',
        'X-Requested-With': 'fetch',
      },
    );
    return parseCatalog(html, page: safePage);
  }

  static CatalogPage parseCatalog(String html, {int page = 1}) {
    final document = html_parser.parse(html);
    final grid = document.querySelector('.manga-grid');
    if (grid == null) {
      if (document.querySelector('#directory-results .no-results') != null) {
        return CatalogPage(items: const [], currentPage: page, totalPages: 1);
      }
      throw const AppFailure(
        FailureKind.parsing,
        'Lectormanga: catálogo no válido.',
      );
    }
    final items = <OnlineMangaSummary>[];
    final seen = <String>{};
    for (final card in grid.children) {
      final link =
          card.querySelector('a.card-cover-link[href]') ??
          card.querySelector('a.zs-link[href]');
      final url = mangaUrl(link?.attributes['href'] ?? '');
      if (url == null || !seen.add(url)) continue;
      final rawTitle = (link?.attributes['title']?.trim().isNotEmpty ?? false)
          ? link!.attributes['title']!.trim()
          : _text(card.querySelector('a.zs-link'));
      if (rawTitle.isEmpty) continue;
      final genres = _genres(
        card.querySelectorAll('a[href*="/comics/genre/"]').map(_text),
      );
      if (_excluded(genres)) continue;
      final count = RegExp(
        r'(\d+)\s+Cap',
      ).firstMatch(_text(card.querySelector('.text-caption')))?.group(1);
      final title = TitleSanitizer.clean(rawTitle);
      items.add(
        OnlineMangaSummary(
          title: title.isEmpty ? rawTitle : title,
          originalTitle: rawTitle,
          url: url,
          coverUrl: _absolute(
            card.querySelector('img.card-cover-img')?.attributes['src'],
          ),
          chapterCount: count == null ? null : int.tryParse(count),
          genres: genres,
          status: _statusLabel(
            _text(card.querySelector('.status-overlay .v-chip__content')),
          ),
        ),
      );
    }
    var totalPages = page;
    for (final item in document.querySelectorAll('.v-pagination__item')) {
      final value = int.tryParse(_text(item));
      if (value != null && value > totalPages) totalPages = value;
    }
    return CatalogPage(items: items, currentPage: page, totalPages: totalPages);
  }

  /// Obras con capítulos recientes, de la más nueva a la más vieja.
  static Future<List<OnlineMangaSummary>> fetchUpdated() async =>
      parseFeed(await _getText(Uri.parse('$baseUrl/feed.xml')));

  static final RegExp _itemPattern = RegExp(
    r'<item>([\s\S]*?)</item>',
    caseSensitive: false,
  );

  static String? _tag(String item, String name) {
    final match = RegExp(
      '<$name>([\\s\\S]*?)</$name>',
      caseSensitive: false,
    ).firstMatch(item);
    final raw = match?.group(1)?.trim();
    if (raw == null || raw.isEmpty) return null;
    final unwrapped = raw.startsWith('<![CDATA[') && raw.endsWith(']]>')
        ? raw.substring(9, raw.length - 3)
        : raw;
    final text = html_parser.parseFragment(unwrapped).text?.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static List<OnlineMangaSummary> parseFeed(String xml) {
    final items = <OnlineMangaSummary>[];
    final seen = <String>{};
    for (final match in _itemPattern.allMatches(xml)) {
      final item = match.group(1)!;
      final url = mangaUrl(_tag(item, 'link') ?? '');
      if (url == null || !seen.add(url)) continue;
      var rawTitle = _tag(item, 'title') ?? '';
      final cut = rawTitle.lastIndexOf(RegExp(r'\s+[—–-]\s+Cap[ií]tulo'));
      if (cut > 0) rawTitle = rawTitle.substring(0, cut).trim();
      if (rawTitle.isEmpty) continue;
      final cover = RegExp(
        r'''<enclosure[^>]*\burl=["']([^"']+)["']''',
        caseSensitive: false,
      ).firstMatch(item)?.group(1);
      final title = TitleSanitizer.clean(rawTitle);
      items.add(
        OnlineMangaSummary(
          title: title.isEmpty ? rawTitle : title,
          originalTitle: rawTitle,
          url: url,
          coverUrl: _absolute(cover),
          description: _tag(item, 'description'),
        ),
      );
    }
    return items;
  }

  static Future<OnlineMangaDetail> fetchMangaDetail(String ref) async {
    final url = mangaUrl(ref);
    if (url == null) {
      throw AppFailure(
        FailureKind.parsing,
        'Referencia de Lectormanga inválida: $ref',
      );
    }
    return parseDetail(await _getDocument(Uri.parse(url)), url);
  }

  static OnlineMangaDetail parseDetail(Document document, String url) {
    final rawTitle = _text(document.querySelector('h1.info-title'));
    if (rawTitle.isEmpty) {
      throw const AppFailure(
        FailureKind.parsing,
        'No se reconoció la ficha de Lectormanga.',
      );
    }
    final genres = _genres(
      document
          .querySelectorAll('.genre-chips-wrap a[href*="/comics/genre/"]')
          .map(_text),
    );
    if (_excluded(genres)) {
      throw const AppFailure(
        FailureKind.parsing,
        'Esta obra no está disponible en Yoma.',
      );
    }
    final byPath = <String, Chapter>{};
    for (final entry in document.querySelectorAll(
      '#chapters-list [data-chapter-num]',
    )) {
      final link = entry.querySelector('a[href]');
      final path = chapterUrl(link?.attributes['href'] ?? '');
      if (path == null || byPath.containsKey(path)) continue;
      final number =
          chapterNumber(entry.attributes['data-chapter-num'] ?? '') ??
          path.substring(path.lastIndexOf('capitulo-') + 9);
      byPath[path] = Chapter(
        number: number,
        title: 'Capítulo $number',
        path: path,
        pages: const <String>[],
        pageCount: 0,
      );
    }
    final chapters = byPath.values.toList()
      ..sort(
        (a, b) => double.parse(a.number!).compareTo(double.parse(b.number!)),
      );
    final description = _text(
      document.querySelector('#info-desc .info-desc-text'),
    );
    final cover =
        document.querySelector('img.cover-img-fallback')?.attributes['src'] ??
        document
            .querySelector('meta[property="og:image"]')
            ?.attributes['content'];
    final title = TitleSanitizer.clean(rawTitle);
    return OnlineMangaDetail(
      title: title.isEmpty ? rawTitle : title,
      url: url,
      coverUrl: _absolute(cover),
      description: description.isEmpty ? null : description,
      genres: genres,
      status: _statusLabel(
        _text(document.querySelector('a[href*="statuses="] .v-chip__content')),
      ),
      chapters: chapters,
    );
  }

  static Future<List<String>> fetchChapterPages(String chapterPath) async {
    final url = chapterUrl(chapterPath);
    if (url == null) {
      throw AppFailure(
        FailureKind.parsing,
        'Capítulo de Lectormanga inválido: $chapterPath',
      );
    }
    final pages = decodePages(await _getText(Uri.parse(url)));
    if (pages.isEmpty) {
      // Las novelas del catálogo no tienen imágenes.
      throw const AppFailure(
        FailureKind.parsing,
        'Lectormanga: el capítulo no tiene imágenes.',
      );
    }
    return pages;
  }

  static List<String> decodePages(String html) {
    final document = html_parser.parse(html);
    final pages = <String>[];
    for (final image in document.querySelectorAll('.reader-pages img')) {
      final raw = image.attributes['src'] ?? image.attributes['data-src'];
      if (raw == null || raw.trim().startsWith('data:')) continue;
      final src = _absolute(raw);
      if (src != null && !pages.contains(src)) {
        pages.add(src);
      }
    }
    return pages;
  }

  static String? _statusLabel(String raw) {
    final value = raw.trim();
    return switch (value.toLowerCase()) {
      '' => null,
      'en curso' ||
      'en emisión' ||
      'emisión' ||
      'publicándose' => 'Publicándose',
      'finalizado' || 'completado' || 'terminado' => 'Finalizado',
      _ => value,
    };
  }
}
