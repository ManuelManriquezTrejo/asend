import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/database/debt_hive_service.dart';
import 'package:asend/models/debt_installment.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Grupos de la gráfica de Deuda. Cada uno tiene su color y su lugar
/// dentro de la columna.
enum DebtChartGroup {
  recurrente('Pagos recurrentes'),
  gasto('Gastos a meses'),
  unico('Pagos únicos');

  final String titulo;

  const DebtChartGroup(this.titulo);
}

/// Un pago del mes. Si está pendiente es una división de la columna.
class DebtChartItem {
  final DebtInstallment cuota;
  final String nombre;
  final DebtChartGroup grupo;
  final bool vencido;

  const DebtChartItem({
    required this.cuota,
    required this.nombre,
    required this.grupo,
    required this.vencido,
  });

  double get monto => cuota.monto;
  bool get pagado => cuota.pagadoAt != null;
}

/// Una columna de la gráfica: un mes con sus pagos pendientes, de abajo
/// hacia arriba. Los ya pagados van aparte: salen en la lista del mes,
/// pero no en la columna ni en su total.
class DebtChartMonth {
  final int anio;
  final int mes;
  final List<DebtChartItem> pagos;
  final List<DebtChartItem> pagados;

  const DebtChartMonth({
    required this.anio,
    required this.mes,
    required this.pagos,
    required this.pagados,
  });

  /// Mes en número continuo, para identificarlo y compararlo.
  int get clave => DebtChartService.claveMes(DateTime(anio, mes));

  /// Lo que falta por pagar.
  double get total => pagos.fold<double>(0, (s, p) => s + p.monto);

  double get totalPagado => pagados.fold<double>(0, (s, p) => s + p.monto);
}

/// Arma los datos de la gráfica de Deuda y guarda sus ajustes (orden y
/// colores) en la caja de ajustes de Deuda, que usa tipos simples y no
/// necesita adapter.
class DebtChartService {
  static const String _claveOrden = 'graficaOrden';
  static const String _prefijoColor = 'graficaColor_';

  static int claveMes(DateTime f) => f.year * 12 + f.month - 1;

  // ── Datos ──────────────────────────────────────────────

  /// Meses que se dibujan, en orden:
  /// - Meses pasados: solo los que tienen algo sin pagar.
  /// - Del primer mes con pendientes (el actual o uno futuro) al último:
  ///   todos seguidos, aunque alguno intermedio esté vacío.
  ///
  /// Cada pago va en el mes de su vencimiento. Los pagos hechos solo se
  /// incluyen en el mes actual, y solo si todavía le falta algo por
  /// pagar. Con el mes completo pagado, su columna no sale. Devuelve una
  /// lista vacía si no hay pendientes.
  static List<DebtChartMonth> getMeses() {
    final actual = claveMes(DebtService.hoy());
    final porMes = <int, List<DebtChartItem>>{};

    for (final c in DebtService.getPendientesParaLista()) {
      porMes
          .putIfAbsent(claveMes(DebtService.vencimiento(c)), () => [])
          .add(_item(c));
    }

    if (porMes.isEmpty) return [];

    final pagadosDelMes = [
      for (final c in DebtService.getPagadas())
        if (claveMes(DebtService.vencimiento(c)) == actual) _item(c),
    ];

    final conPendientes = porMes.keys.toList()..sort();
    final claves = conPendientes.where((k) => k < actual).toList();
    final siguientes = conPendientes.where((k) => k >= actual).toList();
    if (siguientes.isNotEmpty) {
      for (var k = siguientes.first; k <= siguientes.last; k++) {
        claves.add(k);
      }
    }

    final orden = getOrden();
    return [
      for (final k in claves)
        DebtChartMonth(
          anio: k ~/ 12,
          mes: k % 12 + 1,
          pagos: _ordenar(porMes[k] ?? [], orden),
          pagados: k == actual ? _ordenar(pagadosDelMes, orden) : const [],
        ),
    ];
  }

  static DebtChartItem _item(DebtInstallment c) => DebtChartItem(
    cuota: c,
    nombre: DebtService.nombreDe(c),
    grupo: _grupoDe(c),
    vencido: DebtService.estaVencida(c),
  );

  static DebtChartGroup _grupoDe(DebtInstallment c) {
    switch (DebtService.tipoDe(c)) {
      case DebtService.recurrente:
        return DebtChartGroup.recurrente;
      case DebtService.gasto:
        return DebtChartGroup.gasto;
      default:
        return DebtChartGroup.unico;
    }
  }

  /// Ordena por el lugar de su grupo y luego por deuda, para que cada
  /// pago quede en la misma posición de un mes a otro.
  static List<DebtChartItem> _ordenar(
    List<DebtChartItem> pagos,
    List<DebtChartGroup> orden,
  ) {
    pagos.sort((a, b) {
      final porGrupo = orden.indexOf(a.grupo).compareTo(orden.indexOf(b.grupo));
      if (porGrupo != 0) return porGrupo;

      final porDeuda = a.cuota.debtId.compareTo(b.cuota.debtId);
      if (porDeuda != 0) return porDeuda;

      return a.cuota.fechaPago.compareTo(b.cuota.fechaPago);
    });
    return pagos;
  }

  // ── Ajustes ────────────────────────────────────────────

  /// Orden de los grupos, de abajo hacia arriba.
  static List<DebtChartGroup> getOrden() {
    const deFabrica = [
      DebtChartGroup.recurrente,
      DebtChartGroup.gasto,
      DebtChartGroup.unico,
    ];

    final guardado = DebtHiveService.getSettingsBox().get(_claveOrden);
    if (guardado is! List) return List.of(deFabrica);

    final orden = <DebtChartGroup>[];
    for (final nombre in guardado) {
      for (final grupo in DebtChartGroup.values) {
        if (grupo.name == nombre && !orden.contains(grupo)) orden.add(grupo);
      }
    }

    // Si a lo guardado le falta algún grupo, se usa el orden de fábrica
    return orden.length == DebtChartGroup.values.length
        ? orden
        : List.of(deFabrica);
  }

  static Future<void> setOrden(List<DebtChartGroup> orden) async {
    await DebtHiveService.getSettingsBox().put(
      _claveOrden,
      orden.map((g) => g.name).toList(),
    );
  }

  /// Color elegido para un grupo, o el de fábrica.
  static Color colorDe(DebtChartGroup grupo) {
    final guardado = DebtHiveService.getSettingsBox().get(
      '$_prefijoColor${grupo.name}',
    );
    if (guardado is int) return Color(guardado);

    switch (grupo) {
      case DebtChartGroup.recurrente:
        return AppTheme.primary;
      case DebtChartGroup.gasto:
        return AppTheme.chartExpense;
      case DebtChartGroup.unico:
        return AppTheme.chartSingle;
    }
  }

  static Future<void> setColor(DebtChartGroup grupo, Color color) async {
    await DebtHiveService.getSettingsBox().put(
      '$_prefijoColor${grupo.name}',
      color.toARGB32(),
    );
  }

  /// Color con el que se dibuja un pago: gris si ya se pagó, rojo si está
  /// vencido, o el de su grupo.
  static Color colorDePago(DebtChartItem pago) => pago.pagado
      ? AppTheme.disabled
      : pago.vencido
      ? AppTheme.danger
      : colorDe(pago.grupo);
}
