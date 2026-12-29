import 'dart:io';

import 'package:asend/backup/services/backup_files.dart';
import 'package:asend/settings/services/app_settings_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Copia de seguridad de la app: guardarla en el dispositivo, enviarla
/// por otra app e importarla.
class BackupService {
  static const String _prefijo = 'asend_copia_';

  /// Resultado de la importación hecha en este arranque: null si no hubo,
  /// true si se aplicó y false si falló.
  static bool? _resultado;

  /// Devuelve el resultado una sola vez, para avisarlo en el inicio.
  static bool? tomarResultado() {
    final resultado = _resultado;
    _resultado = null;
    return resultado;
  }

  /// Aplica la importación pendiente. Va antes de abrir cualquier caja.
  static Future<void> aplicarPendiente() async {
    try {
      _resultado = await BackupFiles.aplicarPendiente(await _datos());
    } catch (e) {
      debugPrint('❌ Error al aplicar la copia: $e');
      _resultado = false;
    }
  }

  /// Guarda la copia donde el usuario elija. Devuelve false si cancela.
  static Future<bool> guardarEnDispositivo() async {
    final ahora = DateTime.now();
    final bytes = await BackupFiles.generar(await _datos(), ahora);

    final destino = await FilePicker.saveFile(
      fileName: _nombreArchivo(ahora),
      bytes: bytes,
      mimeType: 'application/zip',
    );
    if (destino == null) return false;

    await AppSettingsService.setUltimaCopia(ahora);
    return true;
  }

  /// Abre el menú de compartir de Android con la copia.
  /// Devuelve false si el usuario lo cierra sin elegir una app.
  static Future<bool> enviar() async {
    final ahora = DateTime.now();
    final bytes = await BackupFiles.generar(await _datos(), ahora);

    final temporal = await getTemporaryDirectory();
    await _borrarTemporales(temporal);
    final archivo = File('${temporal.path}/${_nombreArchivo(ahora)}');
    await archivo.writeAsBytes(bytes, flush: true);

    final resultado = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(archivo.path, mimeType: 'application/zip')],
        subject: 'Copia de seguridad de Asend',
      ),
    );
    if (resultado.status == ShareResultStatus.dismissed) return false;

    await AppSettingsService.setUltimaCopia(ahora);
    return true;
  }

  /// Deja elegir un archivo y lo revisa. Devuelve null si cancela.
  ///
  /// Se muestran todos los archivos y no solo .zip, porque algunas apps
  /// guardan lo descargado sin indicar su tipo.
  static Future<BackupContent?> elegir() async {
    final archivo = await FilePicker.pickFile();
    if (archivo == null) return null;

    final Uint8List bytes = await archivo.readAsBytes();
    return BackupFiles.leer(bytes);
  }

  /// Deja la copia lista para aplicarse en el siguiente arranque.
  static Future<void> importar(BackupContent copia) async {
    await BackupFiles.dejarPendiente(await _datos(), copia);
  }

  /// Cierra la app por completo, para que al abrirla arranque de cero.
  static void cerrarApp() => exit(0);

  /// Carpeta donde Hive guarda las cajas.
  static Future<Directory> _datos() => getApplicationDocumentsDirectory();

  /// Nombre con fecha y hora, por ejemplo asend_copia_2026-12-26_0930.zip
  static String _nombreArchivo(DateTime f) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '$_prefijo${f.year}-${dos(f.month)}-${dos(f.day)}'
        '_${dos(f.hour)}${dos(f.minute)}.zip';
  }

  /// Quita las copias que quedaron de envíos anteriores.
  static Future<void> _borrarTemporales(Directory temporal) async {
    await for (final elemento in temporal.list(followLinks: false)) {
      if (elemento is File &&
          elemento.uri.pathSegments.last.startsWith(_prefijo)) {
        await elemento.delete();
      }
    }
  }
}
