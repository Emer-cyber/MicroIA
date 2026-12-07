import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'tool/gemini_environment.dart';

Future<void> main() async {
  final client = http.Client();
  try {
    final key = requireGeminiApiKey(readGeminiEnvironment());
    String? pageToken;
    do {
      final uri = Uri.https(
        'generativelanguage.googleapis.com',
        '/v1beta/models',
        {'pageSize': '1000', 'pageToken': ?pageToken},
      );
      final response = await client.get(uri, headers: {'x-goog-api-key': key});
      if (response.statusCode != 200) {
        stderr.writeln(
          'No se pudo consultar modelos: HTTP ${response.statusCode}.',
        );
        exitCode = 1;
        return;
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      for (final model in body['models'] as List<dynamic>? ?? []) {
        if ((model['supportedGenerationMethods'] as List<dynamic>? ?? [])
            .contains('generateContent')) {
          stdout.writeln(model['name']);
        }
      }
      pageToken = body['nextPageToken'] as String?;
    } while (pageToken != null);
  } catch (_) {
    stderr.writeln('No se pudo consultar modelos. Revisa .env y la conexión.');
    exitCode = 1;
  } finally {
    client.close();
  }
}
