import 'package:flutter/material.dart';

import '../../interface_preferences.dart';

/// Paleta de Nexus. Es independiente de la de Original (`YomaColors`): los
/// componentes de Nexus leen estos valores o el tema que se construye con
/// ellos, nunca colores sueltos.
///
/// Contraste (WCAG, texto normal ≥ 4.5) sobre el fondo oscuro #101014:
/// texto principal 18.3, secundario 6.9, acento anime 6.9, acento manga 10.4.
@immutable
class NexusPalette {
  final Color background, surface, elevated, border;
  final Color textPrimary, textSecondary;

  const NexusPalette({
    required this.background,
    required this.surface,
    required this.elevated,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
  });

  /// Paleta base del spec: grafito con superficies en dos alturas.
  static const dark = NexusPalette(
    background: Color(0xFF101014),
    surface: Color(0xFF1C1C24),
    elevated: Color(0xFF25252F),
    border: Color(0xFF30303A),
    textPrimary: Color(0xFFF5F5F7),
    textSecondary: Color(0xFF9999AA),
  );

  /// Negro puro para pantallas OLED; las superficies bajan un paso para que
  /// las alturas se sigan distinguiendo.
  static const amoled = NexusPalette(
    background: Color(0xFF000000),
    surface: Color(0xFF111116),
    elevated: Color(0xFF1B1B22),
    border: Color(0xFF26262E),
    textPrimary: Color(0xFFF5F5F7),
    textSecondary: Color(0xFF9999AA),
  );

  static NexusPalette of(NexusThemeMode mode) => switch (mode) {
    NexusThemeMode.dark => dark,
    NexusThemeMode.amoled => amoled,
  };
}

/// Colores con significado, iguales en todas las variantes.
abstract final class NexusColors {
  /// Universo Anime: violeta.
  static const anime = Color(0xFFA78BFA);

  /// Universo Manga: ámbar.
  static const manga = Color(0xFFF2B66D);

  /// Pantallas compartidas (Descargas, Perfil, Ajustes): sin universo.
  static const neutral = Color(0xFFD8D8E0);
  static const synced = Color(0xFF73C9A0);
  static const myAnimeList = Color(0xFF2E51A2);
  static const error = Color(0xFFE57373);

  /// Texto sobre los acentos (blanco no llega al contraste mínimo).
  static const onAccent = Color(0xFF101014);

  /// Velo para texto sobre ilustraciones.
  static const scrim = Color(0xFF000000);

  static Color accentOf(NexusUniverse universe) => switch (universe) {
    NexusUniverse.anime => anime,
    NexusUniverse.manga => manga,
  };
}

/// Espacios (múltiplos de 4). Nexus usa más aire que Original.
abstract final class NexusSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double section = 40;

  /// Margen lateral de las pantallas según el ancho disponible.
  static double gutter(double width) => width >= 900
      ? 40
      : width >= 600
      ? 28
      : 20;
}

/// Radios contenidos: superficies limpias, sin redondear de más.
abstract final class NexusRadii {
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 10;
  static const double lg = 14;
  static const double sheet = 20;
  static const double pill = 999;
}

/// Tamaños de piezas fijas.
abstract final class NexusSizes {
  /// Mínimo táctil (Material y WCAG).
  static const double touch = 48;
  static const double navHeight = 64;
  static const double topBarHeight = 56;
  static const double icon = 22;
}

/// Movimiento: 150–300 ms, nunca bloquea la interacción y se anula con
/// «quitar animaciones» del sistema.
abstract final class NexusMotion {
  static const fast = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 300);
  static const curve = Curves.easeOutCubic;

  /// Curva del paso de página del universo Manga.
  static const page = Curves.easeInOutCubic;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration of(BuildContext context, Duration value) =>
      reduced(context) ? Duration.zero : value;
}
