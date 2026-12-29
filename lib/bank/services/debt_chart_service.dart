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
  unico('Pagos únicos'),
  pagado('Pagados del mes');

  final String titulo;

  const DebtChartGroup(this.titulo);
}

/// Una división de la columna: un solo pago.
class DebtChartItem {
  final int debtId;
  final String nombre;
  final double monto;
  final DateTime fechaPago;
  final DebtChartGroup grupo;
  final bool vencido;

  const DebtChartItem({
    required this.debtId,
    required this.nombre,
    required this.monto,
    required this.fechaPago,
    required this.grupo,
    required this.vencido,
  });
}

/// Una columna de la gráfica: un mes con sus pagos, de abajo hacia arriba.
class DebtChartMonth {
  final int anio;
  final int mes;
  final List<DebtChartItem> pagos;

  const DebtChartMonth({
    required this.anio,
    required this.mes,
    required this.pagos,
  });

  /// Mes en número continuo, para identificarlo y compararlo.
  int get clave => DebtChartService.claveMes(DateTime(anio, mes));

  double get total => pagos.fold<double>(0, (s, p) => s + p.monto);

  double get pagado => pagos
      .where((p) => p.grupo == DebtChartGroup.pagado)
      .fold<double>(0, (s, p) => s + p.monto);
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
  /// Los pagos hechos solo aparecen si son del mes actual y todavía le
  /// falta algo por pagar. Con el mes completo pagado, su columna no
  /// sale. Devuelve una lista vacía si no hay pendientes.
  static List<DebtChartMonth> getMeses() {
    final actual = claveMes(DebtService.hoy());
    final porMes = <int, List<DebtChartItem>>{};

    void agregar(DebtInstallment c, DebtChartGroup grupo) {
      porMes
          .putIfAbsent(claveMes(c.fechaPago), () => [])
          .add(
            DebtChartItem(
              debtId: c.debtId,
              nombre: DebtService.nombreDe(c),
              monto: c.monto,
              fechaPago: c.fechaPago,
              grupo: grupo,
              vencido: DebtService.estaVencida(c),
            ),
          );
    }

    for (final c in DebtService.getPendientesParaLista()) {
      agregar(c, _grupoDe(c));
    }

    if (porMes.isEmpty) return [];

    if (porMes.containsKey(actual)) {
      final pagadosDelMes = DebtHiveService.getInstallmentsBox().values.where(
        (c) =>
            c.deletedAt == null &&
            c.pagadoAt != null &&
            claveMes(c.fechaPago) == actual,
      );
      for (final c in pagadosDelMes) {
        agregar(c, DebtChartGroup.pagado);
      }
    }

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
        ),
    ];
  }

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

      final porDeuda = a.debtId.compareTo(b.debtId);
      if (porDeuda != 0) return porDeuda;

      return a.fechaPago.compareTo(b.fechaPago);
    });
    return pagos;
  }

  // ── Ajustes ────────────────────────────────────────────

  /// Orden de los grupos, de abajo hacia arriba. De fábrica los pagados
  /// van hasta abajo.
  static List<DebtChartGroup> getOrden() {
    const deFabrica = [
      DebtChartGroup.pagado,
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
      case DebtChartGroup.pagado:
        return AppTheme.disabled;
    }
  }

  static Future<void> setColor(DebtChartGroup grupo, Color color) async {
    await DebtHiveService.getSettingsBox().put(
      '$_prefijoColor${grupo.name}',
      color.toARGB32(),
    );
  }

  /// Color con el que se dibuja un pago: rojo fijo si está vencido, o el
  /// de su grupo.
  static Color colorDePago(DebtChartItem pago) =>
      pago.vencido ? AppTheme.danger : colorDe(pago.grupo);
}
