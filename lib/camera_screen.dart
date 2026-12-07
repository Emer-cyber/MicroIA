import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:path_provider/path_provider.dart';
import 'gemini_analysis.dart';
import 'pdf_export.dart';
import 'historial_service.dart';
import 'ble_microscope_service.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  List<CameraDescription>? _cameras;
  List<CameraDescription> _backCameras = [];
  int _selectedCameraIndex = 0;
  bool _isInitialized = false;
  bool _isAnalyzing = false;
  String? _cameraError;

  // Variables para control manual (Hardware)
  double _minAvailableExposureOffset = 0.0;
  double _maxAvailableExposureOffset = 0.0;
  double _currentExposureOffset = 0.0;
  bool _isFocusLocked = true;
  bool _isCalibratingFocus = false;

  // Indicador de Tap-to-Focus
  Offset? _focusPointPosition;
  bool _showFocusIndicator = false;

  // Variables para Zoom Digital
  double _minAvailableZoom = 1.0;
  double _maxAvailableZoom = 1.0;
  double _currentZoomLevel = 1.0;
  double _baseZoomLevel = 1.0;

  ChatSession? _chatSession;
  final List<Map<String, dynamic>> _chatHistory = [];
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  MuestraHistorial? _muestraActual;
  final HistorialService _historialService = HistorialService();

  // Servicio BLE para control de iluminación del microscopio
  final BleMicroscopeService _bleService = BleMicroscopeService();
  bool _showIlluminationPanel = false;

  void _onBleUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _bleService.addListener(_onBleUpdate);
    _bleService.connectToMicroscope();
    _initCamera();
  }

  Future<void> _initCamera({int cameraIndex = 0}) async {
    try {
      _cameras = await availableCameras();
      if (!mounted) return;
      if (_cameras != null && _cameras!.isNotEmpty) {
        _backCameras = _cameras!.where(
          (c) => c.lensDirection == CameraLensDirection.back,
        ).toList();

        final camerasToUse = _backCameras.isNotEmpty ? _backCameras : _cameras!;
        _selectedCameraIndex = cameraIndex.clamp(0, camerasToUse.length - 1);
        final camera = camerasToUse[_selectedCameraIndex];

        if (_controller != null) {
          await _controller!.dispose();
        }

        // Usamos resolución 1080p (veryHigh) para conservar todo el detalle microscópico
        // pero con un peso de archivo optimizado que no satura la API de Gemini
        _controller = CameraController(
          camera,
          ResolutionPreset.veryHigh,
          enableAudio: false,
        );

        await _controller!.initialize();
        
        // Configuraciones específicas para el microscopio de hardware
        _minAvailableExposureOffset = await _controller!.getMinExposureOffset();
        _maxAvailableExposureOffset = await _controller!.getMaxExposureOffset();
        
        _minAvailableZoom = await _controller!.getMinZoomLevel();
        _maxAvailableZoom = await _controller!.getMaxZoomLevel();
        _currentZoomLevel = _minAvailableZoom;
        
        // Intentar bloquear el enfoque (para que se use la perilla física)
        try {
          await _controller!.setFocusMode(FocusMode.locked);
          _isFocusLocked = true;
        } catch (_) {
          // Algunos dispositivos no soportan el bloqueo de enfoque
        }

        if (mounted) {
          setState(() {
            _isInitialized = true;
          });
        }
      } else if (mounted) {
        setState(() => _cameraError = 'No se encontró una cámara disponible.');
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _cameraError =
              'No se pudo abrir la cámara. Revisa el permiso de cámara.',
        );
      }
    }
  }

  Future<void> _switchRearCamera() async {
    final camerasToUse = _backCameras.isNotEmpty ? _backCameras : (_cameras ?? []);
    if (camerasToUse.length <= 1) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Este celular solo reporta 1 cámara trasera.'),
            duration: Duration(seconds: 1),
          ),
        );
      }
      return;
    }

    final nextIndex = (_selectedCameraIndex + 1) % camerasToUse.length;
    setState(() {
      _isInitialized = false;
    });
    await _initCamera(cameraIndex: nextIndex);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('📷 Lente trasero ${nextIndex + 1} de ${camerasToUse.length} activado'),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _calibrarCentroYBloquear() async {
    if (_controller == null || !_controller!.value.isInitialized || _isCalibratingFocus) return;

    setState(() {
      _isCalibratingFocus = true;
    });

    try {
      const center = Offset(0.5, 0.5);
      if (_controller!.value.focusPointSupported) {
        await _controller!.setFocusPoint(center);
      }
      if (_controller!.value.exposurePointSupported) {
        await _controller!.setExposurePoint(center);
      }

      await _controller!.setFocusMode(FocusMode.auto);
      await Future.delayed(const Duration(milliseconds: 900));
      await _controller!.setFocusMode(FocusMode.locked);

      if (mounted) {
        setState(() {
          _isFocusLocked = true;
          _isCalibratingFocus = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🎯 Centro enfocado y bloqueado. Ahora ajusta tu perilla mecánica.'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.teal,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isCalibratingFocus = false;
        });
      }
    }
  }

  Future<void> _handleTapToFocus(Offset normalizedPoint, Offset screenPos) async {
    if (_controller == null || !_controller!.value.isInitialized) return;

    setState(() {
      _focusPointPosition = screenPos;
      _showFocusIndicator = true;
    });

    try {
      if (_controller!.value.focusPointSupported) {
        await _controller!.setFocusPoint(normalizedPoint);
      }
      if (_controller!.value.exposurePointSupported) {
        await _controller!.setExposurePoint(normalizedPoint);
      }

      if (_isFocusLocked) {
        await _controller!.setFocusMode(FocusMode.auto);
        Future.delayed(const Duration(milliseconds: 700), () async {
          if (mounted && _isFocusLocked) {
            try {
              await _controller!.setFocusMode(FocusMode.locked);
            } catch (_) {}
          }
        });
      }
    } catch (_) {}

    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() {
          _showFocusIndicator = false;
        });
      }
    });
  }

  bool _isVideoMode = false;
  bool _isRecording = false;

  Future<void> _captureAndAnalyze() async {
    if (_isAnalyzing ||
        _isRecording ||
        _controller == null ||
        !_controller!.value.isInitialized) {
      return;
    }

    setState(() {
      _isAnalyzing = true;
      _chatHistory.clear();
      _chatSession = null;
      _textController.clear();
      _muestraActual = null;
    });

    try {
      XFile mediaFile;
      String mimeType;
      String promptText;

      if (_isVideoMode) {
        setState(() => _isRecording = true);
        await _controller!.startVideoRecording();
        
        // Grabamos 4 segundos de la muestra en movimiento
        await Future.delayed(const Duration(seconds: 4));
        
        mediaFile = await _controller!.stopVideoRecording();
        setState(() => _isRecording = false);
        
        mimeType = 'video/mp4';
        promptText = videoAnalysisPrompt;
      } else {
        mediaFile = await _controller!.takePicture();
        mimeType = 'image/jpeg';
        promptText = sampleAnalysisPrompt;
      }

      // Guardar el archivo localmente para el historial
      final appDir = await getApplicationDocumentsDirectory();
      final extension = _isVideoMode ? '.mp4' : '.jpg';
      final fileName = '${DateTime.now().millisecondsSinceEpoch}$extension';
      final savedFile = await File(mediaFile.path).copy('${appDir.path}/$fileName');
      final bytes = await savedFile.readAsBytes();

      _muestraActual = MuestraHistorial(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        fecha: DateTime.now().toString().split('.')[0],
        rutaArchivo: savedFile.path,
        esVideo: _isVideoMode,
        titulo: 'Analizando...',
        mensajes: [],
      );

      final apiKey = dotenv.env['GEMINI_API_KEY']?.trim();
      if (apiKey == null || apiKey.isEmpty || apiKey == 'tu_clave_aqui') {
        _addMessageToChat(
          "Error: Por favor configura tu GEMINI_API_KEY en el archivo .env",
          isUser: false,
        );
        return;
      }

      final model = createMicroscopeModel(
        modelName: configuredGeminiModel(dotenv.env),
        apiKey: apiKey,
      );

      final chatSession = model.startChat();

      final content = Content.multi([
        TextPart(promptText),
        DataPart(mimeType, bytes),
      ]);

      GenerateContentResponse? response;
      Object? lastError;
      for (int attempt = 0; attempt < 2; attempt++) {
        try {
          response = await chatSession.sendMessage(content);
          break;
        } catch (e) {
          lastError = e;
          if (attempt == 0) {
            await Future.delayed(const Duration(seconds: 2));
          }
        }
      }

      if (response == null) {
        throw lastError ?? Exception('No se pudo obtener respuesta de Gemini');
      }
      final answer = response.text?.trim();
      if (answer == null || answer.isEmpty) {
        _addMessageToChat(
          'Gemini no devolvió un análisis. Intenta de nuevo.',
          isUser: false,
        );
        return;
      }
      if (!mounted) return;
      _chatSession = chatSession;
      _addMessageToChat(answer, isUser: false);
    } catch (e) {
      _addMessageToChat(
        'Error durante el análisis: ${geminiErrorMessage(e)}',
        isUser: false,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isAnalyzing = false;
          _isRecording = false;
        });
      }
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
      _chatHistory.add({"text": text, "isUser": isUser});
      
      // Guardar en el historial
      if (_muestraActual != null) {
        _muestraActual!.mensajes = List.from(_chatHistory);
        if (!isUser && _chatHistory.length == 1) {
          final lineas = text.split('\n');
          final tituloBruto = lineas.firstWhere((l) => l.trim().isNotEmpty, orElse: () => 'Muestra');
          // Quitar markdown como ** o #
          final tituloLimpio = tituloBruto.replaceAll(RegExp(r'[*#]'), '').trim();
          _muestraActual!.titulo = tituloLimpio.length > 35 ? '${tituloLimpio.substring(0, 35)}...' : tituloLimpio;
        }
        _historialService.guardarMuestra(_muestraActual!);
      }
    });
    // Hacer scroll automático al final
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget _buildIlluminationControl() {
    if (!_showIlluminationPanel) {
      // Botón cápsula compacto para no tapar la vista del microscopio
      return GestureDetector(
        onTap: () {
          setState(() => _showIlluminationPanel = true);
          if (!_bleService.isConnected && !_bleService.isScanning) {
            _bleService.connectToMicroscope();
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _bleService.isConnected
                  ? (_bleService.isLedOn ? Colors.amber : Colors.white38)
                  : Colors.blueAccent.withValues(alpha: 0.7),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _bleService.isConnected
                    ? (_bleService.isLedOn ? Icons.lightbulb : Icons.lightbulb_outline)
                    : Icons.bluetooth_searching,
                color: _bleService.isConnected
                    ? (_bleService.isLedOn ? Colors.amber : Colors.white60)
                    : Colors.blueAccent,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                _bleService.isConnected
                    ? (_bleService.isLedOn ? '${_bleService.brightness}%' : 'Luz OFF')
                    : (_bleService.isScanning ? 'Buscando...' : 'Conectar LED'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Panel expandido con controles de potencia y ON/OFF
    return Container(
      width: 230,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.8), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cabecera: Estado BLE y botón cerrar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    _bleService.isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                    color: _bleService.isConnected ? Colors.blueAccent : Colors.white38,
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _bleService.isConnected ? 'MicroIA Conectado' : 'Sin conexión BLE',
                    style: TextStyle(
                      color: _bleService.isConnected ? Colors.blueAccent : Colors.white60,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () => setState(() => _showIlluminationPanel = false),
                child: const Icon(Icons.close, color: Colors.white70, size: 18),
              ),
            ],
          ),
          const Divider(color: Colors.white24, height: 14),

          if (!_bleService.isConnected) ...[
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  _bleService.statusMessage,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: ElevatedButton.icon(
                onPressed: _bleService.isScanning ? null : () => _bleService.connectToMicroscope(),
                icon: _bleService.isScanning
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.bluetooth_searching, size: 14),
                label: Text(_bleService.isScanning ? 'Buscando...' : 'Vincular Microscopio'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ] else ...[
            // Switch ON/OFF
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      _bleService.isLedOn ? Icons.lightbulb : Icons.lightbulb_outline,
                      color: _bleService.isLedOn ? Colors.amber : Colors.white38,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _bleService.isLedOn ? 'LED Encendido' : 'LED Apagado',
                      style: TextStyle(
                        color: _bleService.isLedOn ? Colors.amber : Colors.white60,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                Switch(
                  value: _bleService.isLedOn,
                  activeThumbColor: Colors.amber,
                  activeTrackColor: Colors.amber.withValues(alpha: 0.4),
                  onChanged: (val) {
                    _bleService.setLedPower(val);
                  },
                ),
              ],
            ),

            const SizedBox(height: 2),

            // Slider de Brillo
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Potencia de luz:',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
                ),
                Text(
                  '${_bleService.brightness}%',
                  style: const TextStyle(
                    color: Colors.amber,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: Colors.amber,
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.amber,
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                value: _bleService.brightness.toDouble(),
                min: 0,
                max: 100,
                divisions: 100,
                onChanged: (val) {
                  _bleService.setBrightness(val.round());
                },
                onChangeEnd: (val) {
                  _bleService.sendFinalBrightness(val.round());
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _bleService.removeListener(_onBleUpdate);
    _controller?.dispose();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Cámara a pantalla completa
            SizedBox.expand(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black,
                ),
                clipBehavior: Clip.antiAlias,
                child: _cameraError != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _cameraError!,
                            style: const TextStyle(color: Colors.white),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : (!_isInitialized || _controller == null)
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (details) {
                              final relX = (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
                              final relY = (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);
                              _handleTapToFocus(Offset(relX, relY), details.localPosition);
                            },
                            onScaleStart: (details) {
                              _baseZoomLevel = _currentZoomLevel;
                            },
                            onScaleUpdate: (details) async {
                              final zoom = (_baseZoomLevel * details.scale)
                                  .clamp(_minAvailableZoom, _maxAvailableZoom);
                              if (_currentZoomLevel != zoom) {
                                setState(() {
                                  _currentZoomLevel = zoom;
                                });
                                await _controller!.setZoomLevel(zoom);
                              }
                            },
                            child: Stack(
                              children: [
                                // Vista Previa de la Cámara
                                SizedBox.expand(
                                  child: FittedBox(
                                    fit: BoxFit.cover,
                                    child: SizedBox(
                                      width: _controller!.value.previewSize?.height ?? 1,
                                      height: _controller!.value.previewSize?.width ?? 1,
                                      child: CameraPreview(_controller!),
                                    ),
                                  ),
                                ),

                                // Indicador visual de Tap-to-Focus
                                if (_showFocusIndicator && _focusPointPosition != null)
                                  Positioned(
                                    left: _focusPointPosition!.dx - 28,
                                    top: _focusPointPosition!.dy - 28,
                                    child: IgnorePointer(
                                      child: Container(
                                        width: 56,
                                        height: 56,
                                        decoration: BoxDecoration(
                                          border: Border.all(color: Colors.amber, width: 2),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Center(
                                          child: Icon(
                                            Icons.add,
                                            size: 16,
                                            color: Colors.amber,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                // Barra Superior: Bloqueo de Enfoque, Calibrar Centro y Selector de Lente
                                Positioned(
                                  top: 14,
                                  left: 14,
                                  right: 14,
                                  child: Row(
                                    children: [
                                      // Bloqueo / Desbloqueo de Enfoque
                                      IconButton(
                                        icon: Icon(
                                          _isFocusLocked ? Icons.lock : Icons.lock_open,
                                          color: _isFocusLocked ? Colors.amber : Colors.white,
                                          size: 20,
                                        ),
                                        tooltip: _isFocusLocked
                                            ? 'Enfoque bloqueado (modo perilla mecánica)'
                                            : 'Enfoque automático continuo',
                                        style: IconButton.styleFrom(
                                          backgroundColor: Colors.black54,
                                          padding: const EdgeInsets.all(8),
                                        ),
                                        onPressed: () async {
                                          setState(() {
                                            _isFocusLocked = !_isFocusLocked;
                                          });
                                          try {
                                            await _controller!.setFocusMode(
                                              _isFocusLocked ? FocusMode.locked : FocusMode.auto,
                                            );
                                          } catch (_) {}
                                        },
                                      ),
                                      const SizedBox(width: 8),

                                      // Botón de Calibrar y Bloquear al Centro
                                      ElevatedButton.icon(
                                        onPressed: _isCalibratingFocus ? null : _calibrarCentroYBloquear,
                                        icon: _isCalibratingFocus
                                            ? const SizedBox(
                                                width: 14,
                                                height: 14,
                                                child: CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.amber,
                                                ),
                                              )
                                            : const Icon(Icons.filter_center_focus, size: 16, color: Colors.amber),
                                        label: Text(
                                          _isCalibratingFocus ? 'Calibrando...' : 'Calibrar Centro',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.black54,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                        ),
                                      ),

                                      const Spacer(),

                                      // Selector de Cámaras Traseras (si tiene más de 1 lente)
                                      if ((_backCameras.length > 1) || ((_cameras?.length ?? 0) > 1))
                                        Container(
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          child: TextButton.icon(
                                            onPressed: _switchRearCamera,
                                            icon: const Icon(Icons.cameraswitch_outlined, color: Colors.amber, size: 16),
                                            label: Text(
                                              'Lente ${_selectedCameraIndex + 1}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            style: TextButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              minimumSize: Size.zero,
                                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),

                                // Control de Brillo (Exposición) con icono de Sol
                                Positioned(
                                  right: 8,
                                  top: 60,
                                  bottom: 160,
                                  child: Column(
                                    children: [
                                      const Icon(Icons.wb_sunny_outlined, color: Colors.amber, size: 16),
                                      Expanded(
                                        child: RotatedBox(
                                          quarterTurns: 3,
                                          child: SliderTheme(
                                            data: SliderTheme.of(context).copyWith(
                                              activeTrackColor: Colors.amber,
                                              inactiveTrackColor: Colors.white30,
                                              thumbColor: Colors.amber,
                                              trackHeight: 3,
                                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                            ),
                                            child: Slider(
                                              value: _currentExposureOffset,
                                              min: _minAvailableExposureOffset,
                                              max: _maxAvailableExposureOffset,
                                              onChanged: (value) async {
                                                setState(() {
                                                  _currentExposureOffset = value;
                                                });
                                                await _controller!.setExposureOffset(value);
                                              },
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                // Control Flotante de Iluminación Hardware (Microscopio ESP32 BLE)
                                Positioned(
                                  left: 12,
                                  top: 60,
                                  child: _buildIlluminationControl(),
                                ),

                                // Controles Inferiores: Zoom Presets, Foto/Video y Analizar
                                Positioned(
                                  bottom: 24,
                                  left: 0,
                                  right: 0,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Presets de Zoom para eliminar el viñeteado circular negro
                                      if (!_isAnalyzing && !_isRecording)
                                        Container(
                                          margin: const EdgeInsets.only(bottom: 8),
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              for (final z in [1.0, 1.5, 2.0, 3.0])
                                                if (z >= _minAvailableZoom && z <= _maxAvailableZoom)
                                                  GestureDetector(
                                                    onTap: () async {
                                                      setState(() => _currentZoomLevel = z);
                                                      try {
                                                        await _controller!.setZoomLevel(z);
                                                      } catch (_) {}
                                                    },
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                      margin: const EdgeInsets.symmetric(horizontal: 2),
                                                      decoration: BoxDecoration(
                                                        color: (_currentZoomLevel - z).abs() < 0.15
                                                            ? Colors.amber
                                                            : Colors.transparent,
                                                        borderRadius: BorderRadius.circular(15),
                                                      ),
                                                      child: Text(
                                                        '${z.toStringAsFixed(z.truncateToDouble() == z ? 0 : 1)}x',
                                                        style: TextStyle(
                                                          color: (_currentZoomLevel - z).abs() < 0.15
                                                              ? Colors.black
                                                              : Colors.white,
                                                          fontWeight: FontWeight.bold,
                                                          fontSize: 12,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                            ],
                                          ),
                                        ),

                                      // Toggle Foto / Video
                                      if (!_isAnalyzing && !_isRecording)
                                        Container(
                                          margin: const EdgeInsets.only(bottom: 10),
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              TextButton(
                                                onPressed: () => setState(() => _isVideoMode = false),
                                                style: TextButton.styleFrom(
                                                  foregroundColor: !_isVideoMode ? Colors.amber : Colors.white70,
                                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                                  minimumSize: Size.zero,
                                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                ),
                                                child: const Text('FOTO'),
                                              ),
                                              TextButton(
                                                onPressed: () => setState(() => _isVideoMode = true),
                                                style: TextButton.styleFrom(
                                                  foregroundColor: _isVideoMode ? Colors.amber : Colors.white70,
                                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                                  minimumSize: Size.zero,
                                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                ),
                                                child: const Text('VIDEO'),
                                              ),
                                            ],
                                          ),
                                        ),

                                      // Botón Principal
                                      ElevatedButton.icon(
                                        onPressed: (_isAnalyzing || _isRecording) ? null : _captureAndAnalyze,
                                        icon: _isAnalyzing
                                            ? const SizedBox(
                                                width: 20,
                                                height: 20,
                                                child: CircularProgressIndicator(
                                                  color: Colors.white,
                                                  strokeWidth: 2,
                                                ),
                                              )
                                            : Icon(_isVideoMode ? Icons.videocam : Icons.document_scanner),
                                        label: Text(
                                          _isAnalyzing
                                              ? "Analizando..."
                                              : _isRecording
                                                  ? "Grabando (4s)..."
                                                  : (_isVideoMode ? "Grabar Video" : "Analizar Muestra"),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 24,
                                            vertical: 16,
                                          ),
                                          backgroundColor: _isRecording ? Colors.red : Colors.deepPurple,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(30),
                                          ),
                                          elevation: 5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),

            // Botón flotante para abrir el chat de análisis
            Positioned(
              bottom: 24,
              right: 16,
              child: FloatingActionButton(
                heroTag: 'chatFab',
                backgroundColor: _chatHistory.isNotEmpty
                    ? Colors.deepPurple
                    : Colors.grey[700],
                onPressed: () => _mostrarChatBottomSheet(context),
                child: Badge(
                  isLabelVisible: _chatHistory.isNotEmpty,
                  label: Text(
                    '${_chatHistory.where((m) => !(m["isUser"] as bool)).length}',
                    style: const TextStyle(fontSize: 10),
                  ),
                  child: const Icon(
                    Icons.chat_bubble_outline,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _mostrarChatBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (builderContext, setSheetState) {
            // Sincronizar el estado del sheet cuando cambia el chat
            return DraggableScrollableSheet(
              initialChildSize: 0.75,
              minChildSize: 0.4,
              maxChildSize: 0.95,
              builder: (_, scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Column(
                    children: [
                      // Barra de arrastre
                      Container(
                        margin: const EdgeInsets.only(top: 12, bottom: 8),
                        height: 5,
                        width: 50,
                        decoration: BoxDecoration(
                          color: Colors.grey[300],
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      // Título y botón PDF
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const SizedBox(width: 40),
                            const Text(
                              "Informe y Análisis",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Colors.deepPurple,
                              ),
                            ),
                            if (_chatHistory.isNotEmpty)
                              IconButton(
                                icon: const Icon(Icons.picture_as_pdf, color: Colors.deepPurple),
                                tooltip: 'Descargar Reporte en PDF',
                                onPressed: () async {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Generando y abriendo PDF...')),
                                  );
                                  try {
                                    final ruta = await exportChatToPdf(_chatHistory);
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
                            else
                              const SizedBox(width: 40),
                          ],
                        ),
                      ),

                      const Divider(height: 1),

                      // Contenido del chat o mensaje vacío
                      Expanded(
                        child: _chatHistory.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.camera_alt_outlined,
                                        size: 64, color: Colors.grey[300]),
                                    const SizedBox(height: 16),
                                    Text(
                                      'No hay ninguna foto tomada',
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: Colors.grey[500],
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Captura una imagen para iniciar\nel análisis con IA',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey[400],
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                controller: scrollController,
                                padding: const EdgeInsets.all(16),
                                itemCount: _chatHistory.length,
                                itemBuilder: (context, index) {
                                  final msg = _chatHistory[index];
                                  final isUser = msg["isUser"];
                                  return Align(
                                    alignment: isUser
                                        ? Alignment.centerRight
                                        : Alignment.centerLeft,
                                    child: Container(
                                      margin: const EdgeInsets.only(bottom: 12),
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: isUser
                                            ? Colors.deepPurple[50]
                                            : Colors.grey[100],
                                        borderRadius: BorderRadius.circular(20)
                                            .copyWith(
                                              bottomRight: isUser
                                                  ? const Radius.circular(4)
                                                  : null,
                                              bottomLeft: !isUser
                                                  ? const Radius.circular(4)
                                                  : null,
                                            ),
                                        border: isUser
                                            ? Border.all(
                                                color: Colors.deepPurple.shade100,
                                              )
                                            : Border.all(color: Colors.grey.shade200),
                                      ),
                                      child: Text(
                                        msg["text"],
                                        style: TextStyle(
                                          color: isUser
                                              ? Colors.deepPurple[900]
                                              : Colors.black87,
                                          fontSize: 15,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),

                      // Input de texto para preguntas de seguimiento
                      if (_chatSession != null)
                        Container(
                          padding: const EdgeInsets.all(16.0).copyWith(top: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 10,
                                offset: const Offset(0, -5),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  enabled: !_isAnalyzing,
                                  controller: _textController,
                                  decoration: InputDecoration(
                                    hintText:
                                        "Pregunta algo más sobre la muestra...",
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(25),
                                      borderSide: BorderSide.none,
                                    ),
                                    filled: true,
                                    fillColor: Colors.grey[100],
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 14,
                                    ),
                                  ),
                                  onSubmitted: (_) {
                                    _sendFollowUpQuestion();
                                    setSheetState(() {});
                                  },
                                ),
                              ),
                              const SizedBox(width: 12),
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: Colors.deepPurple,
                                child: IconButton(
                                  icon: const Icon(
                                    Icons.send_rounded,
                                    color: Colors.white,
                                  ),
                                  onPressed: _isAnalyzing
                                      ? null
                                      : () {
                                          _sendFollowUpQuestion();
                                          setSheetState(() {});
                                        },
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

