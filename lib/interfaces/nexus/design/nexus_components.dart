import 'package:flutter/material.dart';

import '../../../features/anime/widgets/anime_widgets.dart';
import '../../../widgets/cached_thumbnail.dart';
import '../../interface_preferences.dart';
import 'nexus_tokens.dart';

/// Paleta y acento activos de Nexus para los componentes de debajo.
class NexusScope extends InheritedWidget {
  final NexusPalette palette;

  /// Acento ya interpolado: durante el cambio de universo pasa de violeta a
  /// ámbar (o al revés) en lugar de saltar.
  final Color accent;
  final NexusUniverse? universe;

  const NexusScope({
    super.key,
    required this.palette,
    required this.accent,
    this.universe,
    required super.child,
  });

  static NexusScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NexusScope>() ??
      const NexusScope(
        palette: NexusPalette.dark,
        accent: NexusColors.neutral,
        child: SizedBox.shrink(),
      );

  @override
  bool updateShouldNotify(NexusScope old) =>
      palette != old.palette ||
      accent != old.accent ||
      universe != old.universe;
}

/// Selector permanente ▤ Manga | ▶ Anime. El indicador se desliza y toma el
/// color del universo de destino.
class NexusUniverseSwitch extends StatelessWidget {
  final NexusUniverse value;
  final ValueChanged<NexusUniverse> onChanged;
  const NexusUniverseSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final duration = NexusMotion.of(context, NexusMotion.medium);
    final label = Theme.of(context).textTheme.labelLarge;
    Widget option(NexusUniverse universe, IconData icon, String text) {
      final selected = value == universe;
      final color = selected ? NexusColors.onAccent : scope.palette.textPrimary;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: 'Universo $text',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(NexusRadii.pill),
            onTap: selected ? null : () => onChanged(universe),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 6),
                    Flexible(
                      child: AnimatedDefaultTextStyle(
                        duration: duration,
                        style: (label ?? const TextStyle()).copyWith(
                          color: color,
                        ),
                        child: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scope.palette.surface,
          borderRadius: BorderRadius.circular(NexusRadii.pill),
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedAlign(
                  duration: duration,
                  curve: NexusMotion.curve,
                  alignment: value == NexusUniverse.manga
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: .5,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scope.accent,
                        borderRadius: BorderRadius.circular(NexusRadii.pill),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  option(
                    NexusUniverse.manga,
                    Icons.view_agenda_outlined,
                    'Manga',
                  ),
                  option(
                    NexusUniverse.anime,
                    Icons.play_arrow_rounded,
                    'Anime',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Encabezado de sección: antetítulo pequeño en el acento y título grande.
class NexusSectionHeader extends StatelessWidget {
  final String title;
  final String? overline, actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;
  const NexusSectionHeader({
    super.key,
    required this.title,
    this.overline,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (overline != null)
                  Text(
                    overline!.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(color: scope.accent),
                  ),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleLarge,
                ),
              ],
            ),
          ),
          ?trailing,
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

/// Barra de progreso fina con el acento activo (o [color]).
class NexusProgressBar extends StatelessWidget {
  final double value;
  final Color? color;
  final double height;
  final String? semanticsLabel;
  const NexusProgressBar({
    super.key,
    required this.value,
    this.color,
    this.height = 3,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final clamped = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    return Semantics(
      label: semanticsLabel,
      value: '${(clamped * 100).round()} %',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(NexusRadii.pill),
        child: SizedBox(
          height: height,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: clamped),
            duration: NexusMotion.of(context, NexusMotion.slow),
            curve: NexusMotion.curve,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: height,
              color: color ?? scope.accent,
              backgroundColor: scope.palette.textPrimary.withAlpha(28),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bloque que late suavemente mientras carga el contenido real.
class NexusSkeleton extends StatefulWidget {
  final double? width, height;
  final double radius;
  const NexusSkeleton({
    super.key,
    this.width,
    this.height,
    this.radius = NexusRadii.md,
  });

  @override
  State<NexusSkeleton> createState() => _NexusSkeletonState();
}

class _NexusSkeletonState extends State<NexusSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (NexusMotion.reduced(context)) {
      _pulse.value = .5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = NexusScope.of(context).palette;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(palette.surface, palette.elevated, _pulse.value),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}

/// Estado de pantalla (vacío, error, sin sesión…) con información útil y,
/// si existe, una acción de recuperación.
class NexusMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? detail, actionLabel;
  final VoidCallback? onAction;
  final bool compact;
  const NexusMessage({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: NexusSpacing.xl,
        vertical: compact ? NexusSpacing.lg : NexusSpacing.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 28 : 40, color: scope.accent),
          const SizedBox(height: NexusSpacing.md),
          Text(title, textAlign: TextAlign.center, style: text.titleMedium),
          if (detail != null) ...[
            const SizedBox(height: NexusSpacing.sm),
            Text(detail!, textAlign: TextAlign.center, style: text.bodySmall),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: NexusSpacing.lg),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// Respuesta táctil de Nexus: el elemento se hunde un poco al pulsarlo.
class NexusPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap, onLongPress;
  final String? semanticLabel;
  final double radius;
  const NexusPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.semanticLabel,
    this.radius = NexusRadii.md,
  });

  @override
  State<NexusPressable> createState() => _NexusPressableState();
}

class _NexusPressableState extends State<NexusPressable> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: widget.onTap != null,
    label: widget.semanticLabel,
    child: AnimatedScale(
      scale: _down ? .97 : 1,
      duration: NexusMotion.of(context, NexusMotion.fast),
      curve: NexusMotion.curve,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.radius),
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onHighlightChanged: _set,
          child: widget.child,
        ),
      ),
    ),
  );
}

/// Aparición suave del contenido (respeta «quitar animaciones»).
class NexusFadeIn extends StatelessWidget {
  final Widget child;
  final double offset;
  const NexusFadeIn({super.key, required this.child, this.offset = 12});

