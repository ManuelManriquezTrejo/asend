import 'package:asend/database/routine_hive_service.dart';
import 'package:asend/routine/services/habit_history_service.dart';
import 'package:asend/settings/services/app_settings_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Hora de inicio de los hábitos y avisos de hábitos pendientes.
///
/// Aquí se guardan las horas y se le mandan los datos a Android, que es
/// quien programa y muestra los avisos (Reminders.kt), aunque la app esté
/// cerrada.
class HabitReminderService {
  static const MethodChannel _canal = MethodChannel('asend/recordatorios');

  /// Horas permitidas, en minutos desde la medianoche: de las 4:00, cuando
  /// empieza el día en la app, a las 23:00, cuando sale el último aviso.
  static const int primerMinuto = 4 * 60;
  static const int ultimoMinuto = 23 * 60;

  // ── Hora de inicio ─────────────────────────────────────

  /// Hora de inicio en minutos desde la medianoche, o null si no tiene.
  static int? horaDe(int habitId) =>
      RoutineHiveService.getStartTimesBox().get(habitId) as int?;

  /// Guarda la hora de inicio de un hábito. Con null se la quita.
  static Future<void> setHora(int habitId, int? minuto) async {
    final box = RoutineHiveService.getStartTimesBox();
    if (minuto == null) {
      await box.delete(habitId);
    } else {
      await box.put(habitId, minuto);
    }
  }

  /// Hora como texto en formato de 24 horas, por ejemplo 14:20.
  static String texto(int minuto) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(minuto ~/ 60)}:${dos(minuto % 60)}';
  }

  // ── Avisos ─────────────────────────────────────────────

  /// Manda a Android los hábitos con hora y cuáles ya tienen registro hoy.
  /// Se llama cada vez que cambia algo de eso. Con el interruptor apagado
  /// se cancelan los avisos.
  static Future<void> sincronizar() async {
    try {
      final hoy = HabitHistoryService.getToday();

      // Cualquier registro cuenta, aunque su valor sea 0
      final registrados = RoutineHiveService.getHabitHistoryBox().values
          .where(
            (r) => r.deletedAt == null && r.recordDate.isAtSameMomentAs(hoy),
          )
          .map((r) => r.habitId)
          .toSet();

      final habitos =
          RoutineHiveService.getDailyRoutineHabitBox().values
              .where((h) => h.deletedAt == null && horaDe(h.id) != null)
              .toList()
            ..sort((a, b) => horaDe(a.id)!.compareTo(horaDe(b.id)!));

      await _canal.invokeMethod<void>('sincronizar', {
        'activo': AppSettingsService.avisoHabitosActivo(),
        'dia': hoy.toIso8601String().substring(0, 10),
        'habitos': [
          for (final h in habitos)
            {
              'nombre': h.nombre,
              'minuto': horaDe(h.id),
              'hecho': registrados.contains(h.id),
            },
        ],
      });
    } catch (e) {
      debugPrint('❌ Error al programar los avisos de hábitos: $e');
    }
  }

  /// Pide permiso para notificar si hace falta. Devuelve false si la app
  /// no puede mostrar notificaciones.
  static Future<bool> pedirPermiso() async {
    try {
      return await _canal.invokeMethod<bool>('pedirPermiso') ?? false;
    } catch (e) {
      debugPrint('❌ Error al pedir permiso de notificaciones: $e');
      return false;
    }
  }

  /// Abre los ajustes de Asend en el teléfono.
  static Future<void> abrirAjustes() async {
    try {
      await _canal.invokeMethod<void>('abrirAjustes');
    } catch (e) {
      debugPrint('❌ Error al abrir los ajustes: $e');
    }
  }
}
