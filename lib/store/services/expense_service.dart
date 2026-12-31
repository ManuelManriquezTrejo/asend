import 'package:asend/bank/services/account_service.dart';
import 'package:asend/bank/services/credit_card_service.dart';
import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/models/debt_installment.dart';
import 'package:asend/models/purchase.dart';
import 'package:asend/store/services/purchase_service.dart';

/// De dónde viene un gasto.
enum ExpenseSource {
  tienda('Tienda'),
  deuda('Deuda');

  final String titulo;

  const ExpenseSource(this.titulo);
}

/// Dinero que ya salió: una compra de contado ([compra]) o un pago de
/// deuda ([pago]).
class Expense {
  final DateTime fecha;
  final String nombre;
  final double monto;
  final int? accountId;
  final int? moneyId;
  final Purchase? compra;
  final DebtInstallment? pago;

  const Expense({
    required this.fecha,
    required this.nombre,
    required this.monto,
    required this.accountId,
    required this.moneyId,
    this.compra,
    this.pago,
  });

  ExpenseSource get origen =>
      compra != null ? ExpenseSource.tienda : ExpenseSource.deuda;
}

/// Una compra a crédito que todavía tiene pagos pendientes.
typedef PendingCredit = ({
  int debtId,
  String nombre,
  double falta,
  String tarjeta,
});

/// Historial de todo lo gastado: compras de contado y pagos de deuda.
///
/// No guarda nada propio. Lee las compras de Tienda y las mensualidades
/// pagadas de Deuda, así que cada gasto existe una sola vez y no se puede
/// sumar doble. Una compra a crédito no cuenta al hacerla, sino al pagar.
class ExpenseService {
  // ── Lectura ────────────────────────────────────────────

  /// Todos los gastos, del más reciente al más viejo.
  static List<Expense> getTodos() {
    final dineros = DebtService.dineroDePagos();

    return [
      for (final c in PurchaseService.getTodas())
        Expense(
          fecha: c.fecha,
          nombre: c.nombre,
          monto: c.precio.toDouble(),
          accountId: c.accountId,
          moneyId: c.moneyId,
          compra: c,
        ),
      for (final p in DebtService.getPagadas())
        Expense(
          fecha: p.pagadoAt!,
          nombre: DebtService.nombreDe(p),
          monto: p.monto,
          accountId: p.accountId,
          moneyId: dineros[p.id],
          pago: p,
        ),
    ]..sort((a, b) => b.fecha.compareTo(a.fecha));
  }

  static bool _esDelMesActual(DateTime f) {
    final hoy = DateTime.now();
    return f.year == hoy.year && f.month == hoy.month;
  }

  static List<Expense> getDelMesActual() =>
      getTodos().where((g) => _esDelMesActual(g.fecha)).toList();

  static double total(List<Expense> gastos) =>
      gastos.fold<double>(0, (s, g) => s + g.monto);

  /// Cuánto salió de cada cuenta, de mayor a menor.
  static List<({String nombre, double total})> porCuenta(
    List<Expense> gastos,
  ) {
    final sumas = <int, double>{};
    for (final g in gastos) {
      final id = g.accountId;
      if (id != null) sumas[id] = (sumas[id] ?? 0) + g.monto;
    }

    return [
      for (final s in sumas.entries)
        (nombre: AccountService.getAccountName(s.key), total: s.value),
    ]..sort((a, b) => b.total.compareTo(a.total));
  }

  /// Compras de este mes con tarjeta de crédito que falta pagar. Las
  /// suscripciones no entran, porque no son una compra de este mes.
  static List<PendingCredit> creditosDelMes() {
    final lista = <PendingCredit>[];

    for (final d in DebtService.getDeudas()) {
      final info = DebtService.tarjetaDe(d.id);
      if (info == null ||
          d.tipo == DebtService.recurrente ||
          !_esDelMesActual(info.fechaCompra)) {
        continue;
      }

      final falta = DebtService.pendientesDe(
        d.id,
      ).fold<double>(0, (s, c) => s + c.monto);
      if (falta <= 0) continue;

      lista.add((
        debtId: d.id,
        nombre: d.nombre,
        falta: falta,
        tarjeta: CreditCardService.nombreDe(info.tarjetaId),
      ));
    }
    return lista;
  }

  /// Monto sin centavos si son cero: 900 o 333.33.
  static String texto(double v) =>
      v.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), '');

  // ── Filtros del historial ──────────────────────────────

  /// Identificador de un día, en formato "2026-09-05". Es la clave del
  /// árbol de fechas y del filtro.
  static String claveDia(int anio, int mes, int dia) =>
      '$anio-${mes.toString().padLeft(2, '0')}-'
      '${dia.toString().padLeft(2, '0')}';

  /// Gastos que pasan los filtros. Un filtro en null o vacío no filtra.
  static List<Expense> getFiltrados({
    Set<int> cuentas = const {},
    Set<String> dias = const {},
    ExpenseSource? origen,
  }) => getTodos().where((g) {
    if (cuentas.isNotEmpty && !cuentas.contains(g.accountId)) return false;
    if (origen != null && g.origen != origen) return false;

    final f = g.fecha;
    return dias.isEmpty || dias.contains(claveDia(f.year, f.month, f.day));
  }).toList();

  /// Cuentas que aparecen en el filtro de cuenta. Salen de los otros
  /// filtros, nunca del de cuenta: así elegir una no borra las demás
  /// opciones de la lista.
  static List<({int id, String nombre})> getCuentasDisponibles({
    required Set<String> dias,
    ExpenseSource? origen,
  }) {
    final ids = <int>{
      for (final g in getFiltrados(dias: dias, origen: origen)) ?g.accountId,
    };

    return [
      for (final id in ids) (id: id, nombre: AccountService.getAccountName(id)),
    ]..sort((a, b) => a.nombre.compareTo(b.nombre));
  }

  /// Árbol de fechas para el filtro: años, meses y días con gastos, de
  /// reciente a viejo. Sale de los otros filtros, nunca del de fecha, por
  /// la misma razón que arriba.
  static List<({int anio, List<({int mes, List<int> dias})> meses})>
  getArbolFechas({required Set<int> cuentas, ExpenseSource? origen}) {
    // anio -> mes -> días
    final mapa = <int, Map<int, Set<int>>>{};
    for (final g in getFiltrados(cuentas: cuentas, origen: origen)) {
      mapa
          .putIfAbsent(g.fecha.year, () => {})
          .putIfAbsent(g.fecha.month, () => {})
          .add(g.fecha.day);
    }

    List<int> alReves(Iterable<int> n) =>
        n.toList()..sort((a, b) => b.compareTo(a));

    return [
      for (final anio in alReves(mapa.keys))
        (
          anio: anio,
          meses: [
            for (final mes in alReves(mapa[anio]!.keys))
              (mes: mes, dias: alReves(mapa[anio]![mes]!)),
          ],
        ),
    ];
  }
}
