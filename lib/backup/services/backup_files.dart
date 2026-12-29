import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Error de la copia de seguridad con un texto listo para mostrarse.
class BackupException implements Exception {
  final String mensaje;

  const BackupException(this.mensaje);

  @override
  String toString() => mensaje;
}

/// Una copia ya revisada, lista para importarse.
class BackupContent {
  final DateTime creada;
  final Map<String, Uint8List> archivos;

  const BackupContent({required this.creada, required this.archivos});
}

/// Trabajo con archivos de la copia de seguridad: arma el .zip, lo revisa
/// y cambia los datos de la app por los de la copia.
///
/// La copia lleva todos los archivos .hive de la app, así que cualquier
/// caja nueva entra sola sin tener que agregarla aquí.
class BackupFiles {
  /// Versión del formato de los datos. Se sube cuando una copia nueva ya
  /// no se pueda leer con una versión anterior de la app.
  static const int formato = 1;

  static const String _app = 'asend';
  static const String _indice = 'asend_copia.json';
  static const String _carpetaPendiente = 'importacion_pendiente';
  static const String _carpetaAnterior = 'datos_anteriores';
  static const String _marcaRespaldo = 'respaldo_listo';

  static final RegExp _nombreCaja = RegExp(r'^[a-z0-9_]+\.hive$');

  // ── Generar ────────────────────────────────────────────

  /// Junta todas las cajas de [datos] en un .zip con un índice que dice
  /// qué archivos lleva y su suma de verificación.
  static Future<Uint8List> generar(Directory datos, DateTime fecha) async {
    final archive = Archive();
    final sumas = <String, int>{};

    for (final caja in await _cajas(datos)) {
      final bytes = await caja.readAsBytes();
      final nombre = _nombre(caja);
      sumas[nombre] = getCrc32(bytes);
      archive.add(ArchiveFile.bytes(nombre, bytes));
    }

    if (sumas.isEmpty) {
      throw const BackupException('No se encontraron datos para copiar');
    }

    archive.add(
      ArchiveFile.string(
        _indice,
        jsonEncode({
          'app': _app,
          'formato': formato,
          'creada': fecha.toIso8601String(),
          'archivos': sumas,
        }),
      ),
    );

    return ZipEncoder().encodeBytes(archive);
  }

  // ── Revisar ────────────────────────────────────────────

  /// Comprueba que [bytes] sea una copia de Asend completa y sin daños.
  /// No cambia nada: si algo está mal lanza [BackupException].
  static BackupContent leer(Uint8List bytes) {
    const ajeno = BackupException('Ese archivo no es una copia de Asend o está dañado');
    const danado = BackupException(
      'La copia está incompleta o dañada. Vuelve a descargarla',
    );

    final Archive archive;
    final Map<String, dynamic> indice;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
      final archivo = archive.find(_indice);
      if (archivo == null) throw ajeno;
      indice = jsonDecode(utf8.decode(archivo.content)) as Map<String, dynamic>;
    } catch (_) {
      throw ajeno;
    }

    if (indice['app'] != _app) throw ajeno;

    final version = indice['formato'];
    if (version is! int) throw danado;
    if (version > formato) {
      throw const BackupException(
        'La copia es de una versión más nueva de Asend. Actualiza la app',
      );
    }

    final creada = DateTime.tryParse('${indice['creada']}');
    final sumas = indice['archivos'];
    if (creada == null || sumas is! Map || sumas.isEmpty) throw danado;

    final archivos = <String, Uint8List>{};
    for (final entrada in sumas.entries) {
      final nombre = '${entrada.key}';

      // Solo nombres de cajas: así nada se escribe fuera de la carpeta
      if (!_nombreCaja.hasMatch(nombre)) throw danado;

      final Uint8List contenido;
      try {
        final archivo = archive.find(nombre);
        if (archivo == null) throw danado;
        contenido = archivo.content;
      } catch (_) {
        throw danado;
      }

      if (getCrc32(contenido) != entrada.value) throw danado;
      archivos[nombre] = contenido;
    }

    return BackupContent(creada: creada, archivos: archivos);
  }

  // ── Importar ───────────────────────────────────────────

  /// Deja la copia en una carpeta aparte. Los datos actuales se cambian
  /// hasta el siguiente arranque, porque las cajas abiertas no se pueden
  /// reemplazar mientras la app las usa.
  static Future<void> dejarPendiente(
    Directory datos,
    BackupContent copia,
  ) async {
    final pendiente = Directory('${datos.path}/$_carpetaPendiente');
    final temporal = Directory('${pendiente.path}_tmp');

    await _borrar(temporal);
    await _borrar(pendiente);
    await temporal.create(recursive: true);

    for (final entrada in copia.archivos.entries) {
      await File(
        '${temporal.path}/${entrada.key}',
      ).writeAsBytes(entrada.value, flush: true);
    }

    // El nombre final se pone al último: si la app se cierra a la mitad,
    // no queda una importación incompleta
    await temporal.rename(pendiente.path);
  }

  /// Aplica la importación pendiente. Se llama antes de abrir Hive.
  ///
  /// Devuelve null si no había nada pendiente, true si los datos ya son
  /// los de la copia y false si falló y se conservaron los anteriores.
  /// Si la app se cierra a la mitad, el siguiente arranque la repite.
  static Future<bool?> aplicarPendiente(Directory datos) async {
    final pendiente = Directory('${datos.path}/$_carpetaPendiente');
    if (!await pendiente.exists()) return null;

    final anterior = Directory('${datos.path}/$_carpetaAnterior');
    final marca = File('${pendiente.path}/$_marcaRespaldo');

    try {
      // Los datos actuales se guardan una sola vez: al repetir después de
      // un cierre, la carpeta de datos ya podría estar mezclada
      if (!await marca.exists()) {
        await _borrar(anterior);
        await anterior.create(recursive: true);
        await _copiarCajas(datos, anterior);
        await marca.create();
      }

      await _reemplazarCajas(pendiente, datos);
    } on FileSystemException {
      // Sin la marca no se llegó a tocar ningún dato
      if (await marca.exists()) await _reemplazarCajas(anterior, datos);
      await _borrar(pendiente);
      await _borrar(anterior);
      return false;
    }

    await _borrar(pendiente);
    await _borrar(anterior);
    return true;
  }

  /// Deja en [destino] exactamente las cajas de [origen].
  static Future<void> _reemplazarCajas(
    Directory origen,
    Directory destino,
  ) async {
    final nuevas = (await _cajas(origen)).map(_nombre).toSet();

    await _copiarCajas(origen, destino);
    for (final caja in await _cajas(destino)) {
      if (!nuevas.contains(_nombre(caja))) await caja.delete();
    }
  }

  static Future<void> _copiarCajas(Directory origen, Directory destino) async {
    for (final caja in await _cajas(origen)) {
      await caja.copy('${destino.path}/${_nombre(caja)}');
    }
  }

  static Future<List<File>> _cajas(Directory carpeta) async {
    final cajas = <File>[];
    await for (final elemento in carpeta.list(followLinks: false)) {
      if (elemento is File && _nombreCaja.hasMatch(_nombre(elemento))) {
        cajas.add(elemento);
      }
    }
    return cajas;
  }

  static String _nombre(File archivo) => archivo.uri.pathSegments.last;

  static Future<void> _borrar(Directory carpeta) async {
    if (await carpeta.exists()) await carpeta.delete(recursive: true);
  }
}
