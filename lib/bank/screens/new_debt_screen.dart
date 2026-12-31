import 'package:asend/bank/screens/edit_card_screen.dart';
import 'package:asend/bank/services/account_service.dart';
import 'package:asend/bank/services/credit_card_service.dart';
import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/bank/services/money_service.dart';
import 'package:asend/models/account.dart';
import 'package:asend/models/credit_card.dart';
import 'package:asend/models/debt.dart';
import 'package:asend/models/money_account.dart';
import 'package:asend/models/purchase.dart';
import 'package:asend/store/services/purchase_service.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:asend/theme/escala.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Cómo se paga lo que se registra.
enum _Forma {
  contado('De contado'),
  tarjeta('Tarjeta de crédito'),
  deuda('Después, sin tarjeta');

  final String titulo;

  const _Forma(this.titulo);
}

/// Registrar un gasto, desde Tienda o desde Deuda:
/// - De contado: es una compra. Descuenta en el momento de una cuenta y un
///   método de pago, y no pide fechas.
/// - Con tarjeta de crédito: es una deuda con las fechas de la tarjeta.
/// - Después, sin tarjeta: es una deuda con las fechas a mano.
///
/// Una deuda no descuenta nada hasta que se paga.
///
/// También edita una deuda o una compra. Al editar una deuda, el tipo no
/// cambia y solo se tocan los pagos pendientes. Devuelve true al cerrarse
/// si guardó o eliminó.
class NewDebtScreen extends StatefulWidget {
  /// Con una deuda, la pantalla la edita en lugar de crear una nueva.
  final Debt? editar;

  /// Con una compra de contado, la edita.
  final Purchase? compra;

  /// Desde Tienda empieza en "De contado".
  final bool desdeTienda;

  const NewDebtScreen({
    super.key,
    this.editar,
    this.compra,
    this.desdeTienda = false,
  });

  @override
  State<NewDebtScreen> createState() => _NewDebtScreenState();
}

