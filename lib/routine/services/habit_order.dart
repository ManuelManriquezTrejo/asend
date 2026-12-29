import 'package:asend/models/daily_routine_habit.dart';
import 'package:asend/routine/services/habit_reminder_service.dart';

/// Orden en que se muestran los hábitos en el inicio y en Rutina.
///
/// 1. Los que tienen hora de inicio van por hora. Con la misma hora, por
///    prioridad.
/// 2. Cada uno sin hora entra antes del primero con hora que tenga una
///    prioridad menos importante (número mayor). Si no hay ninguno, va al
///    final. Entre ellos van por prioridad.
///
/// Los empates se resuelven por nombre.
List<DailyRoutineHabit> ordenarHabitos(Iterable<DailyRoutineHabit> habitos) {
  final conHora = <DailyRoutineHabit>[];
  final sinHora = <DailyRoutineHabit>[];
  for (final h in habitos) {
    (HabitReminderService.horaDe(h.id) == null ? sinHora : conHora).add(h);
  }

  sinHora.sort(_porPrioridad);
  conHora.sort((a, b) {
    final porHora = HabitReminderService.horaDe(
      a.id,
    )!.compareTo(HabitReminderService.horaDe(b.id)!);
    return porHora != 0 ? porHora : _porPrioridad(a, b);
  });

  final orden = <DailyRoutineHabit>[];
  var i = 0;
  for (final h in conHora) {
    while (i < sinHora.length && sinHora[i].prioridad < h.prioridad) {
      orden.add(sinHora[i]);
      i++;
    }
    orden.add(h);
  }
  return [...orden, ...sinHora.skip(i)];
}

int _porPrioridad(DailyRoutineHabit a, DailyRoutineHabit b) {
  final c = a.prioridad.compareTo(b.prioridad);
  return c != 0
      ? c
      : a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
}
