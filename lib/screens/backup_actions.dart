import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../providers/chapter_read_provider.dart';
import '../providers/density_provider.dart';
import '../providers/favorites_provider.dart';
import '../providers/library_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/reader_settings_provider.dart';
import '../providers/source_provider.dart';
import '../providers/theme_accent_provider.dart';
import '../services/diagnostics.dart';
import '../utils/backup_service.dart';

// Copias de seguridad y diagnóstico. Los usan los ajustes de Original y los
// de Nexus.

/// Guarda una copia de seguridad en el archivo que elija el usuario.
Future<void> exportBackupFile(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final file = await BackupService.exportToFile();
    final saved = await FilePicker.platform.saveFile(
      dialogTitle: 'Guardar backup',
      fileName: p.basename(file.path),
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: await file.readAsBytes(),
    );
    if (context.mounted && saved != null) {
      messenger.showSnackBar(
        SnackBar(content: Text('Backup guardado en $saved')),
      );
    }
  } catch (error) {
    if (context.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text('No se pudo exportar: $error')),
      );
    }
  }
}

/// Restaura una copia (combinando o reemplazando) y recarga los datos.
Future<void> importBackupFile(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final library = context.read<LibraryProvider>();
  final favorites = context.read<FavoritesProvider>();
  final chapters = context.read<ChapterReadProvider>();
  final reader = context.read<ReaderSettingsProvider>();
  final source = context.read<SourceProvider>();
  final accent = context.read<ThemeAccentProvider>();
  final density = context.read<DensityProvider>();
  final profile = context.read<ProfileProvider>();
  try {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = picked?.files.single.path;
    if (path == null) return;
    final preview = await BackupService.preview(File(path));
    if (!context.mounted) return;
    final merge = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restaurar backup'),
        content: Text(preview.summary),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Reemplazar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Combinar'),
          ),
        ],
      ),
    );
    if (merge == null) return;
    final message = await BackupService.importFromFile(
      File(path),
      merge: merge,
    );
    await Future.wait([
      library.load(),
      favorites.load(),
      chapters.load(),
      reader.load(),
      source.load(),
      accent.load(),
      density.load(),
      profile.load(),
    ]);
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  } catch (error) {
    if (context.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text('No se pudo restaurar: $error')),
      );
    }
  }
}

/// Guarda el diagnóstico de la app en un archivo.
Future<void> exportDiagnosticsFile(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final content = await Diagnostics.export();
    await FilePicker.platform.saveFile(
      dialogTitle: 'Guardar diagnóstico',
      fileName: 'yomashi_diagnostics.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: utf8.encode(content),
    );
  } catch (error) {
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}
