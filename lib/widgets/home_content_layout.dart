import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appBuildName;

import 'app_metrics.dart';

class HomeContentLayout {
  /// Versión de la app: la de `version:` en pubspec.yaml, que Flutter
  /// incrusta al compilar. Así no se desfasa al publicar.
  static const String appVersion = appBuildName ?? 'sin versión';

  static EdgeInsets paddingOf(BuildContext context) =>
      AppMetrics.of(context).pagePadding;

  static double sectionOf(BuildContext context) =>
      AppMetrics.of(context).sectionSpacing;

  /// Valores compactos por si un sitio no tiene contexto todavía.
  static const EdgeInsets contentPadding = EdgeInsets.fromLTRB(12, 8, 12, 16);
  static const double sectionSpacing = 12;
}
