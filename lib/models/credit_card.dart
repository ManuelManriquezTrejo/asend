/// Una tarjeta de crédito. Solo guarda sus días, para calcular las fechas
/// de lo que se compra con ella: no tiene saldo ni mueve dinero.
///
/// Se guarda como mapa de tipos simples, así que no necesita adapter.
class CreditCard {
  final int id;
  final String nombre;
  final int corte; // Día del mes en que corta, de 1 a 31
  final int limite; // Día límite para pagar ese corte, de 1 a 31
  final DateTime? deletedAt; // null = activa

  const CreditCard({
    required this.id,
    required this.nombre,
    required this.corte,
    required this.limite,
    this.deletedAt,
  });

  factory CreditCard.deMapa(Map mapa) {
    final eliminada = mapa['deletedAt'] as int?;
    return CreditCard(
      id: mapa['id'] as int,
      nombre: mapa['nombre'] as String,
      corte: mapa['corte'] as int,
      limite: mapa['limite'] as int,
      deletedAt: eliminada == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(eliminada),
    );
  }

  Map<String, dynamic> aMapa() => {
    'id': id,
    'nombre': nombre,
    'corte': corte,
    'limite': limite,
    'deletedAt': deletedAt?.millisecondsSinceEpoch,
  };
}

/// Con qué tarjeta se pagó una deuda.
class DebtCardInfo {
  final int tarjetaId;
  final DateTime fechaCompra;

  /// True si las fechas se cambiaron a mano. Entonces ya no siguen los
  /// días de la tarjeta.
  final bool fechasManuales;

  const DebtCardInfo({
    required this.tarjetaId,
    required this.fechaCompra,
    this.fechasManuales = false,
  });

  factory DebtCardInfo.deMapa(Map mapa) => DebtCardInfo(
    tarjetaId: mapa['tarjetaId'] as int,
    fechaCompra: DateTime.fromMillisecondsSinceEpoch(mapa['compra'] as int),
    fechasManuales: mapa['manual'] as bool,
  );

  Map<String, dynamic> aMapa() => {
    'tarjetaId': tarjetaId,
    'compra': fechaCompra.millisecondsSinceEpoch,
    'manual': fechasManuales,
  };
}
