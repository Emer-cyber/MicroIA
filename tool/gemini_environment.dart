import 'dart:io';

// Las herramientas de consola no pueden cargar flutter_dotenv (depende de Flutter).
Map<String, String> readGeminiEnvironment() {
  final environment = <String, String>{};
  final file = File('.env');
  if (file.existsSync()) {
    for (final line in file.readAsLinesSync()) {
      final trimmed = line.trim();
      final separator = trimmed.indexOf('=');
      if (trimmed.startsWith('#') || separator < 1) continue;
      final name = trimmed.substring(0, separator).trim();
      var value = trimmed.substring(separator + 1).trim();
      if (value.length >= 2 &&
          ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'")))) {
        value = value.substring(1, value.length - 1);
      }
      environment[name] = value;
    }
  }
  environment.addAll(Platform.environment);
  return environment;
}

String requireGeminiApiKey(Map<String, String> environment) {
  final key = environment['GEMINI_API_KEY']?.trim();
  if (key == null || key.isEmpty || key == 'tu_clave_aqui') {
    throw StateError('Configura GEMINI_API_KEY en .env.');
  }
  return key;
}
