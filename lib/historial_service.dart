import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class MuestraHistorial {
  final String id;
  final String fecha;
  final String rutaArchivo; // Ruta de la foto o video guardado
  final bool esVideo;
  String titulo;
  List<Map<String, dynamic>> mensajes;

  MuestraHistorial({
    required this.id,
    required this.fecha,
    required this.rutaArchivo,
    required this.esVideo,
    required this.titulo,
    required this.mensajes,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fecha': fecha,
        'rutaArchivo': rutaArchivo,
        'esVideo': esVideo,
        'titulo': titulo,
        'mensajes': mensajes,
      };

  factory MuestraHistorial.fromJson(Map<String, dynamic> json) {
    return MuestraHistorial(
      id: json['id'],
      fecha: json['fecha'],
      rutaArchivo: json['rutaArchivo'],
      esVideo: json['esVideo'] ?? false,
      titulo: json['titulo'],
      mensajes: List<Map<String, dynamic>>.from(json['mensajes']),
    );
  }
}

class HistorialService {
  static const String _key = 'historial_muestras';

  Future<List<MuestraHistorial>> obtenerHistorial() async {
    final prefs = await SharedPreferences.getInstance();
    final String? datosJson = prefs.getString(_key);
    
    if (datosJson == null) return [];
    
    final List<dynamic> decodificado = json.decode(datosJson);
    return decodificado.map((item) => MuestraHistorial.fromJson(item)).toList();
  }

  Future<void> guardarMuestra(MuestraHistorial nuevaMuestra) async {
    final prefs = await SharedPreferences.getInstance();
    final lista = await obtenerHistorial();
    
    // Si ya existe la actualizamos (ej. agregando nuevos mensajes al chat)
    final index = lista.indexWhere((m) => m.id == nuevaMuestra.id);
    if (index >= 0) {
      lista[index] = nuevaMuestra;
    } else {
      lista.insert(0, nuevaMuestra); // Las nuevas arriba
    }
    
    final String datosJson = json.encode(lista.map((m) => m.toJson()).toList());
    await prefs.setString(_key, datosJson);
  }

  Future<void> eliminarMuestra(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final lista = await obtenerHistorial();
    lista.removeWhere((m) => m.id == id);
    final String datosJson = json.encode(lista.map((m) => m.toJson()).toList());
    await prefs.setString(_key, datosJson);
  }
}
