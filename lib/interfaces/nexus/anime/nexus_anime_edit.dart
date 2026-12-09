import 'package:flutter/material.dart';

import '../../../features/anime/data/anime_controller.dart';
import '../../../features/anime/models/anime_models.dart';
import '../design/nexus_tokens.dart';

/// Estado, puntuación, favorito y notas de un anime de la biblioteca. Son
/// los mismos campos que la biblioteca de YomaTV; si aún no está guardado,
/// «Guardar» lo añade. La usan la Biblioteca y la ficha de Nexus.
Future<void> nexusEditAnime(
  BuildContext context,
  AnimeController app,
  AnimeTitle anime,
) async {
  final row = app.saved[anime.slug] ?? const <String, dynamic>{};
  final saved = app.isSaved(anime.slug);
  var status = '${row['status'] ?? 'planned'}';
  var score = animeInt(row['score']).clamp(0, 10).toDouble();
  var favorite = row['favorite'] == true;
  final notes = TextEditingController(text: '${row['notes'] ?? ''}');
  const labels = {
    'planned': 'Pendiente',
    'watching': 'Viendo',
    'completed': 'Completado',
    'paused': 'En pausa',
    'dropped': 'Abandonado',
  };
  final action = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          NexusSpacing.xl,
          0,
          NexusSpacing.xl,
          NexusSpacing.xl + MediaQuery.viewInsetsOf(sheet).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                anime.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              const SizedBox(height: NexusSpacing.lg),
              Text('Estado', style: Theme.of(sheet).textTheme.labelLarge),
              const SizedBox(height: NexusSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final value in ['planned', 'watching'])
                    ChoiceChip(
                      label: Text(labels[value]!),
                      selected: status == value,
                      onSelected: (_) => set(() => status = value),
                    ),
                  // Un estado anterior se conserva hasta elegir otro, como
                  // en YomaTV; ya no se ofrece.
                  if (status != 'planned' && status != 'watching')
                    ChoiceChip(
                      label: Text(labels[status] ?? status),
                      selected: true,
                      onSelected: (_) {},
                    ),
                ],
              ),
              const SizedBox(height: NexusSpacing.lg),
              Text(
                score == 0 ? 'Sin puntuación' : 'Puntuación: ${score.toInt()}',
                style: Theme.of(sheet).textTheme.labelLarge,
              ),
              Slider(
                value: score,
                max: 10,
                divisions: 10,
                label: score == 0 ? 'Sin puntuación' : '${score.toInt()}',
                onChanged: (v) => set(() => score = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Favorito'),
                value: favorite,
                onChanged: (v) => set(() => favorite = v),
              ),
              TextField(
                controller: notes,
                maxLines: 3,
                maxLength: 4000,
                decoration: const InputDecoration(labelText: 'Notas'),
              ),
              const SizedBox(height: NexusSpacing.sm),
              Text(
                'Se guarda en Yoma y en tu cuenta. MyAnimeList recibe los '
                'episodios que ves, no esta puntuación.',
                style: Theme.of(sheet).textTheme.bodySmall,
              ),
              const SizedBox(height: NexusSpacing.lg),
              FilledButton(
                onPressed: () => Navigator.pop(sheet, 'save'),
                child: const Text('Guardar'),
              ),
              if (saved)
                TextButton(
                  onPressed: () => Navigator.pop(sheet, 'remove'),
                  child: const Text('Quitar de la biblioteca'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  final text = notes.text;
  notes.dispose();
  if (action == 'save') {
    await app.updateLibrary(
      anime,
      savedValue: true,
      status: status,
      score: score.toInt(),
      favorite: favorite,
      notes: text,
    );
  } else if (action == 'remove') {
    await app.updateLibrary(anime, savedValue: false, favorite: false);
  }
}
