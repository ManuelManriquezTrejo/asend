import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Archivos que Flutter copia a la carpeta de datos al correr en modo
/// desarrollador. La versión app no los usa y ocupan decenas de MB.
const List<String> _archivos = [
  'flutter_assets/kernel_blob.bin',
  'flutter_assets/vm_snapshot_data',
  'flutter_assets/isolate_snapshot_data',
];

/// Marca que deja Flutter junto a esos archivos. Al quitarla, el modo
/// desarrollador los vuelve a copiar cuando los necesite.
const String _prefijoMarca = 'res_timestamp-';

/// Borra lo que dejó el modo desarrollador. Solo corre en la versión app y
/// solo toca esos archivos por su nombre: las cajas de Hive (.hive) viven
/// en la misma carpeta y no se tocan.
Future<void> borrarRestosDeDesarrollo() async {
  if (!kReleaseMode) return;

  try {
    final datos = await getApplicationDocumentsDirectory();

    for (final nombre in _archivos) {
      final archivo = File('${datos.path}/$nombre');
      if (await archivo.exists()) await archivo.delete();
    }

    await for (final elemento in datos.list(followLinks: false)) {
      if (elemento is File &&
          elemento.uri.pathSegments.last.startsWith(_prefijoMarca)) {
        await elemento.delete();
      }
    }
  } catch (e) {
    debugPrint('❌ Error al borrar restos de desarrollo: $e');
  }
}
