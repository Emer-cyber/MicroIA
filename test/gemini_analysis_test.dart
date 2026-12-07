import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:innovacion/gemini_analysis.dart';

void main() {
  test('Usa Flash actual si no hay una configuración de modelo', () {
    expect(configuredGeminiModel({}), 'gemini-flash-latest');
    expect(
      configuredGeminiModel({'GEMINI_MODEL': '  '}),
      'gemini-flash-latest',
    );
    expect(
      configuredGeminiModel({'GEMINI_MODEL': ' gemini-3.8-flash '}),
      'gemini-3.8-flash',
    );
  });

  test(
    'Envía la imagen y conserva la muestra en la siguiente pregunta',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'role': 'model',
                  'parts': [
                    {'text': 'Respuesta de prueba'},
                  ],
                },
                'finishReason': 'STOP',
              },
            ],
          }),
          200,
        );
      });
      addTearDown(client.close);
      final chat = createMicroscopeModel(
        apiKey: 'test-key',
        httpClient: client,
      ).startChat();
      await chat.sendMessage(
        Content.multi([
          TextPart(sampleAnalysisPrompt),
          DataPart('image/jpeg', Uint8List.fromList([1, 2, 3])),
        ]),
      );
      await chat.sendMessage(Content.text('¿Qué contiene?'));

      expect(
        requests.first.url.path,
        '/v1beta/models/gemini-flash-latest:generateContent',
      );
      final first = jsonDecode(requests.first.body) as Map<String, dynamic>;
      final second = jsonDecode(requests.last.body) as Map<String, dynamic>;
      expect(first['systemInstruction'], isNotNull);
      expect(
        first['contents'][0]['parts'][1]['inlineData']['mimeType'],
        'image/jpeg',
      );
      expect(first['contents'][0]['parts'][1]['inlineData']['data'], 'AQID');
      expect(second['contents'].length, 3);
      expect(second['contents'][0], first['contents'][0]);
      expect(second['contents'][2]['parts'][0]['text'], '¿Qué contiene?');
      expect(chat.history.length, 4);
    },
  );

  test('Un 404 da una indicación útil para cambiar el modelo', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {
            'code': 404,
            'message': 'models/old-model is not found',
            'status': 'NOT_FOUND',
          },
        }),
        404,
      ),
    );
    addTearDown(client.close);
    final chat = createMicroscopeModel(
      apiKey: 'test-key',
      httpClient: client,
    ).startChat();
    try {
      await chat.sendMessage(Content.text('Analiza'));
      fail('La petición debía fallar.');
    } on GenerativeAIException catch (error) {
      expect(geminiErrorMessage(error), contains('GEMINI_MODEL'));
      expect(chat.history, isEmpty);
    }
  });

  test('Distingue cuota y clave inválida sin mostrar detalles internos', () {
    expect(
      geminiErrorMessage(
        ServerException('This model is experiencing high demand. 503'),
      ),
      contains('temporalmente saturado'),
    );
    expect(
      geminiErrorMessage(
        ServerException('This model is no longer available to new users.'),
      ),
      contains('GEMINI_MODEL'),
    );
    expect(
      geminiErrorMessage(ServerException('Quota exceeded: key=secret')),
      contains('límite de uso'),
    );
    expect(
      geminiErrorMessage(InvalidApiKey('secret')),
      contains('GEMINI_API_KEY'),
    );
    expect(geminiErrorMessage(Exception('secret')), isNot(contains('secret')));
  });
}
