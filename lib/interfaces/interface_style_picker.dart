import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/yoma_tokens.dart';
import 'interface_preferences.dart';
import 'nexus/design/nexus_tokens.dart';

/// Configuración → Apariencia → Estilo de interfaz. Una tarjeta con vista
/// previa por interfaz; el cambio se aplica al momento, sin reiniciar, y no
/// toca la sesión, las descargas ni el progreso.
class InterfaceStylePicker extends StatelessWidget {
  const InterfaceStylePicker({super.key});

  /// Cambia de interfaz. Las pantallas abiertas encima de la actual se
  /// cierran porque pertenecen a la interfaz que se va.
  static Future<void> select(BuildContext context, InterfaceStyle style) async {
    final preferences = context.read<InterfacePreferences>();
    if (preferences.style == style) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    await preferences.setStyle(style);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Interfaz ${style.label} activada.'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final current = context.watch<InterfacePreferences>().style;
    return LayoutBuilder(
      builder: (context, box) {
        final cards = [
          for (final style in InterfaceStyle.values)
            _StyleCard(
              style: style,
              selected: style == current,
              onTap: () => unawaited(select(context, style)),
            ),
        ];
        // Lado a lado si caben; con poco ancho o letra grande, una debajo
        // de otra.
        final scale = MediaQuery.textScalerOf(context).scale(1);
        if (box.maxWidth >= 320 && scale <= 1.3) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: cards[i]),
              ],
            ],
          );
        }
        return Column(
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              cards[i],
            ],
          ],
        );
      },
    );
  }
}

class _StyleCard extends StatelessWidget {
  final InterfaceStyle style;
  final bool selected;
  final VoidCallback onTap;
  const _StyleCard({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Interfaz ${style.label}. ${style.description}',
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? scheme.primary : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: switch (style) {
                      InterfaceStyle.original => const _OriginalPreview(),
                      InterfaceStyle.nexus => const _NexusPreview(),
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        style.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: selected
                          ? Icon(
                              Icons.check_circle_rounded,
                              key: const ValueKey(true),
                              color: scheme.primary,
                              size: 20,
                            )
                          : const SizedBox(key: ValueKey(false), width: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  style.description,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Miniatura de Original: el selector con Anime y Manga a medias.
class _OriginalPreview extends StatelessWidget {
  const _OriginalPreview();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: YomaColors.background,
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: YomaColors.accent,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          const SizedBox(height: 4),
          Container(width: 34, height: 5, color: YomaColors.textPrimary),
          const SizedBox(height: 6),
          Expanded(
            child: Row(
              children: [
                for (final tint in const [
                  YomaColors.animeTint,
                  YomaColors.mangaTint,
                ]) ...[
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [tint.withAlpha(150), YomaColors.surface],
                        ),
                      ),
                    ),
                  ),
                  if (tint == YomaColors.animeTint) const SizedBox(width: 5),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          Container(
            height: 10,
            decoration: BoxDecoration(
              color: YomaColors.surface,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Miniatura de Nexus: selector de universo, destacado panorámico, fila de
/// portadas y barra de cinco destinos.
class _NexusPreview extends StatelessWidget {
  const _NexusPreview();

  @override
  Widget build(BuildContext context) {
    const palette = NexusPalette.dark;
    return ColoredBox(
      color: palette.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
            child: Row(
              children: [
                Container(width: 8, height: 8, color: palette.textPrimary),
                const Spacer(),
                Container(
                  width: 40,
                  height: 9,
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 20,
                    decoration: BoxDecoration(
                      color: NexusColors.anime,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: palette.elevated,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    NexusColors.anime.withAlpha(120),
                    palette.background,
                  ],
                ),
              ),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 46,
                        height: 6,
                        color: palette.textPrimary,
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 22,
                        height: 7,
                        decoration: BoxDecoration(
                          color: NexusColors.anime,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 0, 4),
              child: Row(
                children: [
                  for (var i = 0; i < 5; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: AspectRatio(
                        aspectRatio: 2 / 3,
                        child: Container(
                          decoration: BoxDecoration(
                            color: i.isEven
                                ? palette.elevated
                                : palette.surface,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Container(
            height: 12,
            color: palette.surface,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var i = 0; i < 5; i++)
                  Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: i == 0 ? NexusColors.anime : palette.textSecondary,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
