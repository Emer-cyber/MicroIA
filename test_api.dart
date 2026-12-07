import 'dart:io';

import 'package:google_generative_ai/google_generative_ai.dart';

import 'lib/gemini_analysis.dart';
import 'tool/gemini_environment.dart';

Future<void> main(List<String> args) async {
  try {
    final environment = readGeminiEnvironment();
    final modelName = configuredGeminiModel(environment);
    final model = createMicroscopeModel(
      apiKey: requireGeminiApiKey(environment),
      modelName: modelName,
    );
    // El icono permite comprobar imágenes sin enviar fotos privadas.
    final imagePath = args.isEmpty ? 'web/icons/Icon-192.png' : args.first;
    final mimeType = imagePath.toLowerCase().endsWith('.png')
        ? 'image/png'
        : 'image/jpeg';
    final bytes = await File(imagePath).readAsBytes();
    final chat = model.startChat();
    stdout.writeln('Probando imagen con $modelName...');
    final analysis = await chat.sendMessage(
      Content.multi([
        TextPart(
          '$sampleAnalysisPrompt\n'
          'Identificador de esta prueba: MICROSCOPIO_PRUEBA_42. Recuérdalo.',
        ),
        DataPart(mimeType, bytes),
      ]),
    );
    if (analysis.text?.trim().isNotEmpty != true) {
      throw StateError('Gemini no devolvió texto para la imagen.');
    }
    stdout.writeln('OK: análisis de imagen recibido.');
    final followUp = await chat.sendMessage(
      Content.text(
        '¿Cuál es el identificador de esta prueba? Responde solo el identificador.',
      ),
    );
    if (followUp.text?.contains('MICROSCOPIO_PRUEBA_42') != true ||
        chat.history.length != 4) {
      throw StateError('No se conservó el contexto de la muestra.');
    }
    stdout.writeln('OK: pregunta de seguimiento con contexto conservado.');
  } catch (error) {
    stderr.writeln('Prueba fallida: ${geminiErrorMessage(error)}');
    final key = readGeminiEnvironment()['GEMINI_API_KEY'];
    final detail = error.toString();
    stderr.writeln(
      'Diagnóstico (${error.runtimeType}): '
      '${key == null || key.isEmpty ? detail : detail.replaceAll(key, '[REDACTED]')}',
    );
    exitCode = 1;
  }
}
