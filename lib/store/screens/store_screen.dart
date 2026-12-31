import 'package:asend/bank/screens/new_debt_screen.dart';
import 'package:asend/bank/services/account_service.dart';
import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/bank/services/money_service.dart';
import 'package:asend/bank/widgets/paid_installment_dialog.dart';
import 'package:asend/goals/screens/goals_screen.dart';
import 'package:asend/models/purchase.dart';
import 'package:asend/store/screens/purchase_history_screen.dart';
import 'package:asend/store/services/expense_service.dart';
import 'package:asend/store/services/purchase_service.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Lo gastado en el mes: compras de contado y pagos de deuda. Arriba salen
/// las compras a crédito que faltan de pagar, que todavía no suman.
class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key});

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  void _aviso(String mensaje, {bool esError = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? AppTheme.danger : AppTheme.success,
      ),
    );
  }

  /// Abre una pantalla y redibuja al volver.
  Future<void> _abrir(Widget pantalla) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => pantalla),
    );
    if (mounted) setState(() {});
  }

  /// Una compra se edita. Un pago de deuda muestra sus datos y se puede
  /// deshacer.
  Future<void> _tocar(Expense g) async {
    if (g.compra != null) {
      await _abrir(NewDebtScreen(compra: g.compra));
    } else if (await mostrarPagoHecho(context, g.pago!) && mounted) {
      setState(() {});
    }
  }

  Future<void> _eliminarCompra(Purchase compra) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Eliminar compra',
          style: TextStyle(color: AppTheme.textWhite),
        ),
        content: Text(
          '"${compra.nombre}" por ${compra.precio}.\n\n'
          'El dinero regresará a '
          '${AccountService.getAccountName(compra.accountId)}'
          '${compra.moneyId == null ? '' : ' y a ${MoneyService.getName(compra.moneyId!)}'}.',
          style: TextStyle(color: AppTheme.textGrey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancelar',
              style: TextStyle(color: AppTheme.textGrey),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Eliminar',
              style: TextStyle(color: AppTheme.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    final error = await PurchaseService.eliminar(compra.id);
    if (!mounted) return;
    setState(() {});

    if (error != null) {
      _aviso(error);
    } else {
      _aviso('Compra eliminada, dinero devuelto', esError: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gastos = ExpenseService.getDelMesActual();
    final creditos = ExpenseService.creditosDelMes();
    final total = ExpenseService.texto(ExpenseService.total(gastos));
    final porCuenta = ExpenseService.porCuenta(gastos);

    return Scaffold(
      appBar: AppBar(title: const Text('Tienda'), centerTitle: true),
      body: Column(
        children: [
          // Lo único que se mueve con el scroll
          Expanded(
            child: gastos.isEmpty && creditos.isEmpty
                ? const Center(
                    child: Text(
                      'Sin gastos este mes',
                      style: TextStyle(color: AppTheme.textHint, fontSize: 15),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    children: [
                      for (final c in creditos)
                        _tarjeta(
                          nombre: c.nombre,
                          detalle: '${c.tarjeta} · A crédito, pendiente',
                          monto: ExpenseService.texto(c.falta),
                          pendiente: true,
                          onTap: () {
                            final deuda = DebtService.getDeuda(c.debtId);
                            if (deuda != null) {
                              _abrir(NewDebtScreen(editar: deuda));
                            }
                          },
                        ),
                      for (final g in gastos)
                        _tarjeta(
                          nombre: g.nombre,
                          detalle: _detalle(g),
                          monto: ExpenseService.texto(g.monto),
                          onTap: () => _tocar(g),
                          onEliminar: g.compra == null
                              ? null
                              : () => _eliminarCompra(g.compra!),
                        ),
                    ],
                  ),
          ),

          // Desglose por cuenta del mes, solo si hubo compras
          if (porCuenta.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: porCuenta
                    .map(
                      (c) => Text(
                        '${c.nombre}: ${ExpenseService.texto(c.total)}',
                        style: const TextStyle(
                          color: AppTheme.textHint,
                          fontSize: 12,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),

          // Total del mes, fijo abajo a la derecha
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  'Total del mes: ',
                  style: TextStyle(color: AppTheme.textGrey, fontSize: 14),
                ),
                Text(
                  total,
                  style: const TextStyle(
                    color: AppTheme.textWhite,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),

          // Barra de botones fija: 25% / 50% / 25% con márgenes
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Row(
              children: [
                Expanded(
                  flex: 25,
                  child: ElevatedButton(
                    onPressed: () => _abrir(const GoalsScreen()),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    child: const Text(
                      'Metas',
                      style: TextStyle(fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 50,
                  child: ElevatedButton(
                    onPressed: () =>
                        _abrir(const NewDebtScreen(desdeTienda: true)),
                    child: const Text('Registrar compra'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 25,
                  child: ElevatedButton(
                    onPressed: () => _abrir(const PurchaseHistoryScreen()),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    child: const Text(
                      'Historial',
                      style: TextStyle(fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Cuenta y método de pago, y si fue un pago de deuda.
  String _detalle(Expense g) => [
    if (g.accountId != null) AccountService.getAccountName(g.accountId!),
    if (g.moneyId != null) MoneyService.getName(g.moneyId!),
    if (g.pago != null) 'Pago de deuda',
  ].join(' · ');

  /// Un renglón de la lista. Los pendientes van en gris porque no suman.
  Widget _tarjeta({
    required String nombre,
    required String detalle,
    required String monto,
    required VoidCallback onTap,
    VoidCallback? onEliminar,
    bool pendiente = false,
  }) {
    final color = pendiente ? AppTheme.textGrey : AppTheme.textWhite;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppTheme.bgDarkGrey,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppTheme.primary.withValues(alpha: 0.3)),
        ),
        child: ListTile(
          onTap: onTap,
          title: Text(
            nombre,
            style: TextStyle(
              color: color,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          subtitle: Text(
            detalle,
            style: TextStyle(color: AppTheme.textGrey, fontSize: 12),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                monto,
                style: TextStyle(
                  color: color,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (onEliminar != null)
                IconButton(
                  icon: const Icon(
                    Icons.delete,
                    color: AppTheme.danger,
                    size: 20,
                  ),
                  onPressed: onEliminar,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
