import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design/yoma_theme.dart';
import '../../../widgets/app_metrics.dart';
import 'nexus_tokens.dart';

/// Tema de Nexus para un acento (violeta, ámbar o neutro) y una paleta.
///
/// Parte del tema de Yoma para que las pantallas que Nexus reutiliza (fichas,
/// reproductor, lector, ajustes) sigan funcionando igual, y sustituye las
/// superficies, el texto y los componentes por los de Nexus. Así Original no
/// cambia y Nexus no duplica la configuración de cada componente.
ThemeData buildNexusTheme(
  Color accent,
  NexusPalette palette,
  AppMetrics metrics,
) {
  final base = buildYomaTheme(accent, metrics);
  final readable = accessibleAccent(accent, palette.elevated);
  final onAccent = foregroundFor(accent);
  final text = _nexusText(base.textTheme, palette);
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(NexusRadii.md),
  );
  final selection = readable.withAlpha(36);
  final scheme = base.colorScheme.copyWith(
    primary: readable,
    onPrimary: foregroundFor(readable),
    primaryContainer: Color.alphaBlend(
      readable.withAlpha(40),
      palette.elevated,
    ),
    onPrimaryContainer: palette.textPrimary,
    surface: palette.surface,
    onSurface: palette.textPrimary,
    onSurfaceVariant: palette.textSecondary,
    surfaceContainerLowest: palette.background,
    surfaceContainerLow: palette.background,
    surfaceContainer: palette.surface,
    surfaceContainerHigh: palette.elevated,
    surfaceContainerHighest: palette.elevated,
    secondary: palette.textSecondary,
    secondaryContainer: palette.elevated,
    onSecondaryContainer: palette.textPrimary,
    error: NexusColors.error,
    outline: palette.border,
    outlineVariant: palette.border.withAlpha(150),
    inversePrimary: accent,
  );
  return base.copyWith(
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: palette.background,
    canvasColor: palette.surface,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: palette.background,
      foregroundColor: palette.textPrimary,
      titleTextStyle: text.titleLarge,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: palette.background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    ),
    iconTheme: base.iconTheme.copyWith(color: palette.textPrimary),
    // Nexus evita tarjetas con borde: las superficies se separan por tono.
    cardTheme: base.cardTheme.copyWith(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NexusRadii.lg),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surface,
      selectedColor: selection,
      checkmarkColor: readable,
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? readable.withAlpha(140)
              : palette.border,
        ),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NexusRadii.pill),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: onAccent,
        disabledBackgroundColor: palette.elevated,
        disabledForegroundColor: palette.textSecondary,
        minimumSize: const Size(NexusSizes.touch, NexusSizes.touch),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: shape,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.textPrimary,
        minimumSize: const Size(NexusSizes.touch, NexusSizes.touch),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        side: BorderSide(color: palette.border),
        shape: shape,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: readable,
        shape: shape,
        textStyle: text.labelLarge,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: selection,
        selectedForegroundColor: palette.textPrimary,
        foregroundColor: palette.textSecondary,
        side: BorderSide(color: palette.border),
        shape: shape,
        textStyle: text.labelLarge,
      ),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      fillColor: palette.surface,
      hintStyle: text.bodyMedium?.copyWith(color: palette.textSecondary),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(NexusRadii.md),
        borderSide: BorderSide.none,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(NexusRadii.md),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(NexusRadii.md),
        borderSide: BorderSide(color: readable, width: 1.5),
      ),
    ),
    snackBarTheme: base.snackBarTheme.copyWith(
      backgroundColor: palette.elevated,
      actionTextColor: readable,
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NexusRadii.sheet),
      ),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: palette.surface,
      modalBackgroundColor: palette.surface,
      dragHandleColor: palette.border,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(NexusRadii.sheet),
        ),
      ),
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      color: palette.elevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NexusRadii.md),
      ),
    ),
    navigationBarTheme: base.navigationBarTheme.copyWith(
      backgroundColor: palette.background,
      indicatorColor: selection,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: NexusSizes.icon,
          color: states.contains(WidgetState.selected)
              ? readable
              : palette.textSecondary,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelSmall?.copyWith(
          color: states.contains(WidgetState.selected)
              ? readable
              : palette.textSecondary,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w600,
        ),
      ),
    ),
    listTileTheme: base.listTileTheme.copyWith(
      iconColor: palette.textSecondary,
      textColor: palette.textPrimary,
    ),
    progressIndicatorTheme: base.progressIndicatorTheme.copyWith(
      color: readable,
      linearTrackColor: palette.textPrimary.withAlpha(22),
    ),
    dividerTheme: base.dividerTheme.copyWith(color: palette.border),
    tooltipTheme: base.tooltipTheme.copyWith(
      decoration: BoxDecoration(
        color: palette.elevated,
        borderRadius: BorderRadius.circular(NexusRadii.sm),
      ),
    ),
    bannerTheme: base.bannerTheme.copyWith(
      backgroundColor: palette.elevated,
      dividerColor: palette.border,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? onAccent
            : palette.textSecondary,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? accent : palette.elevated,
      ),
      trackOutlineColor: WidgetStatePropertyAll(palette.border),
    ),
  );
}

/// Tipografía editorial: títulos más grandes y apretados, metadatos con
/// algo de espaciado. Respeta el escalado de texto del sistema.
TextTheme _nexusText(TextTheme base, NexusPalette palette) {
  TextStyle? tone(TextStyle? style, {Color? color}) =>
      style?.copyWith(color: color ?? palette.textPrimary);
  return base.copyWith(
    displaySmall: tone(
      base.displaySmall?.copyWith(fontSize: 36, letterSpacing: -1.2),
    ),
    headlineLarge: tone(
      base.headlineLarge?.copyWith(fontSize: 30, letterSpacing: -.9),
    ),
    headlineMedium: tone(base.headlineMedium?.copyWith(letterSpacing: -.7)),
    headlineSmall: tone(base.headlineSmall),
    titleLarge: tone(base.titleLarge),
    titleMedium: tone(base.titleMedium),
    titleSmall: tone(base.titleSmall),
    bodyLarge: tone(base.bodyLarge),
    bodyMedium: tone(base.bodyMedium),
    bodySmall: tone(base.bodySmall, color: palette.textSecondary),
    labelLarge: tone(base.labelLarge),
    labelMedium: tone(base.labelMedium),
    labelSmall: tone(
      base.labelSmall?.copyWith(letterSpacing: .6),
      color: palette.textSecondary,
    ),
  );
}
