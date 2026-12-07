import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:innovacion/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/camera'),
          (call) async => call.method == 'availableCameras' ? [] : null,
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/camera'),
          null,
        );
  });
  testWidgets('La pantalla de muestras carga sin una cámara disponible', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Informe y Análisis'), findsOneWidget);
    expect(find.textContaining('Captura una imagen'), findsOneWidget);
    expect(find.textContaining('No se encontró una cámara'), findsOneWidget);
    expect(find.text('Pregunta algo más sobre la muestra...'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
