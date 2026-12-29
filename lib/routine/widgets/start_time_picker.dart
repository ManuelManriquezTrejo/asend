import 'package:asend/routine/services/habit_reminder_service.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Abre el reloj para elegir la hora de inicio de un hábito. Devuelve los
/// minutos desde la medianoche, o null si se cancela o la hora no sirve.
Future<int?> elegirHoraInicio(BuildContext context, int? actual) async {
  final avisos = ScaffoldMessenger.of(context);

  final elegida = await showTimePicker(
    context: context,
    initialTime: actual == null
        ? TimeOfDay.now()
        : TimeOfDay(hour: actual ~/ 60, minute: actual % 60),
    helpText: 'Hora de inicio',
    cancelText: 'Cancelar',
    confirmText: 'Aceptar',
    hourLabelText: 'Hora',
    minuteLabelText: 'Minuto',
    errorInvalidText: 'Hora no válida',
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  if (elegida == null) return null;

  final minuto = elegida.hour * 60 + elegida.minute;
  if (minuto < HabitReminderService.primerMinuto ||
      minuto > HabitReminderService.ultimoMinuto) {
    avisos.showSnackBar(
      const SnackBar(
        content: Text('La hora debe estar entre 04:00 y 23:00'),
        backgroundColor: AppTheme.danger,
      ),
    );
    return null;
  }
  return minuto;
}

/// Pide el permiso de notificaciones y, si está negado, dice cómo darlo.
Future<void> asegurarPermisoAvisos(ScaffoldMessengerState avisos) async {
  if (await HabitReminderService.pedirPermiso()) return;

  avisos.showSnackBar(
    const SnackBar(
      content: Text('Asend no tiene permiso para mostrar notificaciones'),
      action: SnackBarAction(
        label: 'Ajustes',
        onPressed: HabitReminderService.abrirAjustes,
      ),
    ),
  );
}
