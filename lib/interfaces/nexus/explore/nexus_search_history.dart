import 'package:shared_preferences/shared_preferences.dart';

/// Últimas búsquedas de Explorar, una lista por universo. Se guardan solo en
/// el teléfono.
class NexusSearchHistory {
  static const limit = 10;
  final String key;
  const NexusSearchHistory._(this.key);

  static const anime = NexusSearchHistory._('nexus_search_history_anime_v1');
  static const manga = NexusSearchHistory._('nexus_search_history_manga_v1');

  Future<List<String>> load() async =>
      (await SharedPreferences.getInstance()).getStringList(key) ?? const [];

  Future<List<String>> add(String query) async =>
      _save(nexusRememberQuery(await load(), query));

  Future<List<String>> remove(String query) async => _save([
    for (final item in await load())
      if (item.toLowerCase() != query.trim().toLowerCase()) item,
  ]);

  Future<List<String>> clear() => _save(const []);

  Future<List<String>> _save(List<String> values) async {
    await (await SharedPreferences.getInstance()).setStringList(key, values);
    return values;
  }
}

/// [history] con [query] al principio, sin repetirla (da igual mayúsculas o
/// espacios) y con [limit] como máximo. Las búsquedas de menos de dos
/// letras no se guardan.
List<String> nexusRememberQuery(
  List<String> history,
  String query, {
  int limit = NexusSearchHistory.limit,
}) {
  final clean = query.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (clean.length < 2) return history;
  final key = clean.toLowerCase();
  return [
    clean,
    for (final item in history)
      if (item.toLowerCase() != key) item,
  ].take(limit).toList();
}

/// Sugerencias mientras se escribe: primero lo buscado antes que encaja y
/// luego títulos de los resultados, sin repetir.
List<String> nexusSuggestions({
  required String query,
  required List<String> history,
  required Iterable<String> titles,
  int limit = 6,
}) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return const [];
  final seen = <String>{needle};
  final result = <String>[];
  void offer(String value) {
    final key = value.trim().toLowerCase();
    if (result.length >= limit || !key.contains(needle) || !seen.add(key)) {
      return;
    }
    result.add(value.trim());
  }

  history.forEach(offer);
  titles.forEach(offer);
  return result;
}
