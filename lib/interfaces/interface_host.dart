import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../features/anime/data/anime_controller.dart';
import '../home/yoma_shell.dart';
import 'interface_preferences.dart';
import 'nexus/nexus_shell.dart';

/// Administrador de interfaces: dibuja solo la interfaz elegida.
///
/// Original y Nexus usan los mismos providers (biblioteca, descargas, lector,
/// perfil, MyAnimeList), que viven por encima, y el mismo controlador de
/// YomaTV, que vive aquí: cambiar de interfaz no cierra sesión, no corta
/// descargas (son nativas) y no vuelve a descargar el catálogo. La interfaz
/// que se deja de mostrar se desmonta, así que no se duplica el consumo.
class InterfaceHost extends StatefulWidget {
  /// Para pruebas: un controlador ya creado (no se libera aquí).
  final AnimeController? animeController;
  const InterfaceHost({super.key, this.animeController});

  @override
  State<InterfaceHost> createState() => _InterfaceHostState();
}

class _InterfaceHostState extends State<InterfaceHost> {
  AnimeController? _anime;

  /// Se crea la primera vez que una interfaz abre Anime, como antes.
  AnimeController _animeController() {
    final given = widget.animeController;
    if (given != null) return given;
    final controller = _anime ??= AnimeController();
    unawaited(controller.initialize());
    return controller;
  }

  @override
  void dispose() {
    _anime?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preferences = context.watch<InterfacePreferences>();
    if (!preferences.isLoaded) return const SizedBox.shrink();
    return switch (preferences.style) {
      InterfaceStyle.original => YomaShell(
        key: const ValueKey(InterfaceStyle.original),
        animeControllerOf: _animeController,
      ),
      InterfaceStyle.nexus => NexusShell(
        key: const ValueKey(InterfaceStyle.nexus),
        animeControllerOf: _animeController,
      ),
    };
  }
}
