import 'package:asend/bank/services/account_service.dart';
import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/bank/services/money_service.dart';
import 'package:asend/models/debt_installment.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Muestra un pago de deuda ya hecho, con la opción de deshacerlo.
/// Devuelve true si se deshizo.
Future<bool> mostrarPagoHecho(BuildContext context, DebtInstallment c) async {
  final messenger = ScaffoldMessenger.of(context);
  final nombre = DebtService.nombreDe(c);
  final accountId = c.accountId;
  final moneyId = DebtService.dineroDePagos()[c.id];
  final sigue = DebtService.getDeuda(c.debtId)?.deletedAt == null;

  final deshacer = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(nombre, style: const TextStyle(color: AppTheme.textWhite)),
      content: Text(
        'Pagaste \$${c.monto.toStringAsFixed(2)} el '
        '${DebtService.fechaCorta(c.pagadoAt!)}.\n'
        '${accountId == null ? '' : 'Cuenta: ${AccountService.getAccountName(accountId)}\n'}'
        '${moneyId == null ? '' : 'Dinero: ${MoneyService.getName(moneyId)}\n'}'
        '\nSi lo deshaces, el dinero regresa a donde estaba'
        '${sigue ? ' y el pago vuelve a pendiente, para que puedas '
                  'corregirlo.' : '. Como ya eliminaste esta deuda, no '
                  'vuelve a pendiente.'}',
        style: TextStyle(color: AppTheme.textGrey, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text(
            'Deshacer pago',
            style: TextStyle(color: AppTheme.danger),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Cerrar', style: TextStyle(color: AppTheme.textGrey)),
        ),
      ],
    ),
  );
  if (deshacer != true) return false;

  final error = await DebtService.deshacerPago(c);
  messenger.showSnackBar(
    SnackBar(
      content: Text(error ?? 'Pago de "$nombre" deshecho'),
      backgroundColor: error == null ? AppTheme.success : AppTheme.danger,
    ),
  );
  return error == null;
}