  @override
  Widget build(BuildContext context) {
    if (NexusMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: NexusMotion.slow,
      curve: NexusMotion.curve,
      child: child,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, offset * (1 - v)),
          child: child,
        ),
      ),
    );
  }
}

/// Portada de anime: usa la caché de portadas de YomaTV.
class NexusAnimeImage extends StatelessWidget {
  final String url;
  final int width;
  final Alignment alignment;
  const NexusAnimeImage(
    this.url, {
    super.key,
    this.width = 360,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return const _NexusImageFallback(Icons.movie_outlined);
    return animeArtwork(url, width: width);
  }
}

/// Portada de manga (local o de la fuente): usa la caché de YomaShi.
class NexusMangaImage extends StatelessWidget {
  final String? source;
  final int size;
  const NexusMangaImage(this.source, {super.key, this.size = 300});

  @override
  Widget build(BuildContext context) => CachedThumbnail(
    sourcePath: source,
    size: size,
    fit: BoxFit.cover,
    placeholderBuilder: (_) =>
        const _NexusImageFallback(Icons.auto_stories_outlined),
  );
}

class _NexusImageFallback extends StatelessWidget {
  final IconData icon;
  const _NexusImageFallback(this.icon);

  @override
  Widget build(BuildContext context) {
    final palette = NexusScope.of(context).palette;
    return ColoredBox(
      color: palette.elevated,
      child: Center(child: Icon(icon, color: palette.textSecondary)),
    );
  }
}

/// Etiqueta pequeña sobre portadas o en metadatos.
class NexusTag extends StatelessWidget {
  final String label;
  final Color? color;
  final IconData? icon;
  const NexusTag(this.label, {super.key, this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final tone = color ?? scope.palette.textSecondary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.withAlpha(30),
        borderRadius: BorderRadius.circular(NexusRadii.xs),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: tone),
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: tone),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Texto con «Leer más» para sinopsis largas.
class NexusExpandableText extends StatefulWidget {
  final String text;
  final int lines;
  final TextStyle? style;
  const NexusExpandableText(this.text, {super.key, this.lines = 3, this.style});

  @override
  State<NexusExpandableText> createState() => _NexusExpandableTextState();
}

class _NexusExpandableTextState extends State<NexusExpandableText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: NexusMotion.of(context, NexusMotion.medium),
    alignment: Alignment.topCenter,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.text,
          maxLines: _open ? null : widget.lines,
          overflow: _open ? null : TextOverflow.ellipsis,
          style: widget.style,
        ),
        TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 36),
          ),
          onPressed: () => setState(() => _open = !_open),
          child: Text(_open ? 'Leer menos' : 'Leer más'),
        ),
      ],
    ),
  );
}