class _NewDebtScreenState extends State<NewDebtScreen> {
  static const List<String> _mesesCortos = [
    '',
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  /// Valor de "Agregar tarjeta" en el desplegable de tarjetas.
  static const int _agregarTarjeta = -1;

  /// Opciones del desplegable, en el orden en que aparecen.
  static const Map<String, String> _tipos = {
    DebtService.recurrente: 'Pago recurrente (suscripción mensual)',
    DebtService.gasto: 'Gasto a meses',
    DebtService.unico: 'Pago único',
  };

  final _nombreCtrl = TextEditingController();
  final _montoCtrl = TextEditingController(); // Todo menos gasto a meses
  final _mesesCtrl = TextEditingController(); // Gasto
  final _totalCtrl = TextEditingController(); // Gasto
  final _mensualCtrl = TextEditingController(); // Gasto

  late _Forma _forma;
  String? _tipo;

  // Solo de contado
  int? _cuentaId;
  int? _metodoId;

  // Solo con tarjeta
  int? _tarjetaId;
  DateTime _fechaCompra = DebtService.hoy();

  /// Las fechas se cambiaron a mano: ya no siguen los días de la tarjeta.
  bool _fechasManuales = false;

  /// Cambia para redibujar el desplegable de tarjetas con la elegida.
  int _versionTarjetas = 0;

  DateTime? _fechaPago;
  DateTime? _fechaLimite;
  bool _guardando = false;

  /// En el gasto, el último campo de dinero que escribió el usuario
  /// manda: si fue el pago mensual se calcula el total, y al revés.
  bool _mandaMensual = false;

  bool get _editando => widget.editar != null || widget.compra != null;
  bool get _deContado => _forma == _Forma.contado;
  bool get _conTarjeta => _forma == _Forma.tarjeta;

  /// La deuda que se edita ya tiene alguna mensualidad pagada.
  bool _yaEmpezo = false;

  /// Las compras de antes de Dinero no tienen método y no se les pide.
  bool get _pideMetodo =>
      widget.compra == null || widget.compra!.moneyId != null;

  @override
  void initState() {
    super.initState();
    final deuda = widget.editar;
    final compra = widget.compra;

    _cuentaId = compra?.accountId ?? PurchaseService.getCuentaPreseleccionada();
    _metodoId = compra == null
        ? MoneyService.getUltimoId(MoneyService.enTienda)
        : compra.moneyId;

    if (compra != null) {
      _forma = _Forma.contado;
      _nombreCtrl.text = compra.nombre;
      _montoCtrl.text = '${compra.precio}';
    } else if (deuda != null) {
      _cargar(deuda);
    } else {
      _forma = widget.desdeTienda ? _Forma.contado : _Forma.deuda;
    }
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _montoCtrl.dispose();
    _mesesCtrl.dispose();
    _totalCtrl.dispose();
    _mensualCtrl.dispose();
    super.dispose();
  }

  /// Al editar, llena los campos con lo que falta por pagar.
  void _cargar(Debt d) {
    _tipo = d.tipo;
    _nombreCtrl.text = d.nombre;

    final pendientes = DebtService.pendientesDe(d.id);
    _cargarFechas(d);
    _yaEmpezo = DebtService.getPagadas().any((c) => c.debtId == d.id);

    final info = DebtService.tarjetaDe(d.id);
    _forma = info == null ? _Forma.deuda : _Forma.tarjeta;
    _tarjetaId = info?.tarjetaId;
    _fechasManuales = info?.fechasManuales ?? false;
    _fechaCompra =
        info?.fechaCompra ??
        DateTime(d.createdAt.year, d.createdAt.month, d.createdAt.day);

    if (d.tipo == DebtService.gasto) {
      // Los meses y el total son los que faltan, no los originales
      final total = pendientes.fold<double>(0, (s, c) => s + c.monto);
      _mesesCtrl.text = '${pendientes.length}';
      _totalCtrl.text = _numero(total);
      _mensualCtrl.text = pendientes.isEmpty
          ? ''
          : _numero(pendientes.first.monto);
    } else {
      _montoCtrl.text = _numero(d.monto);
    }
  }

  /// Fechas del siguiente pago pendiente de la deuda.
  void _cargarFechas(Debt d) {
    final pendientes = DebtService.pendientesDe(d.id);
    if (pendientes.isNotEmpty) {
      _fechaPago = pendientes.first.fechaPago;
      _fechaLimite = pendientes.first.fechaLimite;
    } else {
      _fechaPago = d.fechaInicio;
      _fechaLimite = d.fechaInicio.add(Duration(days: d.diasLimite));
    }
  }

  // ── Formatos ───────────────────────────────────────────

  /// 1000.00 se escribe 1000; 333.33 se queda igual.
  String _numero(double v) =>
      v.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), '');

  String _dinero(double v) => '\$${v.toStringAsFixed(2)}';

  String _fecha(DateTime d) => '${d.day} ${_mesesCortos[d.month]} ${d.year}';

  /// Convierte el texto a número. Acepta coma o punto como decimal.
  double? _leer(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  void _aviso(String mensaje) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  // ── Comportamiento de los campos ───────────────────────

  /// Al cambiar de tipo, el monto pasa al campo que usa el nuevo. El
  /// nombre y las fechas se conservan porque los tres tipos los usan.
  void _cambiarTipo(String? tipo) {
    if (tipo == null || tipo == _tipo) return;

    setState(() {
      if (tipo == DebtService.gasto) {
        _totalCtrl.text = _montoCtrl.text;
        _montoCtrl.clear();
      } else if (_tipo == DebtService.gasto) {
        _montoCtrl.text = _totalCtrl.text;
        _mesesCtrl.clear();
        _totalCtrl.clear();
        _mensualCtrl.clear();
        _mandaMensual = false;
      }
      _tipo = tipo;
    });
  }

  void _cambiarForma(_Forma? forma) {
    if (forma == null || forma == _forma) return;

    // De contado no hay tipo: el monto regresa a su campo
    if (forma == _Forma.contado && _tipo == DebtService.gasto) {
      _cambiarTipo(DebtService.unico);
    }

    setState(() {
      _forma = forma;
      if (forma == _Forma.tarjeta) {
        _tipo ??= DebtService.unico;
        final tarjetas = CreditCardService.getAll();
        if (_tarjetaId == null && tarjetas.length == 1) {
          _tarjetaId = tarjetas.first.id;
        }
        _calcularFechas();
      }
    });
  }

  // ── Tarjeta ────────────────────────────────────────────

  /// Pone las fechas de la tarjeta elegida. Si la deuda ya tiene pagos
  /// hechos, el siguiente corte se cuenta desde hoy y no desde la compra.
  void _calcularFechas() {
    final id = _tarjetaId;
    final tarjeta = id == null ? null : CreditCardService.getById(id);
    if (tarjeta == null) return;

    final corte = CreditCardService.corteDeCompra(
      tarjeta,
      _yaEmpezo ? DebtService.hoy() : _fechaCompra,
    );
    _fechaPago = corte;
    _fechaLimite = CreditCardService.limiteDeCorte(tarjeta, corte);
    _fechasManuales = false;
  }

  /// Elige una tarjeta, o abre la pantalla para agregar una.
  Future<void> _elegirTarjeta(int? id) async {
    if (id == null) return;

    if (id != _agregarTarjeta) {
      setState(() {
        _tarjetaId = id;
        _calcularFechas();
      });
      return;
    }

    final nueva = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => const EditCardScreen()),
    );
    if (!mounted) return;
    setState(() {
      _versionTarjetas++;
      if (nueva != null) {
        _tarjetaId = nueva;
        _calcularFechas();
      }
    });
  }

  /// Edita la tarjeta elegida. Al volver, toma sus fechas nuevas, salvo
  /// que se hayan puesto a mano.
  Future<void> _editarTarjeta() async {
    final id = _tarjetaId!;
    await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => EditCardScreen(editar: CreditCardService.getById(id)),
      ),
    );
    if (!mounted) return;

    final deuda = widget.editar;
    setState(() {
      _versionTarjetas++;
      if (CreditCardService.getById(id)?.deletedAt != null &&
          deuda == null) {
        _tarjetaId = null;
      } else if (!_fechasManuales) {
        // Una deuda que ya llevaba esta tarjeta ya quedó corregida
        if (deuda != null &&
            DebtService.tarjetaDe(deuda.id)?.tarjetaId == id) {
          _cargarFechas(deuda);
        } else {
          _calcularFechas();
        }
      }
    });
  }

  Future<void> _elegirFechaCompra() async {
    final hoy = DebtService.hoy();
    final primera = DateTime(hoy.year - 2);
    final elegida = await showDatePicker(
      context: context,
      initialDate: _fechaCompra.isBefore(primera) ? primera : _fechaCompra,
      firstDate: primera,
      lastDate: hoy,
    );
    if (elegida == null || !mounted) return;

    setState(() {
      _fechaCompra = elegida;
      _calcularFechas();
    });
  }

  /// Completa el total o el pago mensual del gasto según el último
  /// campo que se escribió.
  void _recalcularGasto() {
    final meses = int.tryParse(_mesesCtrl.text.trim());
    if (meses == null || meses < 1) return;

    if (_mandaMensual) {
      final mensual = _leer(_mensualCtrl);
      _totalCtrl.text = mensual == null ? '' : _numero(mensual * meses);
    } else {
      final total = _leer(_totalCtrl);
      _mensualCtrl.text = total == null
          ? ''
          : _numero(DebtService.repartir(total, meses).first);
    }
  }

  Future<void> _elegirFecha({required bool esLimite}) async {
    final ahora = DateTime.now();
    final primera = DateTime(ahora.year - 2);
    final ultima = DateTime(ahora.year + 10);

    var inicial = (esLimite ? (_fechaLimite ?? _fechaPago) : _fechaPago) ??
        ahora;
    if (inicial.isBefore(primera)) inicial = primera;
    if (inicial.isAfter(ultima)) inicial = ultima;

    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: primera,
      lastDate: ultima,
    );
    if (elegida == null || !mounted) return;

    setState(() {
      if (esLimite) {
        _fechaLimite = elegida;
      } else {
        _fechaPago = elegida;
      }
      if (_conTarjeta) _fechasManuales = true;
    });

    if (_conTarjeta) _aviso('Se actualizará la fecha solo para esta compra');
  }

  // ── Guardar ────────────────────────────────────────────

  /// Guarda una compra de contado, nueva o editada.
  Future<void> _guardarContado() async {
    final nombre = _nombreCtrl.text.trim();
    final precio = int.tryParse(_montoCtrl.text.trim());
    final cuentaId = _cuentaId;
    final metodoId = _metodoId;

    if (nombre.isEmpty) {
      _aviso('Escribe qué compraste');
      return;
    }
    if (precio == null || precio <= 0) {
      _aviso('Escribe un monto mayor a 0 y sin centavos');
      return;
    }
    if (cuentaId == null) {
      _aviso('Elige una cuenta. Si no tienes, créala en Banco');
      return;
    }
    if (_pideMetodo && metodoId == null) {
      _aviso('Elige un método de pago. Si no tienes, agrégalo en Banco');
      return;
    }

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final compra = widget.compra;
    setState(() => _guardando = true);

    final error = compra == null
        ? await PurchaseService.agregar(
            nombre: nombre,
            precio: precio,
            accountId: cuentaId,
            moneyId: metodoId!,
          )
        : await PurchaseService.editar(
            purchaseId: compra.id,
            nombre: nombre,
            precio: precio,
            accountId: cuentaId,
            moneyId: metodoId,
          );

    if (!mounted) return;
    setState(() => _guardando = false);

    if (error != null) {
      _aviso(error);
      return;
    }
    navigator.pop(true);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          compra == null ? 'Compra registrada' : 'Compra actualizada',
        ),
        backgroundColor: AppTheme.success,
      ),
    );
  }

  Future<void> _continuar() async {
    if (_deContado) return _guardarContado();

    final tipo = _tipo;
    final nombre = _nombreCtrl.text.trim();
    final fechaPago = _fechaPago;
    final fechaLimite = _fechaLimite;

    if (nombre.isEmpty) {
      _aviso('Escribe de qué es el pago');
      return;
    }
    if (tipo == null) {
      _aviso('Elige el tipo de pago');
      return;
    }
    if (_conTarjeta && _tarjetaId == null) {
      _aviso('Elige la tarjeta');
      return;
    }
    if (fechaPago == null) {
      _aviso('Elige la fecha de pago');
      return;
    }
    if (fechaLimite == null) {
      _aviso('Elige la fecha límite de pago');
      return;
    }

    var meses = 0;
    double? monto;

    if (tipo == DebtService.gasto) {
      meses = int.tryParse(_mesesCtrl.text.trim()) ?? 0;
      if (meses < 1) {
        _aviso('Escribe cuántos meses dura');
        return;
      }
      monto = _leer(_totalCtrl);
    } else {
      monto = _leer(_montoCtrl);
    }

    if (monto == null || monto <= 0) {
      _aviso('Escribe un monto mayor a 0');
      return;
    }
    final montoFinal = monto;

    final tarjeta = _conTarjeta
        ? DebtCardInfo(
            tarjetaId: _tarjetaId!,
            fechaCompra: _fechaCompra,
            fechasManuales: _fechasManuales,
          )
        : null;

    setState(() => _guardando = true);

    final error = widget.editar != null
        ? await DebtService.editar(
            debtId: widget.editar!.id,
            nombre: nombre,
            monto: monto,
            fechaPago: fechaPago,
            fechaLimite: fechaLimite,
            meses: meses,
            tarjeta: tarjeta,
          )
        : await DebtService.crear(
            tipo: tipo,
            nombre: nombre,
            monto: monto,
            fechaPago: fechaPago,
            fechaLimite: fechaLimite,
            meses: meses,
            tarjeta: tarjeta,
          );

    if (!mounted) return;
    setState(() => _guardando = false);

    if (error != null) {
      _aviso(error);
      return;
    }

    final navigator = Navigator.of(context);

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          _editando ? 'Cambios guardados' : 'Pago guardado',
          style: const TextStyle(color: AppTheme.textWhite),
        ),
        content: Text(
          _confirmacion(tipo, nombre, montoFinal, meses, fechaPago) +
              (tarjeta == null
                  ? ''
                  : '\n\n${CreditCardService.nombreDe(tarjeta.tarjetaId)}: '
                        'corte ${_fecha(fechaPago)}, '
                        'fecha límite ${_fecha(fechaLimite)}.'),
          style: TextStyle(color: AppTheme.textGrey, height: 1.4),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );

    navigator.pop(true);
  }

  /// Mensaje que confirma lo que se guardó.
  String _confirmacion(
    String tipo,
    String nombre,
    double monto,
    int meses,
    DateTime fechaPago,
  ) {
    if (_editando) {
      return 'Se guardaron los cambios de "$nombre". '
          'Solo se modificaron los pagos pendientes.';
    }

    if (tipo == DebtService.recurrente) {
      return 'Se ha generado un pago recurrente "$nombre" de '
          '${_dinero(monto)} los días ${fechaPago.day} de cada mes.\n\n'
          'Para eliminar el pago recurrente, ve a Pagar en la sección Banco.';
    }

    if (tipo == DebtService.gasto) {
      final montos = DebtService.repartir(monto, meses);
      var texto =
          'Se generó el gasto "$nombre": a pagar '
          '${_dinero(montos.first)} el día ${fechaPago.day} de cada mes '
          'durante $meses ${meses == 1 ? 'mes' : 'meses'}.';

      if (montos.last != montos.first) {
        texto +=
            '\n\nLa última mensualidad es de ${_dinero(montos.last)} '
            'para que el total cuadre.';
      }
      return texto;
    }

    return 'Se ha guardado un pago de ${_dinero(monto)} '
        'para el día ${_fecha(fechaPago)}.';
  }

  // ── Eliminar (solo al editar) ──────────────────────────

  Future<void> _eliminarSinPagar() async {
    final deuda = widget.editar!;
    final esSuscripcion = deuda.tipo == DebtService.recurrente;

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '¿Eliminar "${deuda.nombre}"?',
          style: const TextStyle(color: AppTheme.textWhite),
        ),
        content: Text(
          '${esSuscripcion ? 'Se recomienda cancelar primero la suscripción '
                    'antes de borrar el recordatorio.\n\n' : ''}'
          'Se eliminarán los pagos pendientes sin pagarse. '
          'Lo que ya pagaste se queda en el historial.',
          style: TextStyle(color: AppTheme.textGrey, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancelar',
              style: TextStyle(color: AppTheme.textGrey),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Eliminar',
              style: TextStyle(color: AppTheme.danger),
            ),
          ),
        ],
      ),
    );

    if (confirmado != true || !mounted) return;

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    await DebtService.eliminar(deuda.id);

    navigator.pop(true);
    messenger.showSnackBar(
      SnackBar(content: Text('"${deuda.nombre}" eliminado')),
    );
  }

  // ── Build ──────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final e = Escala(context);
    final tipo = _tipo;
    final esGasto = tipo == DebtService.gasto;

    final String titulo;
    if (widget.compra != null) {
      titulo = 'Editar compra';
    } else if (_editando) {
      titulo = 'Editar pago';
    } else {
      titulo = widget.desdeTienda ? 'Registrar compra' : 'Nuevo pago';
    }

    return Scaffold(
      appBar: AppBar(title: Text(titulo)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: e.w(5),
                  vertical: e.h(1.5),
                ),
                children: [
                  _campoTexto(
                    e,
                    titulo: _deContado
                        ? '¿Qué compraste?'
                        : '¿De qué es el pago?',
                    ctrl: _nombreCtrl,
                    ejemplo: _ejemploNombre(),
                  ),

                  // Una compra de contado ya hecha no cambia de forma
                  if (widget.compra == null) ...[
                    _titulo(e, '¿Cómo se paga?'),
                    DropdownButtonFormField<_Forma>(
                      initialValue: _forma,
                      isExpanded: true,
                      dropdownColor: AppTheme.bgDarkGrey,
                      decoration: _decoracion(e, ''),
                      items: [
                        for (final f in _Forma.values)
                          // Una deuda no se convierte en compra de contado
                          if (!_editando || f != _Forma.contado)
                            DropdownMenuItem(
                              value: f,
                              child: _textoOpcion(e, f.titulo),
                            ),
                      ],
                      onChanged: _cambiarForma,
                    ),
                  ],

                  if (_deContado) ..._camposContado(e),
                  if (_conTarjeta) ..._camposTarjeta(e),

                  if (!_deContado) ...[
                    _titulo(e, 'Tipo de pago'),
                    DropdownButtonFormField<String>(
                      initialValue: _tipo,
                      isExpanded: true,
                      dropdownColor: AppTheme.bgDarkGrey,
                      decoration: _decoracion(e, ''),
                      hint: Text(
                        'Elige el tipo de pago',
                        style: _estiloEjemplo(e),
                      ),
                      items: _tipos.entries
                          .map(
                            (t) => DropdownMenuItem<String>(
                              value: t.key,
                              child: Text(
                                t.value,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppTheme.textWhite,
                                  fontSize: e.t(3.8),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      // Al editar, el tipo ya no se puede cambiar
                      onChanged: _editando ? null : _cambiarTipo,
                    ),
                  ],

                  if (!_deContado &&
                      (tipo == DebtService.recurrente ||
                          tipo == DebtService.unico))
                    _campoNumero(
                      e,
                      titulo: 'Monto',
                      ctrl: _montoCtrl,
                      ejemplo: tipo == DebtService.recurrente
                          ? 'Ej: 199'
                          : 'Ej: 1500',
                    ),

                  if (!_deContado && esGasto) ...[
                    _campoNumero(
                      e,
                      titulo: _editando
                          ? '¿Cuántos meses faltan?'
                          : '¿Cuántos meses dura?',
                      ctrl: _mesesCtrl,
                      ejemplo: 'Ej: 12',
                      entero: true,
                      onChanged: (_) => _recalcularGasto(),
                    ),
                    _campoNumero(
                      e,
                      titulo: _editando ? 'Monto total que falta' : 'Monto total',
                      ctrl: _totalCtrl,
                      ejemplo: 'Ej: 12000',
                      onChanged: (_) {
                        _mandaMensual = false;
                        _recalcularGasto();
                      },
                    ),
                    _campoNumero(
                      e,
                      titulo: 'Pago a meses (cada mes)',
                      ctrl: _mensualCtrl,
                      ejemplo: 'Ej: 1000',
                      onChanged: (_) {
                        _mandaMensual = true;
                        _recalcularGasto();
                      },
                    ),
                  ],

                  if (!_deContado && tipo != null) ...[
                    _campoFecha(
                      e,
                      titulo: _conTarjeta
                          ? 'Fecha de corte'
                          : esGasto
                          ? (_editando
                                ? 'Fecha del próximo pago'
                                : 'Fecha del primer pago')
                          : 'Fecha de pago',
                      fecha: _fechaPago,
                      onTap: () => _elegirFecha(esLimite: false),
                    ),
                    _campoFecha(
                      e,
                      titulo: 'Fecha límite de pago',
                      fecha: _fechaLimite,
                      onTap: () => _elegirFecha(esLimite: true),
                    ),
                  ],

                  if (widget.editar != null) ...[
                    SizedBox(height: e.h(4)),
                    TextButton.icon(
                      onPressed: _eliminarSinPagar,
                      icon: Icon(
                        Icons.delete_outline,
                        color: AppTheme.danger,
                        size: e.t(5),
                      ),
                      label: Text(
                        'Eliminar sin pagar',
                        style: TextStyle(
                          color: AppTheme.danger,
                          fontSize: e.t(3.8),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Botones fijos abajo
            Padding(
              padding: EdgeInsets.fromLTRB(e.w(5), e.h(1), e.w(5), e.h(2)),
              child: Row(
                children: [
                  Flexible(
                    child: SizedBox(
                      width: double.infinity,
                      height: e.h(6.5),
                      child: OutlinedButton(
                        onPressed: _guardando
                            ? null
                            : () => Navigator.pop(context, false),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: AppTheme.textGrey),
                        ),
                        child: Text(
                          'Cancelar',
                          style: TextStyle(
                            color: AppTheme.textGrey,
                            fontSize: e.t(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: e.w(4)),
                  Flexible(
                    child: SizedBox(
                      width: double.infinity,
                      height: e.h(6.5),
                      child: ElevatedButton(
                        onPressed:
                            _guardando || (!_deContado && tipo == null)
                            ? null
                            : _continuar,
                        child: Text(
                          _deContado ? 'Guardar' : 'Continuar',
                          style: TextStyle(fontSize: e.t(4)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Campos de cada forma de pago ───────────────────────

  /// De contado: monto, cuenta y método de pago, con lo que hay en cada
  /// uno.
  List<Widget> _camposContado(Escala e) {
    final cuentas = AccountService.getCuentasMovibles();
    final dineros = MoneyService.getAll();

    // Al editar, lo que usó la compra debe estar en la lista aunque ya se
    // haya eliminado: el desplegable falla si su valor no está
    if (_cuentaId != null && !cuentas.any((c) => c.id == _cuentaId)) {
      final vieja = AccountService.getAccountByIdIncluyendoEliminadas(
        _cuentaId!,
      );
      if (vieja != null) cuentas.insert(0, vieja);
    }
    if (_metodoId != null && !dineros.any((m) => m.id == _metodoId)) {
      final viejo = MoneyService.getByIdIncluyendoEliminados(_metodoId!);
      if (viejo != null) dineros.insert(0, viejo);
    }

    return [
      _campoNumero(
        e,
        titulo: 'Monto',
        ctrl: _montoCtrl,
        ejemplo: 'Ej: 150',
        entero: true,
      ),
      _titulo(e, 'Cuenta'),
      DropdownButtonFormField<int>(
        initialValue: _cuentaId,
        isExpanded: true,
        dropdownColor: AppTheme.bgDarkGrey,
        decoration: _decoracion(e, ''),
        items: [
          for (final Account c in cuentas)
            DropdownMenuItem(value: c.id, child: _textoOpcion(e, c.name)),
        ],
        onChanged: (id) => setState(() => _cuentaId = id),
      ),
      _disponible(
        e,
        _cuentaId == null ? null : PurchaseService.getSaldoCuenta(_cuentaId!),
      ),
      if (_pideMetodo) ...[
        _titulo(e, 'Método de pago'),
        DropdownButtonFormField<int>(
          initialValue: _metodoId,
          isExpanded: true,
          dropdownColor: AppTheme.bgDarkGrey,
          decoration: _decoracion(e, ''),
          items: [
            for (final MoneyAccount m in dineros)
              DropdownMenuItem(value: m.id, child: _textoOpcion(e, m.name)),
          ],
          onChanged: (id) => setState(() => _metodoId = id),
        ),
        _disponible(
          e,
          _metodoId == null ? null : MoneyService.getById(_metodoId!)?.balance,
        ),
      ],
    ];
  }

  Widget _disponible(Escala e, double? saldo) {
    return Padding(
      padding: EdgeInsets.only(top: e.h(0.6)),
      child: Text(
        saldo == null ? 'No disponible' : 'Disponible: ${_dinero(saldo)}',
        style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.4)),
      ),
    );
  }

  /// Con tarjeta: cuál, con opción de agregar o editar, y cuándo se
  /// compró.
  List<Widget> _camposTarjeta(Escala e) {
    final tarjetas = CreditCardService.getAll();
    final id = _tarjetaId;

    // La tarjeta de una deuda puede ya estar eliminada
    if (id != null && !tarjetas.any((t) => t.id == id)) {
      final vieja = CreditCardService.getById(id);
      if (vieja != null) tarjetas.insert(0, vieja);
    }

    return [
      _titulo(e, 'Tarjeta'),
      Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              // El campo recuerda lo último que se tocó; con otra clave
              // vuelve a mostrar la tarjeta elegida
              key: ValueKey('$_versionTarjetas/$id'),
              initialValue: id,
              isExpanded: true,
              dropdownColor: AppTheme.bgDarkGrey,
              decoration: _decoracion(e, ''),
              hint: Text('Elige la tarjeta', style: _estiloEjemplo(e)),
              items: [
                for (final t in tarjetas)
                  DropdownMenuItem(
                    value: t.id,
                    child: _textoOpcion(e, t.nombre),
                  ),
                DropdownMenuItem(
                  value: _agregarTarjeta,
                  child: _textoOpcion(e, '+ Agregar tarjeta'),
                ),
              ],
              onChanged: _elegirTarjeta,
            ),
          ),
          if (id != null)
            IconButton(
              icon: Icon(Icons.edit, color: AppTheme.textHint, size: e.t(5.5)),
              tooltip: 'Editar tarjeta',
              onPressed: _editarTarjeta,
            ),
        ],
      ),
      if (!_yaEmpezo)
        _campoFecha(
          e,
          titulo: 'Fecha de compra',
          fecha: _fechaCompra,
          onTap: _elegirFechaCompra,
        ),
    ];
  }

  Widget _textoOpcion(Escala e, String texto) {
    return Text(
      texto,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(3.8)),
    );
  }

  String _ejemploNombre() {
    if (_deContado) return 'Ej: Despensa';

    switch (_tipo) {
      case DebtService.gasto:
        return 'Ej: Televisión a 12 meses';
      case DebtService.unico:
        return 'Ej: Boletos del concierto';
      default:
        return 'Ej: Netflix';
    }
  }

  // ── Piezas de la pantalla ──────────────────────────────

  /// Título de cada campo, arriba del recuadro.
  Widget _titulo(Escala e, String texto) {
    return Padding(
      padding: EdgeInsets.only(top: e.h(2), bottom: e.h(0.8)),
      child: Text(
        texto,
        style: TextStyle(
          color: AppTheme.textWhite,
          fontSize: e.t(4),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  /// Texto de ejemplo en gris claro. Desaparece al escribir.
  TextStyle _estiloEjemplo(Escala e) => TextStyle(
    color: AppTheme.textGrey.withValues(alpha: 0.6),
    fontSize: e.t(3.8),
  );

  InputDecoration _decoracion(Escala e, String ejemplo) {
    return InputDecoration(
      hintText: ejemplo.isEmpty ? null : ejemplo,
      hintStyle: _estiloEjemplo(e),
      contentPadding: EdgeInsets.symmetric(
        horizontal: e.w(4),
        vertical: e.h(1.6),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(e.t(2))),
    );
  }

  Widget _campoTexto(
    Escala e, {
    required String titulo,
    required TextEditingController ctrl,
    required String ejemplo,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo(e, titulo),
        TextField(
          controller: ctrl,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4)),
          decoration: _decoracion(e, ejemplo),
        ),
      ],
    );
  }

  Widget _campoNumero(
    Escala e, {
    required String titulo,
    required TextEditingController ctrl,
    required String ejemplo,
    bool entero = false,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo(e, titulo),
        TextField(
          controller: ctrl,
          keyboardType: entero
              ? TextInputType.number
              : const TextInputType.numberWithOptions(decimal: true),
          // Números, y en montos también punto y coma
          inputFormatters: [
            entero
                ? FilteringTextInputFormatter.digitsOnly
                : FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4)),
          decoration: _decoracion(
            e,
            ejemplo,
          ).copyWith(prefixText: entero ? null : '\$ '),
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _campoFecha(
    Escala e, {
    required String titulo,
    required DateTime? fecha,
    required VoidCallback onTap,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo(e, titulo),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(e.t(2)),
          child: InputDecorator(
            isEmpty: fecha == null,
            decoration: _decoracion(e, 'Toca para elegir la fecha').copyWith(
              suffixIcon: Icon(
                Icons.calendar_today,
                color: AppTheme.textHint,
                size: e.t(5),
              ),
            ),
            child: Text(
              fecha == null ? '' : _fecha(fecha),
              style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4)),
            ),
          ),
        ),
      ],
    );
  }
}