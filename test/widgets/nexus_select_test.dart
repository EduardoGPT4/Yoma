import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yomashi/interfaces/nexus/nexus_select.dart';

class _Source extends ChangeNotifier {
  int shown = 0, progress = 0;
  void tick() {
    progress++;
    notifyListeners();
  }

  void change() {
    shown++;
    notifyListeners();
  }
}

void main() {
  testWidgets('NexusSelect solo reconstruye si cambia lo seleccionado', (
    tester,
  ) async {
    final source = _Source();
    addTearDown(source.dispose);
    var builds = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: NexusSelect(
          listenable: source,
          select: () => source.shown,
          builder: (context) {
            builds++;
            return Text('${source.shown}');
          },
        ),
      ),
    );
    expect(builds, 1);
    // Avisos que no cambian lo mostrado (como el progreso de descargas).
    for (var i = 0; i < 5; i++) {
      source.tick();
      await tester.pump();
    }
    expect(builds, 1);
    source.change();
    await tester.pump();
    expect(builds, 2);
    expect(find.text('1'), findsOneWidget);
  });
}
