import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/database/debt_hive_service.dart';
import 'package:asend/models/credit_card.dart';

/// Tarjetas de crédito y el cálculo de sus fechas.
class CreditCardService {
  // ── Lectura ────────────────────────────────────────────

  /// Tarjetas activas, en orden alfabético.
  static List<CreditCard> getAll() =>
      DebtHiveService.getCardsBox().values
          .map((m) => CreditCard.deMapa(m as Map))
          .where((t) => t.deletedAt == null)
          .toList()
        ..sort(
          (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
        );

  /// Una tarjeta por id, incluso eliminada, porque sus pagos siguen.
  static CreditCard? getById(int id) {
    final mapa = DebtHiveService.getCardsBox().get(id);
    return mapa is Map ? CreditCard.deMapa(mapa) : null;
  }

  static String nombreDe(int id) => getById(id)?.nombre ?? 'Tarjeta';

  // ── Fechas ─────────────────────────────────────────────

  /// Corte en el que entra una compra. La del mero día del corte entra en
  /// ese; la de un día después, en el del mes siguiente.
  static DateTime corteDeCompra(CreditCard t, DateTime compra) {
    final corte = DebtService.fechaEnMes(compra.year, compra.month, t.corte);
    return compra.day <= corte.day
        ? corte
        : DebtService.fechaEnMes(compra.year, compra.month + 1, t.corte);
  }

  /// Fecha límite para pagar un corte. Si el día límite es mayor al del
  /// corte es ese mismo mes; si no, es el mes siguiente.
  static DateTime limiteDeCorte(CreditCard t, DateTime corte) {
    final mes = t.limite > t.corte ? corte.month : corte.month + 1;
    return DebtService.fechaEnMes(corte.year, mes, t.limite);
  }

  // ── Cambios ────────────────────────────────────────────

  /// Crea una tarjeta (sin [id]) o edita una. Al cambiar los días también
  /// se corrigen sus pagos pendientes que todavía no cortan.
  /// Devuelve el id guardado, o el error para mostrar.
  static Future<({int? id, String? error})> guardar({
    int? id,
    required String nombre,
    required int? corte,
    required int? limite,
  }) async {
    final limpio = nombre.trim();
    if (limpio.isEmpty) return (id: null, error: 'Escribe un nombre');
    if (corte == null || corte < 1 || corte > 31) {
      return (id: null, error: 'El día de corte va de 1 a 31');
    }
    if (limite == null || limite < 1 || limite > 31) {
      return (id: null, error: 'El día límite va de 1 a 31');
    }
    if (getAll().any(
      (t) => t.id != id && t.nombre.toLowerCase() == limpio.toLowerCase(),
    )) {
      return (id: null, error: 'Ya existe una tarjeta con ese nombre');
    }

    final box = DebtHiveService.getCardsBox();
    var nuevoId = id ?? 1;
    if (id == null) {
      for (final clave in box.keys) {
        if (clave is int && clave >= nuevoId) nuevoId = clave + 1;
      }
    }

    final previa = id == null ? null : getById(id);
    final tarjeta = CreditCard(
      id: nuevoId,
      nombre: limpio,
      corte: corte,
      limite: limite,
      deletedAt: previa?.deletedAt,
    );
    await box.put(nuevoId, tarjeta.aMapa());

    if (previa != null) await DebtService.aplicarDiasDeTarjeta(tarjeta);
    return (id: nuevoId, error: null);
  }

  /// Soft delete. Los pagos ya registrados conservan sus fechas.
  static Future<void> eliminar(int id) async {
    final t = getById(id);
    if (t == null) return;

    await DebtHiveService.getCardsBox().put(
      id,
      CreditCard(
        id: t.id,
        nombre: t.nombre,
        corte: t.corte,
        limite: t.limite,
        deletedAt: DateTime.now(),
      ).aMapa(),
    );
  }
}
