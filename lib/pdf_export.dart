import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';

Future<String?> exportChatToPdf(List<Map<String, dynamic>> chatHistory) async {
  try {
    // 1. Ejecutamos la generación pesada en un hilo de fondo (isolate)
    final bytes = await compute(_generatePdfBytes, chatHistory);

    final nombreArchivo = 'Reporte_Microscopio_${DateTime.now().millisecondsSinceEpoch}';

    // 2. Guardar archivo local en documentos de la app (acceso directo garantizado)
    final appDir = await getApplicationDocumentsDirectory();
    final archivoLocal = File('${appDir.path}/$nombreArchivo.pdf');
    await archivoLocal.writeAsBytes(bytes, flush: true);

    // 3. Intentar copiar también a la carpeta pública de Descargas si está disponible
    try {
      final downloadDir = Directory('/storage/emulated/0/Download');
      if (await downloadDir.exists()) {
        final publicFile = File('${downloadDir.path}/$nombreArchivo.pdf');
        await publicFile.writeAsBytes(bytes, flush: true);
      }
    } catch (_) {
      // Ignorar si el sistema tiene restricciones de Scoped Storage
    }

    // 4. Abrir el visor de PDF inmediatamente en pantalla
    final openResult = await OpenFilex.open(archivoLocal.path, type: 'application/pdf');
    if (openResult.type != ResultType.done) {
      await OpenFilex.open(archivoLocal.path);
    }

    return archivoLocal.path;
  } catch (e) {
    debugPrint('Error al exportar PDF: $e');
    rethrow;
  }
}

// Función estática superior requerida por `compute`
Future<Uint8List> _generatePdfBytes(List<Map<String, dynamic>> chatHistory) async {
  final pdf = pw.Document();

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (pw.Context context) {
        return [
          // Encabezado
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Reporte de Laboratorio', 
                  style: pw.TextStyle(fontSize: 28, fontWeight: pw.FontWeight.bold, color: PdfColors.deepPurple)),
                pw.Text('Microscopio AI Multimodal', 
                  style: pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
                pw.SizedBox(height: 8),
                pw.Text('Fecha: ${DateTime.now().toString().split('.')[0]}', 
                  style: const pw.TextStyle(fontSize: 12)),
              ],
            ),
          ),
          pw.SizedBox(height: 20),
          
          // Contenido del Chat
          ...chatHistory.map((msg) {
            final isUser = msg["isUser"] as bool;
            final text = msg["text"] as String;
            
            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 16),
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: isUser ? PdfColors.grey100 : PdfColors.deepPurple50,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                border: pw.Border.all(color: isUser ? PdfColors.grey300 : PdfColors.deepPurple200),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    isUser ? 'Investigador:' : 'Análisis IA:',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold, 
                      fontSize: 12, 
                      color: isUser ? PdfColors.grey700 : PdfColors.deepPurple700
                    ),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    text, 
                    style: const pw.TextStyle(fontSize: 14, lineSpacing: 1.5),
                  ),
                ],
              ),
            );
          }),
        ];
      },
    ),
  );

  return pdf.save();
}
