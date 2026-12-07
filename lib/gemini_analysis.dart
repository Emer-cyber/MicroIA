import 'dart:io';

import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;

const defaultGeminiModel = 'gemini-3.5-flash-lite';
const sampleAnalysisPrompt =
    '''Analiza la imagen de esta muestra y responde en español con estos apartados:
1. Identificación probable y grado de certeza.
2. Información general.
3. Componentes o estructuras observables y composición conocida de la identificación probable.
4. Ventajas o usos.
5. Desventajas o riesgos.
6. Qué observaciones adicionales ayudarían a confirmar la identificación.
Si algún apartado no aplica, indícalo.''';

const videoAnalysisPrompt =
    '''Analiza el video de esta muestra microscópica y responde en español con estos apartados:
1. Identificación probable de los organismos o proceso.
2. Descripción del movimiento o comportamiento dinámico observado.
3. Componentes o estructuras observables.
4. Conclusiones sobre la actividad (¿Están vivos? ¿Es una reacción química?).
Si algún apartado no aplica, indícalo.''';

String configuredGeminiModel(Map<String, String> environment) {
  final configured = environment['GEMINI_MODEL']?.trim();
  return configured == null || configured.isEmpty
      ? defaultGeminiModel
      : configured;
}

GenerativeModel createMicroscopeModel({
  required String apiKey,
  String modelName = defaultGeminiModel,
  http.Client? httpClient,
}) {
  return GenerativeModel(
    model: modelName,
    apiKey: apiKey,
    httpClient: httpClient,
    systemInstruction: Content.system(
      'Eres un asistente educativo para observar muestras con una cámara o '
      'microscopio. Responde en español. Distingue lo visible en la imagen o video de '
      'las hipótesis y del conocimiento general. No inventes componentes, '
      'especies ni movimientos que el archivo multimedia no permita confirmar. '
      'Si el archivo no permite identificar la muestra, explícalo y pide mejor '
      'enfoque o iluminación. Mantén el contexto de la '
      'muestra al responder preguntas de seguimiento.',
    ),
  );
}

String geminiErrorMessage(Object error) {
  if (error is InvalidApiKey) {
    return 'La clave de Gemini no es válida. Revisa GEMINI_API_KEY en .env y genera el APK nuevamente.';
  }
  if (error is SocketException || error is http.ClientException) {
    return 'No se pudo conectar con Gemini. Revisa tu conexión a Internet e intenta nuevamente.';
  }
  if (error is UnsupportedUserLocation) {
    return 'Gemini no está disponible en la ubicación de esta conexión.';
  }
  if (error is GenerativeAIException) {
    final message = error.message.toLowerCase();
    if (message.contains('503') ||
        message.contains('high demand') ||
        message.contains('unavailable') ||
        message.contains('overloaded')) {
      return 'Gemini está temporalmente saturado. Espera unos momentos e intenta analizar la muestra nuevamente.';
    }
    if (message.contains('not found') ||
        message.contains('no longer available') ||
        message.contains('not supported for generatecontent')) {
      return 'El modelo de Gemini configurado no está disponible. Revisa GEMINI_MODEL en .env y genera el APK nuevamente.';
    }
    if (message.contains('quota') ||
        message.contains('resource_exhausted') ||
        message.contains('rate limit') ||
        message.contains('429')) {
      return 'Se alcanzó el límite de uso de Gemini. Espera e intenta nuevamente; si persiste, revisa la cuota del proyecto en Google AI Studio.';
    }
    if (message.contains('permission') || message.contains('403')) {
      return 'La clave no tiene permiso para usar Gemini. Revisa las restricciones de la clave y el acceso del proyecto.';
    }
  }
  return 'No se pudo completar la respuesta de Gemini. Intenta nuevamente.';
}
