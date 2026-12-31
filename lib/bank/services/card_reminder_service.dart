import 'package:asend/bank/services/credit_card_service.dart';
import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/settings/services/app_settings_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Avisos del día de corte de las tarjetas. Aquí se decide qué dice cada
/// uno y Android los muestra (CardReminders.kt), aunque la app esté
/// cerrada.
class CardReminderService {
  static const MethodChannel _canal = MethodChannel('asend/recordatorios');

  /// Hora del aviso el día del corte.
  static const int _hora = 9;

  /// Manda a Android los cortes que vienen: uno por tarjeta y fecha, con
  /// la suma de lo pendiente. Se llama cada vez que cambia una deuda o una
  /// tarjeta.
  static Future<void> sincronizar() async {
    try {
      final ahora = DateTime.now();
      final cortes = <(int, DateTime), ({double monto, DateTime limite})>{};

      for (final c in DebtService.getPendientes()) {
        final info = DebtService.tarjetaDe(c.debtId);
        if (info == null) continue;

        final f = c.fechaPago;
        final momento = DateTime(f.year, f.month, f.day, _hora);
        if (!momento.isAfter(ahora)) continue;

        final clave = (info.tarjetaId, momento);
        final previo = cortes[clave];
        cortes[clave] = (
          monto: (previo?.monto ?? 0) + c.monto,
          // Con fechas distintas en el mismo corte, avisa la más próxima
          limite: previo != null && previo.limite.isBefore(c.fechaLimite)
              ? previo.limite
              : c.fechaLimite,
        );
      }

      await _canal.invokeMethod<void>('sincronizarCortes', {
        'activo': AppSettingsService.avisoCortesActivo(),
        'avisos': [
          for (final corte in cortes.entries)
            {
              'momento': corte.key.$2.millisecondsSinceEpoch,
              'titulo': 'Corte de ${CreditCardService.nombreDe(corte.key.$1)}',
              'texto':
                  'Tienes \$${corte.value.monto.toStringAsFixed(2)} por pagar '
                  'a más tardar el ${DebtService.fechaCorta(corte.value.limite)}',
            },
        ],
      });
    } catch (e) {
      debugPrint('❌ Error al programar los avisos de corte: $e');
    }
  }
}
