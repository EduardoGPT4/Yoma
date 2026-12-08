import 'package:flutter_test/flutter_test.dart';
import 'package:yomashi/features/anime/models/anime_models.dart';

AnimeDownload _d(String slug, String number, String state) => AnimeDownload({
  'key': '$slug:$number',
  'slug': slug,
  'number': number,
  'state': state,
  'file': state == 'done' ? '/$slug-$number.mp4' : '',
});

List<String> _order(List<AnimeDownload> items) => [
  for (final group in groupAnimeDownloads(items)) group.first.slug,
];

void main() {
  test(
    'las tarjetas siguen el orden de descarga, no la descarga más antigua',
    () {
      // «viejo» tiene episodios bajados hace tiempo (primeras filas) y uno en
      // espera al final; «nuevo» va antes en la cola.
      final items = [
        _d('viejo', '1', 'done'),
        _d('viejo', '2', 'done'),
        _d('nuevo', '1', 'queued'),
        _d('viejo', '3', 'queued'),
        _d('completo', '1', 'done'),
      ];
      expect(_order(items), ['nuevo', 'viejo', 'completo']);
    },
  );

  test('el anime que se está descargando va primero', () {
    final items = [
      _d('a', '1', 'queued'),
      _d('b', '1', 'downloading'),
      _d('c', '1', 'retry'),
      _d('d', '1', 'paused'),
    ];
    expect(_order(items), ['b', 'a', 'c', 'd']);
    // Cada grupo conserva sus episodios en el orden de la cola.
    final mixed = [
      _d('a', '2', 'queued'),
      _d('b', '1', 'queued'),
      _d('a', '1', 'queued'),
    ];
    expect(groupAnimeDownloads(mixed).first.map((d) => d.number), ['2', '1']);
  });
}
