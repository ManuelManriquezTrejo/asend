import 'dart:math';

import 'package:asend/bank/services/debt_chart_service.dart';
import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/models/debt_installment.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:asend/theme/escala.dart';
import 'package:flutter/material.dart';

/// Gráfica de Deuda: una columna por mes, dividida en un bloque por cada
/// pago. Caben hasta 12 meses; los demás se ven deslizando. Al tocar una
/// columna, abajo aparece la lista de pagos de ese mes. Los ya pagados
/// salen en gris en la lista, pero no en la columna.
class DebtChart extends StatefulWidget {
  final List<DebtChartMonth> meses;

  /// Se llama al tocar un pago de la lista.
  final ValueChanged<DebtInstallment> onTocarPago;

  const DebtChart({super.key, required this.meses, required this.onTocarPago});

  @override
  State<DebtChart> createState() => _DebtChartState();
}

class _DebtChartState extends State<DebtChart> {
  /// Columnas visibles sin deslizar.
  static const int _maxVisibles = 12;

  static const List<String> _nombresMes = [
    '',
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  final ScrollController _scroll = ScrollController();

  /// Mes elegido. Empieza en el actual, si tiene columna.
  int _seleccionado = DebtChartService.claveMes(DebtService.hoy());

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _dinero(double v) => '\$${v.toStringAsFixed(2)}';

  /// Monto corto para que quepa arriba de una columna angosta.
  String _corto(double v) {
    if (v < 1000) return '\$${v.round()}';
    final miles = v / 1000;
    return '\$${miles.toStringAsFixed(miles < 100 ? 1 : 0)}k';
  }

  String _mesCorto(int mes) => _nombresMes[mes].substring(0, 3).toLowerCase();

  @override
  Widget build(BuildContext context) {
    final e = Escala(context);

    // Si el mes elegido no tiene columna (ya se pagó completo), se usa el
    // siguiente mes por pagar, o el primero si solo quedan vencidos
    final actual = DebtChartService.claveMes(DebtService.hoy());
    final mes = widget.meses.firstWhere(
      (m) => m.clave == _seleccionado,
      orElse: () => widget.meses.firstWhere(
        (m) => m.clave >= actual,
        orElse: () => widget.meses.first,
      ),
    );

    return Column(
      children: [
        Expanded(flex: 2, child: _columnas(e, mes.clave)),
        SizedBox(height: e.h(0.8)),
        _leyenda(e),
        Divider(color: AppTheme.textHint, height: e.h(2)),
        Expanded(flex: 1, child: _detalle(e, mes)),
      ],
    );
  }

  // ── Columnas ───────────────────────────────────────────

  Widget _columnas(Escala e, int claveElegida) {
    final meses = widget.meses;
    final maximo = meses.map((m) => m.total).reduce(max);
    final conScroll = meses.length > _maxVisibles;

    // Lugar a la derecha para que quepa el monto en diagonal de la
    // última columna
    final margen = e.t(7);

    return LayoutBuilder(
      builder: (context, medidas) {
        final ancho =
            (medidas.maxWidth - margen) / min(meses.length, _maxVisibles);

        return Scrollbar(
          controller: _scroll,
          thumbVisibility: conScroll,
          child: ListView.builder(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            physics: conScroll ? null : const NeverScrollableScrollPhysics(),
            // Espacio para que la barra de scroll no tape los meses
            padding: EdgeInsets.only(
              right: margen,
              bottom: conScroll ? e.h(1.2) : 0,
            ),
            itemExtent: ancho,
            itemCount: meses.length,
            itemBuilder: (context, i) => _columna(
              e,
              meses[i],
              maximo: maximo,
              elegida: meses[i].clave == claveElegida,
              // El año sale en la primera columna y en cada enero
              conAnio: i == 0 || meses[i].mes == 1,
            ),
          ),
        );
      },
    );
  }

  Widget _columna(
    Escala e,
    DebtChartMonth mes, {
    required double maximo,
    required bool elegida,
    required bool conAnio,
  }) {
    final colorTexto = elegida ? AppTheme.textWhite : AppTheme.textGrey;

    return Semantics(
      button: true,
      selected: elegida,
      label: '${_nombresMes[mes.mes]} ${mes.anio}, ${_dinero(mes.total)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _seleccionado = mes.clave),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: e.h(0.4)),
          decoration: BoxDecoration(
            color: elegida
                ? AppTheme.textWhite.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(e.t(1.5)),
          ),
          child: Column(
            children: [
              SizedBox(
                height: e.t(10.5),
                width: double.infinity,
                child: CustomPaint(
                  painter: _MontoPainter(
                    texto: mes.total > 0 ? _corto(mes.total) : '',
                    estilo: TextStyle(color: colorTexto, fontSize: e.t(3)),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: e.h(0.3)),
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _ColumnaPainter(
                      montos: [for (final p in mes.pagos) p.monto],
                      colores: [
                        for (final p in mes.pagos)
                          DebtChartService.colorDePago(p),
                      ],
                      maximo: maximo,
                      anchoMaximo: e.t(11),
                      separador: AppTheme.bgDarkGrey,
                      base: AppTheme.textHint,
                    ),
                  ),
                ),
              ),
              _etiqueta(e, _mesCorto(mes.mes), colorTexto),
              _etiqueta(e, conAnio ? '${mes.anio}' : '', colorTexto),
            ],
          ),
        ),
      ),
    );
  }

  /// Texto de una línea que se encoge si la columna es muy angosta.
  Widget _etiqueta(Escala e, String texto, Color color) {
    return SizedBox(
      height: e.t(4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          texto,
          style: TextStyle(color: color, fontSize: e.t(3)),
        ),
      ),
    );
  }

  // ── Leyenda ────────────────────────────────────────────

  /// Qué significa cada color. Vencidos solo sale si hay.
  Widget _leyenda(Escala e) {
    final pagos = widget.meses.expand((m) => m.pagos).toList();

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: e.w(3),
      runSpacing: e.h(0.3),
      children: [
        for (final grupo in DebtChartGroup.values)
          _marca(e, grupo.titulo, DebtChartService.colorDe(grupo)),
        if (pagos.any((p) => p.vencido))
          _marca(e, 'Vencidos', AppTheme.danger),
      ],
    );
  }

  Widget _marca(Escala e, String texto, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _punto(e, color),
        SizedBox(width: e.w(1)),
        Text(
          texto,
          style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(2.9)),
        ),
      ],
    );
  }

  Widget _punto(Escala e, Color color) {
    return Container(
      width: e.t(2.6),
      height: e.t(2.6),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }

  // ── Detalle del mes ────────────────────────────────────

  Widget _detalle(Escala e, DebtChartMonth mes) {
    // De arriba hacia abajo, igual que se ve la columna, y al final los
    // ya pagados
    final pagos = [...mes.pagos.reversed, ...mes.pagados];

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${_nombresMes[mes.mes]} ${mes.anio}',
                style: TextStyle(
                  color: AppTheme.textWhite,
                  fontSize: e.t(3.9),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${mes.pagados.isEmpty ? 'Total' : 'Falta'} '
              '${_dinero(mes.total)}',
              style: TextStyle(
                color: AppTheme.textWhite,
                fontSize: e.t(3.9),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        SizedBox(height: e.h(0.5)),
        Expanded(
          child: pagos.isEmpty
              ? Center(
                  child: Text(
                    'Sin pagos este mes',
                    style: TextStyle(
                      color: AppTheme.textGrey,
                      fontSize: e.t(3.5),
                    ),
                  ),
                )
              : ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final p in pagos) _renglon(e, p),
                    if (mes.pagados.isNotEmpty) _yaPagado(e, mes),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _renglon(Escala e, DebtChartItem pago) {
    final estado = pago.pagado
        ? ' · Pagado'
        : pago.vencido
        ? ' · Vencido'
        : '';
    final colorTexto = pago.pagado
        ? AppTheme.textHint
        : pago.vencido
        ? AppTheme.danger
        : AppTheme.textGrey;

    // Solo cuenta un toque: si el dedo se desliza, la lista se mueve y no
    // se abre nada
    return InkWell(
      onTap: () => widget.onTocarPago(pago.cuota),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: e.h(0.9)),
        child: Row(
          children: [
            _punto(e, DebtChartService.colorDePago(pago)),
            SizedBox(width: e.w(2)),
            Expanded(
              child: Text(
                '${pago.nombre} · ${DebtService.fechasDe(pago.cuota)}$estado',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colorTexto,
                  fontSize: e.t(3.6),
                ),
              ),
            ),
            SizedBox(width: e.w(2)),
            Text(
              _dinero(pago.monto),
              style: TextStyle(
                color: pago.pagado ? AppTheme.textHint : AppTheme.textWhite,
                fontSize: e.t(3.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Cuánto se lleva pagado del mes.
  Widget _yaPagado(Escala e, DebtChartMonth mes) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: e.h(0.4)),
      child: Text(
        'Ya pagado ${_dinero(mes.totalPagado)}',
        textAlign: TextAlign.right,
        style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.3)),
      ),
    );
  }
}

/// Escribe el monto de un mes en diagonal, desde el centro de su columna
/// hacia arriba a la derecha, para que no se encime con el de al lado.
class _MontoPainter extends CustomPainter {
  final String texto;
  final TextStyle estilo;

  const _MontoPainter({required this.texto, required this.estilo});

  @override
  void paint(Canvas canvas, Size size) {
    if (texto.isEmpty) return;

    final letras = TextPainter(
      text: TextSpan(text: texto, style: estilo),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    canvas.save();
    canvas.translate(size.width / 2, size.height);
    canvas.rotate(-pi / 4);
    letras.paint(canvas, Offset(0, -letras.height));
    canvas.restore();
    letras.dispose();
  }

  @override
  bool shouldRepaint(_MontoPainter anterior) =>
      anterior.texto != texto || anterior.estilo != estilo;
}

/// Dibuja una columna de abajo hacia arriba, con un bloque por pago y una
/// línea delgada entre bloques. Todos los meses usan la misma escala, así
/// que un pago de 900 mide exactamente 9 veces lo que uno de 100.
class _ColumnaPainter extends CustomPainter {
  final List<double> montos;
  final List<Color> colores;
  final double maximo; // Total del mes más alto: ocupa toda la altura
  final double anchoMaximo;
  final Color separador;
  final Color base;

  /// Desde qué alto un bloque lleva línea de separación. En uno más chico
  /// la línea lo taparía.
  static const double _altoConLinea = 3;

  const _ColumnaPainter({
    required this.montos,
    required this.colores,
    required this.maximo,
    required this.anchoMaximo,
    required this.separador,
    required this.base,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final ancho = min(size.width * 0.7, anchoMaximo);
    final x = (size.width - ancho) / 2;
    final pincel = Paint();

    if (montos.isNotEmpty && maximo > 0) {
      var y = size.height;
      for (var i = 0; i < montos.length; i++) {
        final alto = montos[i] / maximo * size.height;
        pincel.color = colores[i];
        canvas.drawRect(Rect.fromLTWH(x, y - alto, ancho, alto), pincel);

        if (i > 0 && alto >= _altoConLinea) {
          pincel.color = separador;
          canvas.drawRect(Rect.fromLTWH(x, y - 1, ancho, 1), pincel);
        }
        y -= alto;
      }
    }

    // Línea del piso, para que un mes vacío también se note
    pincel.color = base;
    canvas.drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), pincel);
  }

  @override
  bool shouldRepaint(_ColumnaPainter anterior) => true;
}
