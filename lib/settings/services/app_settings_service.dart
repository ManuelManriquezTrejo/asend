import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:asend/theme/app_theme.dart';

/// Ajustes generales de la app: los colores de Tema, los interruptores de
/// Uso y la fecha de la última copia de seguridad. Guarda tipos simples, así que la caja no necesita adapter.
class AppSettingsService {
  static const String settingsBox = 'app_settings';

  static const String _claveColores = 'temaColores';
  static const String _claveActivo = 'temaActivo';
  static const String _claveStats = 'statsActivo';
  static const String _claveNotasCumple = 'notasCumpleActivo';
  static const String _claveAvisoHabitos = 'avisoHabitosActivo';
  static const String _claveAvisoCortes = 'avisoCortesActivo';
  static const String _claveBotones = 'botonesInicio';
  static const String _claveUltimaCopia = 'ultimaCopia';

  /// Cuadros que el usuario puede llenar (del 2 al 5).
  static const int maxColores = 4;

  static Future<void> initializeAppSettings() async {
    try {
      // 🧨 BORRAR DATOS - descomentar, correr UNA vez y volver a comentar
      // await Hive.deleteBoxFromDisk(settingsBox);

      await Hive.openBox(settingsBox);
      AppTheme.aplicar(colorActivo());
    } catch (e) {
      debugPrint('❌ Error al inicializar App Settings: $e');
    }
  }

  static Box get _box => Hive.box(settingsBox);

  // ── Tema ───────────────────────────────────────────────

  /// Colores guardados en los cuadros 2 a 5, en orden.
  static List<Color> coloresGuardados() {
    final valores = List<int>.from(
      _box.get(_claveColores, defaultValue: <int>[]) as List,
    );
    return valores.map((v) => Color(v)).toList();
  }

  /// Cuadro en uso: 0 es el morado de fábrica, 1 a 4 son los guardados.
  static int indiceActivo() {
    final indice = _box.get(_claveActivo, defaultValue: 0) as int;
    return indice <= coloresGuardados().length ? indice : 0;
  }

  /// Color del cuadro en uso.
  static Color colorActivo() {
    final indice = indiceActivo();
    if (indice == 0) return AppTheme.defaultPrimary;
    return coloresGuardados()[indice - 1];
  }

  /// Usa el color de un cuadro y redibuja la app.
  static Future<void> usar(int indice) async {
    await _box.put(_claveActivo, indice);
    AppTheme.aplicar(colorActivo());
  }

  /// Guarda un color y lo deja en uso. Con [indice] null lo pone en el
  /// primer cuadro libre; con un número reemplaza ese cuadro.
  static Future<void> guardarColor(Color color, {int? indice}) async {
    final colores = coloresGuardados();

    if (indice == null) {
      if (colores.length >= maxColores) return;
      colores.add(color);
      indice = colores.length;
    } else {
      colores[indice - 1] = color;
    }

    await _guardarLista(colores);
    await usar(indice);
  }

  /// Elimina un cuadro y recorre los de la derecha. Si era el que se
  /// estaba usando, vuelve al morado. Devuelve true si cambió el color
  /// en uso.
  static Future<bool> eliminar(int indice) async {
    final colores = coloresGuardados();
    final activo = indiceActivo();

    colores.removeAt(indice - 1);
    await _guardarLista(colores);

    if (activo == indice) {
      await usar(0);
      return true;
    }

    // El que estaba en uso se recorrió un lugar a la izquierda
    if (activo > indice) {
      await _box.put(_claveActivo, activo - 1);
    }
    return false;
  }

  static Future<void> _guardarLista(List<Color> colores) async {
    await _box.put(
      _claveColores,
      colores.map((c) => c.toARGB32()).toList(),
    );
  }

  // ── Stats ──────────────────────────────────────────────

  /// Si el módulo Stats está encendido. Apagado por defecto.
  static bool statsActivo() =>
      _box.get(_claveStats, defaultValue: false) as bool;

  static Future<void> setStatsActivo(bool valor) async {
    await _box.put(_claveStats, valor);
  }

  // ── Notas de cumpleaños ────────────────────────────────

  /// Si en Cumpleaños cada persona abre su pantalla con apartados.
  /// Apagado por defecto; al apagarlo no se borra lo guardado.
  static bool notasCumpleActivo() =>
      _box.get(_claveNotasCumple, defaultValue: false) as bool;

  static Future<void> setNotasCumpleActivo(bool valor) async {
    await _box.put(_claveNotasCumple, valor);
  }

  // ── Avisos de hábitos ──────────────────────────────────

  /// Si se avisa de los hábitos con hora de inicio que siguen sin
  /// registrarse. Encendido por defecto.
  static bool avisoHabitosActivo() =>
      _box.get(_claveAvisoHabitos, defaultValue: true) as bool;

  static Future<void> setAvisoHabitosActivo(bool valor) async {
    await _box.put(_claveAvisoHabitos, valor);
  }

  // ── Avisos de tarjetas ─────────────────────────────────

  /// Si se avisa el día de corte de las tarjetas con pagos pendientes.
  /// Encendido por defecto.
  static bool avisoCortesActivo() =>
      _box.get(_claveAvisoCortes, defaultValue: true) as bool;

  static Future<void> setAvisoCortesActivo(bool valor) async {
    await _box.put(_claveAvisoCortes, valor);
  }

  // ── Botones del inicio ─────────────────────────────────

  /// Botones de cada lugar del inicio, o null si nunca se han movido.
  /// ModuleLayoutService decide qué significan.
  static Map<String, List<String>>? botonesInicio() {
    final guardado = _box.get(_claveBotones) as Map?;
    return guardado?.map(
      (lugar, ids) => MapEntry('$lugar', List<String>.from(ids as List)),
    );
  }

  /// Guarda los botones de cada lugar. Con null se regresa a los de
  /// fábrica.
  static Future<void> setBotonesInicio(
    Map<String, List<String>>? botones,
  ) async {
    if (botones == null) {
      await _box.delete(_claveBotones);
    } else {
      await _box.put(_claveBotones, botones);
    }
  }

  // ── Copia de seguridad ─────────────────────────────────

  /// Cuándo se generó la última copia, o null si nunca se ha hecho.
  static DateTime? ultimaCopia() {
    final ms = _box.get(_claveUltimaCopia) as int?;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  static Future<void> setUltimaCopia(DateTime fecha) async {
    await _box.put(_claveUltimaCopia, fecha.millisecondsSinceEpoch);
  }
}
