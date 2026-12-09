import 'package:flutter/widgets.dart';

/// Escucha [listenable] pero solo reconstruye cuando cambia lo que devuelve
/// [select] (comparado con `==`).
///
/// El controlador de YomaTV avisa cada 2 s mientras hay descargas en curso.
/// Las pantallas que no muestran descargas (Inicio, Explorar, Biblioteca,
/// Perfil) no deben redibujarse enteras por eso: con un registro de los
/// datos que usan solo se redibujan cuando esos datos cambian. La
/// biblioteca y el progreso entran por `libraryVersion` y `progressVersion`
/// del controlador, que suben con cada cambio.
class NexusSelect extends StatefulWidget {
  final Listenable listenable;
  final Object? Function() select;
  final WidgetBuilder builder;
  const NexusSelect({
    super.key,
    required this.listenable,
    required this.select,
    required this.builder,
  });

  @override
  State<NexusSelect> createState() => _NexusSelectState();
}

class _NexusSelectState extends State<NexusSelect> {
  Object? _last;

  @override
  void initState() {
    super.initState();
    _last = widget.select();
    widget.listenable.addListener(_changed);
  }

  @override
  void didUpdateWidget(NexusSelect old) {
    super.didUpdateWidget(old);
    if (!identical(old.listenable, widget.listenable)) {
      old.listenable.removeListener(_changed);
      widget.listenable.addListener(_changed);
    }
    _last = widget.select();
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final next = widget.select();
    if (next != _last) setState(() => _last = next);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
