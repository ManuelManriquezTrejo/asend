import 'package:asend/settings/services/app_settings_service.dart';

/// Dónde está cada botón del inicio: en la barra o dentro de una sección.
///
/// Las secciones (Economía, Actividades y Datos) funcionan como carpetas:
/// pueden estar en la barra o dentro de otra sección. Cada lugar tiene la
/// lista ordenada de los botones que lleva.
class ModuleLayoutService {
  static const String barra = 'barra';

  /// Botones que caben en la barra.
  static const int maxEnBarra = 6;

  static const Map<String, List<String>> _deFabrica = {
    barra: ['economia', 'actividades', 'datos'],
    'economia': ['banco', 'pagos', 'tienda', 'metas'],
    'actividades': ['stats', 'rutina', 'misiones'],
    'datos': ['graficas', 'gym', 'medidas', 'cumpleanos'],
  };

  // ── Lectura ────────────────────────────────────────────

  /// Botones de un lugar, en orden.
  static List<String> botonesDe(String lugar) => _leer()[lugar] ?? [];

  /// Lugar donde está un botón.
  static String lugarDe(String id) => _lugarEn(_leer(), id) ?? barra;

  /// Secciones que hay que abrir desde la barra para ver el contenido de
  /// [seccion], terminando en ella.
  static List<String> rutaDe(String seccion) {
    final lugares = _leer();
    final ruta = [seccion];
    var lugar = _lugarEn(lugares, seccion);
    while (lugar != null && lugar != barra) {
      ruta.insert(0, lugar);
      lugar = _lugarEn(lugares, lugar);
    }
    return ruta;
  }

  /// True si [id] puede ir en [lugar]. Una sección no puede quedar dentro
  /// de sí misma ni de otra que ya lleva dentro.
  static bool puedeIrEn(String id, String lugar) =>
      lugar == barra || !rutaDe(lugar).contains(id);

  /// Lo guardado, corregido para que cada botón aparezca una sola vez:
  /// los desconocidos se ignoran y los que falten van a su lugar de
  /// fábrica.
  static Map<String, List<String>> _leer() {
    final guardado = AppSettingsService.botonesInicio();
    if (guardado == null) return _copiaDeFabrica();

    final conocidos = _deFabrica.values.expand((ids) => ids).toSet();
    final vistos = <String>{};
    final lugares = {
      for (final lugar in _deFabrica.keys)
        lugar: [
          for (final id in guardado[lugar] ?? const <String>[])
            if (conocidos.contains(id) && vistos.add(id)) id,
        ],
    };

    _deFabrica.forEach((lugar, ids) {
      lugares[lugar]!.addAll(ids.where(vistos.add));
    });

    // Si algún botón no se puede alcanzar desde la barra, lo guardado no
    // sirve
    return conocidos.every((id) => _seAlcanza(lugares, id))
        ? lugares
        : _copiaDeFabrica();
  }

  static Map<String, List<String>> _copiaDeFabrica() =>
      _deFabrica.map((lugar, ids) => MapEntry(lugar, List.of(ids)));

  static String? _lugarEn(Map<String, List<String>> lugares, String id) {
    for (final entrada in lugares.entries) {
      if (entrada.value.contains(id)) return entrada.key;
    }
    return null;
  }

  static bool _seAlcanza(Map<String, List<String>> lugares, String id) {
    String? lugar = id;
    // No hay más niveles que lugares: si da más vueltas, es un ciclo
    for (var i = 0; i <= lugares.length; i++) {
      lugar = _lugarEn(lugares, lugar!);
      if (lugar == null) return false;
      if (lugar == barra) return true;
    }
    return false;
  }

  // ── Cambios ────────────────────────────────────────────

  /// Lleva un botón a [lugar]. Con [junto] queda antes de ese botón, o
  /// después si [despues] es true. Sin él queda al final.
  /// Devuelve null si salió bien, o el mensaje de error.
  static Future<String?> mover(
    String id,
    String lugar, {
    String? junto,
    bool despues = false,
  }) async {
    if (id == junto) return null;
    if (!puedeIrEn(id, lugar)) {
      return 'Una sección no puede ir dentro de sí misma';
    }

    final lugares = _leer();
    if (lugar == barra &&
        !lugares[barra]!.contains(id) &&
        lugares[barra]!.length >= maxEnBarra) {
      return 'La barra ya tiene $maxEnBarra botones. '
          'Mete uno en una sección para hacer espacio.';
    }

    for (final ids in lugares.values) {
      ids.remove(id);
    }

    final destino = lugares[lugar]!;
    final posicion = junto == null ? -1 : destino.indexOf(junto);
    if (posicion == -1) {
      destino.add(id);
    } else {
      destino.insert(despues ? posicion + 1 : posicion, id);
    }

    await AppSettingsService.setBotonesInicio(lugares);
    return null;
  }

  /// Regresa todos los botones a su lugar de fábrica.
  static Future<void> restablecer() =>
      AppSettingsService.setBotonesInicio(null);
}
