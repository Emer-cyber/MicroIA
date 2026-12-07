import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class BleMicroscopeService extends ChangeNotifier {
  // Patrón Singleton para acceso global sencillo
  static final BleMicroscopeService _instance = BleMicroscopeService._internal();
  factory BleMicroscopeService() => _instance;
  BleMicroscopeService._internal();

  // UUIDs oficiales de MicroIA (coincidentes con el firmware ESP32)
  static const String deviceName = 'MicroIA-Microscopio';
  static final Guid serviceUuid = Guid('4fafc201-1fb5-459e-8fcc-c5c9c331914b');
  static final Guid powerCharUuid = Guid('1c95d5e3-d8f7-413a-bf3d-7a2e5d7be87e');
  static final Guid brightnessCharUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a8');

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _powerChar;
  BluetoothCharacteristic? _brightnessChar;

  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<List<int>>? _powerSub;
  StreamSubscription<List<int>>? _brightSub;

  bool _isScanning = false;
  bool _isConnected = false;
  bool _isLedOn = true;
  int _brightness = 50; // 0 a 100%
  String _statusMessage = 'Microscopio desconectado';

  // Getters para la interfaz de usuario
  bool get isScanning => _isScanning;
  bool get isConnected => _isConnected;
  bool get isLedOn => _isLedOn;
  int get brightness => _brightness;
  String get statusMessage => _statusMessage;
  BluetoothDevice? get connectedDevice => _connectedDevice;

  // Iniciar escaneo y conexión automática al microscopio
  Future<void> connectToMicroscope() async {
    if (_isConnected || _isScanning) return;

    try {
      _isScanning = true;
      _statusMessage = 'Buscando microscopio MicroIA...';
      notifyListeners();

      // Verificar si Bluetooth está encendido
      final adapterState = await FlutterBluePlus.adapterState.first;
      if (adapterState != BluetoothAdapterState.on) {
        _isScanning = false;
        _statusMessage = 'Por favor activa el Bluetooth del celular';
        notifyListeners();
        return;
      }

      // Escuchar resultados del escaneo
      _scanSub?.cancel();
      _scanSub = FlutterBluePlus.scanResults.listen((results) async {
        for (final r in results) {
          final name = r.device.platformName.isNotEmpty ? r.device.platformName : r.advertisementData.advName;
          final cleanName = name.toLowerCase().trim();

          // Coincidencia por nombre (MicroIA / microscopio) o por UUID del servicio
          if (cleanName.contains('microia') ||
              cleanName.contains('microscopio') ||
              r.advertisementData.serviceUuids.contains(serviceUuid)) {
            // ¡Dispositivo encontrado! Detener escaneo e iniciar conexión directa
            debugPrint('[BLE] Encontrado dispositivo MicroIA: $name (${r.device.remoteId})');
            await FlutterBluePlus.stopScan();
            _isScanning = false;
            _statusMessage = 'Conectando con $name...';
            notifyListeners();
            await _connectToDevice(r.device);
            break;
          }
        }
      });

      // Escaneo amplio sin filtro estricto de UUID para evitar que el hardware
      // de Android descarte el paquete de anuncio del ESP32
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 15),
        androidCheckLocationServices: false,
      );
    } catch (e) {
      _isScanning = false;
      _statusMessage = 'Error al escanear: $e';
      notifyListeners();
    }
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    try {
      _connectedDevice = device;
      await device.connect(license: License.nonprofit, autoConnect: false);

      _connSub?.cancel();
      _connSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.connected) {
          _isConnected = true;
          _statusMessage = 'Conectado a MicroIA';
          notifyListeners();
        } else if (state == BluetoothConnectionState.disconnected) {
          _cleanupConnection();
          _statusMessage = 'Desconectado de MicroIA';
          notifyListeners();
        }
      });

      // Descubrir servicios y características
      final services = await device.discoverServices();
      for (final service in services) {
        if (service.uuid == serviceUuid) {
          for (final char in service.characteristics) {
            if (char.uuid == powerCharUuid) {
              _powerChar = char;
              await _subscribeToPowerNotifications(char);
            } else if (char.uuid == brightnessCharUuid) {
              _brightnessChar = char;
              await _subscribeToBrightnessNotifications(char);
            }
          }
        }
      }

      _isConnected = true;
      _statusMessage = 'Iluminación conectada y lista';
      notifyListeners();
    } catch (e) {
      _cleanupConnection();
      _statusMessage = 'Fallo al conectar: $e';
      notifyListeners();
    }
  }

  Future<void> _subscribeToPowerNotifications(BluetoothCharacteristic char) async {
    try {
      await char.setNotifyValue(true);
      _powerSub?.cancel();
      _powerSub = char.onValueReceived.listen((value) {
        if (value.isNotEmpty) {
          final newState = (value[0] == 1 || value[0] == 49); // 1 o '1'
          if (_isLedOn != newState) {
            _isLedOn = newState;
            notifyListeners();
          }
        }
      });
    } catch (e) {
      debugPrint('Error en notify power: $e');
    }
  }

  Future<void> _subscribeToBrightnessNotifications(BluetoothCharacteristic char) async {
    try {
      await char.setNotifyValue(true);
      _brightSub?.cancel();
      _brightSub = char.onValueReceived.listen((value) {
        if (value.isNotEmpty) {
          final newBright = value[0].clamp(0, 100);
          if (_brightness != newBright) {
            _brightness = newBright;
            notifyListeners();
          }
        }
      });
    } catch (e) {
      debugPrint('Error en notify brightness: $e');
    }
  }

  // Enviar comando para encender o apagar el LED
  Future<void> setLedPower(bool on) async {
    _isLedOn = on;
    notifyListeners();

    if (_powerChar != null && _isConnected) {
      try {
        final byteVal = on ? 1 : 0;
        await _powerChar!.write([byteVal], withoutResponse: false);
      } catch (e) {
        debugPrint('Error al enviar estado LED vía BLE: $e');
      }
    }
  }

  DateTime _lastSendTime = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isWriting = false;

  // Enviar comando para regular el nivel de brillo (0 a 100%) con control de flujo
  Future<void> setBrightness(int percent) async {
    final clamped = percent.clamp(0, 100);
    _brightness = clamped;
    if (_brightness > 0 && !_isLedOn) {
      _isLedOn = true;
    }
    notifyListeners();

    if (_brightnessChar != null && _isConnected) {
      final now = DateTime.now();
      if (now.difference(_lastSendTime).inMilliseconds < 60) {
        return;
      }
      _lastSendTime = now;

      if (_isWriting) return;
      _isWriting = true;

      try {
        await _brightnessChar!.write([clamped], withoutResponse: false);
      } catch (e) {
        debugPrint('Error al enviar brillo vía BLE: $e');
      } finally {
        _isWriting = false;
      }
    }
  }

  // Envío garantizado al soltar el control deslizante
  Future<void> sendFinalBrightness(int percent) async {
    final clamped = percent.clamp(0, 100);
    _brightness = clamped;
    notifyListeners();

    if (_brightnessChar != null && _isConnected) {
      try {
        await _brightnessChar!.write([clamped], withoutResponse: false);
      } catch (e) {
        debugPrint('Error al enviar brillo final vía BLE: $e');
      }
    }
  }

  // Desconectar manualmente
  Future<void> disconnect() async {
    try {
      await FlutterBluePlus.stopScan();
      if (_connectedDevice != null) {
        await _connectedDevice!.disconnect();
      }
    } catch (_) {}
    _cleanupConnection();
    _statusMessage = 'Desconectado';
    notifyListeners();
  }

  void _cleanupConnection() {
    _isConnected = false;
    _isScanning = false;
    _powerSub?.cancel();
    _brightSub?.cancel();
    _connSub?.cancel();
    _scanSub?.cancel();
    _powerChar = null;
    _brightnessChar = null;
    _connectedDevice = null;
  }

  @override
  void dispose() {
    disconnect();
    super.dispose();
  }
}
