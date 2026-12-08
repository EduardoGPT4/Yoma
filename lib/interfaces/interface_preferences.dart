import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Interfaces de Yoma. Todas comparten datos, servicios y sesión; solo
/// cambia la presentación. Para añadir otra basta un valor nuevo aquí, su
/// tarjeta en el selector y su rama en `InterfaceHost`.
enum InterfaceStyle {
  original('Original', 'La experiencia clásica de Yoma.'),
  nexus(
    'Nexus',
    'Una experiencia adaptativa que transforma la manera de descubrir, ver '
        'y leer anime y manga.',
  );

  final String label, description;
  const InterfaceStyle(this.label, this.description);

  static InterfaceStyle fromName(String? name) => values.firstWhere(
    (value) => value.name == name,
    orElse: () => InterfaceStyle.original,
  );
}

/// Variantes de color de Nexus. Yoma no tiene tema claro: Original es
/// siempre oscuro y Nexus ofrece oscuro o AMOLED (negro puro).
enum NexusThemeMode {
  dark('Oscuro', 'Grafito profundo, la paleta de Nexus.'),
  amoled('AMOLED', 'Negro puro: ahorra batería en pantallas OLED.');

  final String label, description;
  const NexusThemeMode(this.label, this.description);

  static NexusThemeMode fromName(String? name) => values.firstWhere(
    (value) => value.name == name,
    orElse: () => NexusThemeMode.dark,
  );
}

/// Universo de contenido de Nexus.
enum NexusUniverse { anime, manga }

/// Interfaz elegida y preferencias propias de Nexus. Se aplican en caliente
/// (notifica al cambiar) y persisten entre aperturas.
///
/// No toca la sesión de MyAnimeList, las descargas ni el progreso: solo
/// guarda qué interfaz se dibuja.
class InterfacePreferences extends ChangeNotifier {
  static const styleKey = 'interface_style_v1';
  static const nexusThemeKey = 'nexus_theme_v1';
  static const nexusUniverseKey = 'nexus_universe_v1';

  InterfaceStyle _style = InterfaceStyle.original;
  NexusThemeMode _nexusTheme = NexusThemeMode.dark;
  NexusUniverse _universe = NexusUniverse.anime;
  bool _loaded = false;

  InterfaceStyle get style => _style;
  NexusThemeMode get nexusTheme => _nexusTheme;

  /// Último universo abierto en Nexus; Nexus empieza en él.
  NexusUniverse get universe => _universe;
  bool get isLoaded => _loaded;

  /// Lee lo guardado antes del primer cuadro, para no dibujar Original y
  /// cambiar a Nexus un instante después.
  static Future<InterfacePreferences> restore() async {
    final value = InterfacePreferences();
    await value.load();
    return value;
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _style = InterfaceStyle.fromName(prefs.getString(styleKey));
      _nexusTheme = NexusThemeMode.fromName(prefs.getString(nexusThemeKey));
      _universe = prefs.getString(nexusUniverseKey) == NexusUniverse.manga.name
          ? NexusUniverse.manga
          : NexusUniverse.anime;
    } catch (error) {
      // Sin preferencias legibles se usa Original, la interfaz por defecto.
      debugPrint('InterfacePreferences.load: $error');
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setStyle(InterfaceStyle value) async {
    if (_style == value) return;
    _style = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(
      styleKey,
      value.name,
    );
  }

  Future<void> setNexusTheme(NexusThemeMode value) async {
    if (_nexusTheme == value) return;
    _nexusTheme = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(
      nexusThemeKey,
      value.name,
    );
  }

  /// Recuerda el universo sin redibujar la app: el shell de Nexus ya lo
  /// tiene en su estado.
  Future<void> rememberUniverse(NexusUniverse value) async {
    if (_universe == value) return;
    _universe = value;
    await (await SharedPreferences.getInstance()).setString(
      nexusUniverseKey,
      value.name,
    );
  }
}
