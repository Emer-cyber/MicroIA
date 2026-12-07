import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'historial_service.dart';
import 'gemini_analysis.dart';
import 'pdf_export.dart';

class PantallaHistorialChat extends StatefulWidget {
  final MuestraHistorial muestra;

  const PantallaHistorialChat({super.key, required this.muestra});

  @override
  State<PantallaHistorialChat> createState() => _PantallaHistorialChatState();
}

class _PantallaHistorialChatState extends State<PantallaHistorialChat> {
  late MuestraHistorial _muestra;
  final HistorialService _historialService = HistorialService();
  ChatSession? _chatSession;
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isAnalyzing = false;
  bool _errorCargando = false;

  @override
  void initState() {
    super.initState();
    _muestra = widget.muestra;
    _reconstruirSesionDeChat();
  }

  Future<void> _reconstruirSesionDeChat() async {
    try {
      final apiKey = dotenv.env['GEMINI_API_KEY']?.trim();
      if (apiKey == null || apiKey.isEmpty) throw Exception('API KEY no configurada');

      final model = createMicroscopeModel(
        modelName: configuredGeminiModel(dotenv.env),
        apiKey: apiKey,
      );

      final bytes = await File(_muestra.rutaArchivo).readAsBytes();
      final mimeType = _muestra.esVideo ? 'video/mp4' : 'image/jpeg';
      final promptText = _muestra.esVideo ? videoAnalysisPrompt : sampleAnalysisPrompt;

      // Reconstruimos el historial de Gemini para el contexto
      List<Content> historialGemini = [];
      
      // El primer mensaje siempre fue la foto + prompt original
      historialGemini.add(Content('user', [
        TextPart(promptText),
        DataPart(mimeType, bytes),
      ]));

      // Ahora mapeamos el resto de los mensajes guardados (a partir del índice 1)
      if (_muestra.mensajes.isNotEmpty) {
        // La primera respuesta de la IA (índice 0 en _muestra.mensajes)
        historialGemini.add(Content('model', [TextPart(_muestra.mensajes[0]['text'])]));
        
        // El resto (preguntas y respuestas)
        for (int i = 1; i < _muestra.mensajes.length; i++) {
          final msg = _muestra.mensajes[i];
          final role = msg['isUser'] == true ? 'user' : 'model';
          historialGemini.add(Content(role, [TextPart(msg['text'])]));
        }
      }

      _chatSession = model.startChat(history: historialGemini);
      setState(() {});
      
      // Scroll al final inicial
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    } catch (e) {
      setState(() => _errorCargando = true);
    }
  }

  Future<void> _sendFollowUpQuestion() async {
    final text = _textController.text.trim();
    if (_isAnalyzing || text.isEmpty || _chatSession == null) return;

    _addMessageToChat(text, isUser: true);
    _textController.clear();

    setState(() => _isAnalyzing = true);

    try {
      final response = await _chatSession!.sendMessage(Content.text(text));
      _addMessageToChat(response.text ?? "Sin respuesta.", isUser: false);
    } catch (e) {
      _addMessageToChat('Error: ${geminiErrorMessage(e)}', isUser: false);
    } finally {
      if (mounted) {
        setState(() => _isAnalyzing = false);
      }
    }
  }

  void _addMessageToChat(String text, {required bool isUser}) {
    if (!mounted) return;
    setState(() {
      _muestra.mensajes.add({"text": text, "isUser": isUser});
      _historialService.guardarMuestra(_muestra);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_muestra.titulo, style: const TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Descargar Reporte a PDF',
            onPressed: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Generando y abriendo PDF...')),
              );
              try {
                final ruta = await exportChatToPdf(_muestra.mensajes);
                if (context.mounted && ruta != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('¡Reporte PDF abierto exitosamente!'),
                      duration: Duration(seconds: 3),
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error al generar PDF: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
          )
        ],
      ),
      backgroundColor: Colors.grey[100],
      body: Column(
        children: [
          // Visualizador de la muestra
          Container(
            width: double.infinity,
            height: 150,
            color: Colors.black,
            child: _muestra.esVideo 
                ? const Center(child: Icon(Icons.videocam, color: Colors.white, size: 48))
                : Image.file(
                    File(_muestra.rutaArchivo),
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: Colors.grey[900],
                      child: const Center(
                        child: Icon(Icons.broken_image, color: Colors.white54, size: 48),
                      ),
                    ),
                  ),
          ),
          
          // Historial de Chat
          Expanded(
            child: _errorCargando
                ? const Center(child: Text("Error al restaurar la sesión con Gemini."))
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _muestra.mensajes.length,
                    itemBuilder: (context, index) {
                      final msg = _muestra.mensajes[index];
                      final isUser = msg["isUser"];
                      return Align(
                        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isUser ? Colors.deepPurple[50] : Colors.white,
                            borderRadius: BorderRadius.circular(20).copyWith(
                              bottomRight: isUser ? const Radius.circular(4) : null,
                              bottomLeft: !isUser ? const Radius.circular(4) : null,
                            ),
                            border: Border.all(color: isUser ? Colors.deepPurple.shade100 : Colors.grey.shade300),
                          ),
                          child: Text(
                            msg["text"],
                            style: TextStyle(
                              color: isUser ? Colors.deepPurple[900] : Colors.black87,
                              fontSize: 15,
                              height: 1.4,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),

          // Input de texto
          Container(
            padding: const EdgeInsets.all(16.0).copyWith(top: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -5)),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    enabled: !_isAnalyzing && _chatSession != null,
                    controller: _textController,
                    decoration: InputDecoration(
                      hintText: "Pregunta más sobre esta muestra...",
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: BorderSide.none),
                      filled: true,
                      fillColor: Colors.grey[100],
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    ),
                    onSubmitted: (_) => _sendFollowUpQuestion(),
                  ),
                ),
                const SizedBox(width: 12),
                CircleAvatar(
                  radius: 24,
                  backgroundColor: _chatSession == null ? Colors.grey : Colors.deepPurple,
                  child: IconButton(
                    icon: _isAnalyzing 
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.send_rounded, color: Colors.white),
                    onPressed: _isAnalyzing || _chatSession == null ? null : _sendFollowUpQuestion,
                  ),
                ),
              ],
            ),
          )
        ],
      ),
    );
  }
}
