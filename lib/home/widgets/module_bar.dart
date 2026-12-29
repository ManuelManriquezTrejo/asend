import 'dart:async';

import 'package:asend/bank/screens/bank_screen.dart';
import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/bank/services/fund_service.dart';
import 'package:asend/bank/services/reconciliation_service.dart';
import 'package:asend/birthdays/screens/birthdays_screen.dart';
import 'package:asend/body/screens/body_screen.dart';
import 'package:asend/charts/screens/charts_menu_screen.dart';
import 'package:asend/cashout/screens/cash_out_screen.dart';
import 'package:asend/cashout/services/cash_out_config_service.dart';
import 'package:asend/goals/screens/goals_screen.dart';
import 'package:asend/gym/screens/gym_screen.dart';
import 'package:asend/home/services/module_layout_service.dart';
import 'package:asend/missions/screens/mission_board_screen.dart';
import 'package:asend/routine/screens/routine_list_screen.dart';
import 'package:asend/settings/services/app_settings_service.dart';
import 'package:asend/stats/screens/stats_screen.dart';
import 'package:asend/store/screens/store_screen.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:asend/theme/notification_dot.dart';
import 'package:flutter/material.dart';

/// Un botón del inicio. Con [destino] es un módulo y abre su pantalla;
/// sin él es una sección y despliega los botones que lleva dentro.
class _Boton {
  final String id;
  final IconData icono;
  final String etiqueta;
  final Widget Function()? destino;
  final bool Function()? aviso;

  const _Boton(this.id, this.icono, this.etiqueta, [this.destino, this.aviso]);

  bool get esSeccion => destino == null;

  /// Punto rojo: un módulo que necesita revisión, o una sección que lleva
  /// dentro alguno así.
  bool get tieneAviso => esSeccion
      ? _botonesDe(id).any((b) => b.tieneAviso)
      : aviso?.call() ?? false;
}

/// Todos los botones que existen. Dónde va cada uno lo decide
/// ModuleLayoutService.
final Map<String, _Boton> _botones = {
  for (final b in [
    const _Boton('economia', Icons.account_balance_wallet, 'Economía'),
    const _Boton('actividades', Icons.bolt, 'Actividades'),
    const _Boton('datos', Icons.insights, 'Datos'),
    _Boton(
      'banco',
      Icons.account_balance,
      'Banco',
      () => const BankScreen(),
      // Fondos con cuentas eliminadas, un pago de deuda para hoy
      // o un cuadre con diferencia
      () =>
          FundService.hayFondosConProblema() ||
          DebtService.hayPagoParaHoy() ||
          ReconciliationService.hayDiferencias(),
    ),
    _Boton(
      'pagos',
      Icons.payments,
      'Pagos',
      () => const CashOutScreen(),
      CashOutConfigService.tieneCuentaEliminada,
    ),
    _Boton('tienda', Icons.shopping_basket, 'Tienda', () => const StoreScreen()),
    _Boton('metas', Icons.savings, 'Metas', () => const GoalsScreen()),
    _Boton('stats', Icons.auto_awesome, 'Stats', () => const StatsScreen()),
    _Boton('rutina', Icons.checklist, 'Rutina', () => const RoutineListScreen()),
    _Boton('misiones', Icons.map, 'Misiones', () => const MissionBoardScreen()),
    _Boton(
      'graficas',
      Icons.show_chart,
      'Gráficas',
      () => const ChartsMenuScreen(),
    ),
    _Boton('gym', Icons.fitness_center, 'Gym', () => const GymScreen()),
    _Boton('medidas', Icons.straighten, 'Medidas', () => const BodyScreen()),
    _Boton('cumpleanos', Icons.cake, 'Cumpleaños', () => const BirthdaysScreen()),
  ])
    b.id: b,
};

/// Botones que se ven en un lugar, en orden. Stats solo se ve con su
/// interruptor encendido, pero conserva su lugar.
List<_Boton> _botonesDe(String lugar) => [
  for (final id in ModuleLayoutService.botonesDe(lugar))
    if (id != 'stats' || AppSettingsService.statsActivo()) _botones[id]!,
];

// ── Medidas de la barra ────────────────────────────────────

/// Margen a los lados de la barra.
const double _margen = 16;

/// Ancho de cada botón cuando hay 1 o 2 en la fila.
const double _anchoSuelto = 84;

/// Ancho de cada botón dentro de una sección.
const double _anchoEnMenu = 84;

/// Con más botones que estos, una sección los muestra en 2 columnas.
const int _maxEnColumna = 4;

/// Reparte la barra en filas: hasta 4 en una sola, 5 en 2 arriba y 3
/// abajo, y 6 en 3 y 3.
List<List<_Boton>> _filasDeLaBarra() {
  final botones = _botonesDe(ModuleLayoutService.barra);
  if (botones.length <= 4) return [botones];
  final arriba = botones.length - 3;
  return [botones.sublist(0, arriba), botones.sublist(arriba)];
}

/// Centro horizontal del botón [i] en una fila de [cuantos]. Con 1 o 2,
/// los espacios a los lados y entre ellos son iguales; con más, cada uno
/// ocupa su parte de la fila.
double _centroEnFila(int i, int cuantos, double ancho) {
  if (cuantos > 2) return ancho * (i + 0.5) / cuantos;
  final espacio = (ancho - cuantos * _anchoSuelto) / (cuantos + 1);
  return espacio * (i + 1) + _anchoSuelto * (i + 0.5);
}

/// Mueve un botón. Si no se puede, dice por qué. Devuelve true si cambió.
Future<bool> _mover(
  BuildContext context,
  String id,
  String lugar, {
  String? junto,
  bool despues = false,
}) async {
  final error = await ModuleLayoutService.mover(
    id,
    lugar,
    junto: junto,
    despues: despues,
  );
  if (error == null) return true;
  if (!context.mounted) return false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(error, style: const TextStyle(color: AppTheme.textWhite)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Aceptar'),
        ),
      ],
    ),
  );
  return false;
}

/// Barra inferior del inicio, con hasta 6 botones. Un módulo abre su
/// pantalla. Una sección oscurece el fondo y despliega sus botones.
///
/// Todos se mueven dejándolos presionados y arrastrándolos: a otro lugar
/// de la barra, dentro de una sección o fuera de ella.
class ModuleBar extends StatefulWidget {
  /// Se llama al volver de un módulo, para refrescar el main.
  final VoidCallback onVolver;

  const ModuleBar({super.key, required this.onVolver});

  @override
  State<ModuleBar> createState() => _ModuleBarState();
}

class _ModuleBarState extends State<ModuleBar> {
  @override
  Widget build(BuildContext context) {
    return _Barra(abierta: null, onTocar: _tocar, onCambio: _refrescar);
  }

  void _refrescar() {
    if (mounted) setState(() {});
  }

  void _tocar(_Boton boton) {
    if (!boton.esSeccion) {
      _abrirModulo(boton);
    } else if (_botonesDe(boton.id).isNotEmpty) {
      _abrirMenu(boton.id);
    }
  }

  void _abrirModulo(_Boton boton) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => boton.destino!()),
    ).then((_) => widget.onVolver());
  }

  void _abrirMenu(String seccion) {
    // Se captura antes de abrir, porque se usa después de cerrar el menú
    final navigator = Navigator.of(context);

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cerrar menú',
      barrierColor: AppTheme.bgDark.withValues(alpha: 0.85),
      transitionDuration: const Duration(milliseconds: 180),
      // El fondo se oscurece solo; los botones animan su propia entrada
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          child,
      pageBuilder: (context, animation, secondaryAnimation) => _MenuAbierto(
        seccionInicial: seccion,
        onCambio: _refrescar,
        onElegir: (boton) {
          navigator.pop(); // Cerrar el menú antes de navegar
          _abrirModulo(boton);
        },
      ),
    );
  }
}

/// Capa sobre el fondo oscuro. Redibuja la barra en la misma posición y
/// encima los botones de la sección abierta. Permite cambiar de sección
/// sin cerrar el menú, y entrar a una que esté dentro de otra.
class _MenuAbierto extends StatefulWidget {
  final String seccionInicial;
  final ValueChanged<_Boton> onElegir;

  /// Se llama cuando un botón cambia de lugar.
  final VoidCallback onCambio;

  const _MenuAbierto({
    required this.seccionInicial,
    required this.onElegir,
    required this.onCambio,
  });

  @override
  State<_MenuAbierto> createState() => _MenuAbiertoState();
}

class _MenuAbiertoState extends State<_MenuAbierto> {
  /// Secciones abiertas, de la que está en la barra a la que se ve.
  late List<String> _ruta = [widget.seccionInicial];

  void _abrir(String seccion) {
    if (!mounted || _ruta.last == seccion) return;
    setState(() => _ruta = ModuleLayoutService.rutaDe(seccion));
  }

  void _regresar() => setState(() => _ruta.removeLast());

  /// Redibuja después de mover un botón. La ruta se vuelve a sacar porque
  /// pudo moverse alguna de las secciones abiertas.
  void _alCambiar() {
    widget.onCambio();
    if (!mounted) return;
    setState(() => _ruta = ModuleLayoutService.rutaDe(_ruta.last));
  }

  void _tocarEnBarra(_Boton boton) {
    if (!boton.esSeccion) {
      widget.onElegir(boton);
    } else if (boton.id == _ruta.first) {
      // El mismo botón regresa a su contenido, o cierra si ya se ve
      if (_ruta.length > 1) {
        setState(() => _ruta = [boton.id]);
      } else {
        Navigator.of(context).pop();
      }
    } else if (_botonesDe(boton.id).isNotEmpty) {
      _abrir(boton.id);
    }
  }

  void _tocarEnMenu(_Boton boton) {
    if (!boton.esSeccion) {
      widget.onElegir(boton);
    } else if (_botonesDe(boton.id).isNotEmpty) {
      _abrir(boton.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Dentro de una sección anidada, la flecha de atrás regresa a la
    // anterior. En la primera, cierra el menú.
    return PopScope(
      canPop: _ruta.length == 1,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) _regresar();
      },
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          // Transparente: los toques fuera de los botones cierran el menú
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: LayoutBuilder(builder: _contenido)),
                _Barra(
                  abierta: _ruta.first,
                  onTocar: _tocarEnBarra,
                  onCambio: _alCambiar,
                  onAbrirSeccion: _abrir,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Los botones de la sección abierta, arriba de la barra y alineados
  /// con el botón de su sección.
  Widget _contenido(BuildContext context, BoxConstraints medidas) {
    final seccion = _ruta.last;
    final botones = _botonesDe(seccion);
    final columnas = botones.length > _maxEnColumna ? 2 : 1;
    final ancho = medidas.maxWidth;
    final anchoMenu = _anchoEnMenu * columnas;
    final izquierda = (_centroEnBarra(ancho) - anchoMenu / 2)
        .clamp(0.0, ancho - anchoMenu)
        .toDouble();

    return SizedBox(
      width: ancho,
      child: Align(
        alignment: Alignment.bottomLeft,
        heightFactor: 1,
        child: Padding(
          padding: EdgeInsets.only(left: izquierda),
          child: SizedBox(
            width: anchoMenu,
            // Soltar en un hueco de la sección lo deja al final
            child: DragTarget<String>(
              onAcceptWithDetails: (soltado) async {
                if (await _mover(context, soltado.data, seccion)) _alCambiar();
              },
              builder: (context, encima, _) => SingleChildScrollView(
                reverse: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_ruta.length > 1) _encabezado(seccion),
                    if (botones.isEmpty) _vacia(),
                    Wrap(
                      children: [
                        for (var i = 0; i < botones.length; i++)
                          _opcion(
                            botones[i],
                            seccion,
                            enColumna: columnas == 1,
                            // 0 = la fila justo encima de la barra
                            distancia:
                                (botones.length - 1) ~/ columnas - i ~/ columnas,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Centro del botón de la barra que está abierto.
  double _centroEnBarra(double ancho) {
    for (final fila in _filasDeLaBarra()) {
      final i = fila.indexWhere((b) => b.id == _ruta.first);
      if (i != -1) {
        return _margen + _centroEnFila(i, fila.length, ancho - 2 * _margen);
      }
    }
    return ancho / 2;
  }

  /// Un botón de la sección. Brotan hacia arriba: el más cercano a la
  /// barra aparece primero.
  Widget _opcion(
    _Boton boton,
    String seccion, {
    required bool enColumna,
    required int distancia,
  }) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('$seccion/${boton.id}'),
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 140 + 50 * distancia),
      curve: Curves.easeOut,
      builder: (context, valor, child) => Opacity(
        opacity: valor,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - valor)),
          child: child,
        ),
      ),
      child: SizedBox(
        width: _anchoEnMenu,
        child: _BotonMovible(
          boton: boton,
          lugar: seccion,
          enColumna: enColumna,
          enMenu: true,
          onTap: () => _tocarEnMenu(boton),
          onCambio: _alCambiar,
          onAbrirSeccion: _abrir,
        ),
      ),
    );
  }

  /// Nombre de la sección anidada, con flecha para regresar.
  Widget _encabezado(String seccion) {
    return InkWell(
      onTap: _regresar,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: FittedBox(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.arrow_back, color: AppTheme.textWhite, size: 14),
              const SizedBox(width: 4),
              Text(
                _botones[seccion]!.etiqueta,
                style: const TextStyle(color: AppTheme.textWhite, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _vacia() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(
        'Arrastra un botón aquí',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.textGrey, fontSize: 11),
      ),
    );
  }
}

/// Los botones de la barra. Se dibuja igual en el inicio y sobre el fondo
/// oscuro, así quedan exactamente en el mismo lugar.
class _Barra extends StatelessWidget {
  final String? abierta;
  final ValueChanged<_Boton> onTocar;
  final VoidCallback onCambio;

  /// Abre una sección al detenerse encima mientras se arrastra.
  final ValueChanged<String>? onAbrirSeccion;

  const _Barra({
    required this.abierta,
    required this.onTocar,
    required this.onCambio,
    this.onAbrirSeccion,
  });

  @override
  Widget build(BuildContext context) {
    final filas = _filasDeLaBarra();

    // Soltar en un hueco de la barra lo saca de su sección
    return DragTarget<String>(
      onAcceptWithDetails: (soltado) async {
        final junto = _siguienteA(context, soltado.offset);
        final cambio = await _mover(
          context,
          soltado.data,
          ModuleLayoutService.barra,
          junto: junto,
        );
        if (cambio) onCambio();
      },
      builder: (context, encima, _) => Container(
        color: encima.isEmpty
            ? Colors.transparent
            : AppTheme.textWhite.withValues(alpha: 0.08),
        padding: EdgeInsets.fromLTRB(
          _margen,
          16,
          _margen,
          MediaQuery.of(context).size.height * 0.02,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < filas.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _fila(filas[i]),
            ],
          ],
        ),
      ),
    );
  }

  /// En una barra de una fila, el botón que queda a la derecha de donde
  /// se soltó. Null = al final.
  String? _siguienteA(BuildContext context, Offset punto) {
    final filas = _filasDeLaBarra();
    final caja = context.findRenderObject();
    if (filas.length > 1 || caja is! RenderBox) return null;

    final x = caja.globalToLocal(punto).dx - _margen;
    final fila = filas.first;
    for (var i = 0; i < fila.length; i++) {
      final centro = _centroEnFila(
        i,
        fila.length,
        caja.size.width - 2 * _margen,
      );
      if (x < centro) return fila[i].id;
    }
    return null;
  }

  Widget _fila(List<_Boton> fila) {
    final sueltos = fila.length <= 2;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final boton in fila)
          if (sueltos)
            SizedBox(
              key: ValueKey(boton.id),
              width: _anchoSuelto,
              child: _boton(boton),
            )
          else
            Expanded(key: ValueKey(boton.id), child: _boton(boton)),
      ],
    );
  }

  Widget _boton(_Boton boton) {
    return _BotonMovible(
      boton: boton,
      lugar: ModuleLayoutService.barra,
      enColumna: false,
      activo: abierta == boton.id,
      apagado: abierta != null && abierta != boton.id,
      onTap: () => onTocar(boton),
      onCambio: onCambio,
      onAbrirSeccion: onAbrirSeccion,
    );
  }
}

/// Dónde caería lo que se está arrastrando sobre un botón.
enum _Zona { antes, dentro, despues }

/// Un botón que se toca para abrirlo, se deja presionado para arrastrarlo
/// y recibe a otros encima.
///
/// En las orillas, el que se arrastra queda antes o después. En el centro
/// de una sección, queda dentro de ella.
class _BotonMovible extends StatefulWidget {
  final _Boton boton;
  final String lugar; // Dónde está este botón
  final bool enColumna; // Va uno debajo de otro, no al lado
  final bool enMenu;
  final bool activo;
  final bool apagado;
  final VoidCallback onTap;
  final VoidCallback onCambio;
  final ValueChanged<String>? onAbrirSeccion;

  const _BotonMovible({
    required this.boton,
    required this.lugar,
    required this.enColumna,
    required this.onTap,
    required this.onCambio,
    this.enMenu = false,
    this.activo = false,
    this.apagado = false,
    this.onAbrirSeccion,
  });

  @override
  State<_BotonMovible> createState() => _BotonMovibleState();
}

class _BotonMovibleState extends State<_BotonMovible> {
  /// Cuánto hay que detenerse sobre una sección para que se abra.
  static const Duration _esperaParaAbrir = Duration(milliseconds: 700);

  _Zona? _zona;
  Timer? _paraAbrir;

  @override
  void dispose() {
    _paraAbrir?.cancel();
    super.dispose();
  }

  /// Zona según dónde está el dedo, o null si es el mismo botón.
  _Zona? _calcular(DragTargetDetails<String> arrastrado) {
    final caja = context.findRenderObject();
    if (arrastrado.data == widget.boton.id || caja is! RenderBox) return null;

    final punto = caja.globalToLocal(arrastrado.offset);
    final parte = widget.enColumna
        ? punto.dy / caja.size.height
        : punto.dx / caja.size.width;

    final recibe =
        widget.boton.esSeccion &&
        ModuleLayoutService.puedeIrEn(arrastrado.data, widget.boton.id);
    if (recibe && parte > 0.25 && parte < 0.75) return _Zona.dentro;
    return parte < 0.5 ? _Zona.antes : _Zona.despues;
  }

  void _cambiarZona(_Zona? zona) {
    if (zona == _zona) return;

    _paraAbrir?.cancel();
    if (zona == _Zona.dentro && widget.onAbrirSeccion != null) {
      _paraAbrir = Timer(_esperaParaAbrir, () {
        widget.onAbrirSeccion!(widget.boton.id);
      });
    }
    setState(() => _zona = zona);
  }

  Future<void> _soltar(DragTargetDetails<String> soltado) async {
    final zona = _calcular(soltado);
    _cambiarZona(null);
    if (zona == null) return;

    final dentro = zona == _Zona.dentro;
    final cambio = await _mover(
      context,
      soltado.data,
      dentro ? widget.boton.id : widget.lugar,
      junto: dentro ? null : widget.boton.id,
      despues: zona == _Zona.despues,
    );
    if (cambio) widget.onCambio();
  }

  /// Línea blanca del lado donde quedaría el que se arrastra.
  BoxDecoration get _marca {
    const linea = BorderSide(color: AppTheme.textWhite, width: 3);
    final antes = _zona == _Zona.antes;
    final despues = _zona == _Zona.despues;

    return BoxDecoration(
      border: widget.enColumna
          ? Border(
              top: antes ? linea : BorderSide.none,
              bottom: despues ? linea : BorderSide.none,
            )
          : Border(
              left: antes ? linea : BorderSide.none,
              right: despues ? linea : BorderSide.none,
            ),
    );
  }

  _Circulo _circulo({bool activo = false}) => _Circulo(
    icono: widget.boton.icono,
    etiqueta: widget.boton.etiqueta,
    tamano: widget.enMenu ? 48 : 56,
    enMenu: widget.enMenu,
    activo: activo,
    apagado: widget.apagado,
    aviso: widget.boton.tieneAviso,
    onTap: widget.onTap,
  );

  @override
  Widget build(BuildContext context) {
    final recibiendo = _zona == _Zona.dentro;

    return DragTarget<String>(
      // También acepta al mismo botón, para que soltarlo en su lugar no
      // cuente como soltarlo en el hueco de atrás
      onMove: (arrastrado) => _cambiarZona(_calcular(arrastrado)),
      onLeave: (_) => _cambiarZona(null),
      onAcceptWithDetails: _soltar,
      builder: (context, encima, _) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: _marca,
        child: Padding(
          padding: EdgeInsets.only(bottom: widget.enMenu ? 12 : 0),
          child: Center(
            heightFactor: 1,
            child: LongPressDraggable<String>(
              data: widget.boton.id,
              // La posición que se reporta es la del dedo
              dragAnchorStrategy: pointerDragAnchorStrategy,
              feedback: FractionalTranslation(
                translation: const Offset(-0.5, -0.6),
                child: Material(
                  type: MaterialType.transparency,
                  child: _circulo(activo: true),
                ),
              ),
              childWhenDragging: Opacity(opacity: 0.3, child: _circulo()),
              child: AnimatedScale(
                scale: recibiendo ? 1.2 : 1,
                duration: const Duration(milliseconds: 120),
                child: _circulo(activo: widget.activo || recibiendo),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón circular con etiqueta debajo. Mismo formato en barra y menús.
class _Circulo extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final VoidCallback onTap;
  final double tamano;
  final bool activo; // Su menú está abierto o va a recibir otro: aro blanco
  final bool apagado; // Otra sección está abierta: se ve tenue
  final bool enMenu; // Etiqueta más clara sobre el fondo oscuro
  final bool aviso; // Algo dentro necesita revisión: punto rojo

  const _Circulo({
    required this.icono,
    required this.etiqueta,
    required this.onTap,
    required this.tamano,
    this.activo = false,
    this.apagado = false,
    this.enMenu = false,
    this.aviso = false,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: apagado ? 0.4 : 1.0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Punto rojo si algo dentro necesita revisión
          NotificationDot(
            visible: aviso,
            tamano: 14,
            child: Material(
              color: AppTheme.primary,
              shape: CircleBorder(
                side: activo
                    ? const BorderSide(color: AppTheme.textWhite, width: 2)
                    : BorderSide.none,
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  width: tamano,
                  height: tamano,
                  child: Icon(
                    icono,
                    color: AppTheme.onPrimary,
                    size: tamano * 0.46,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            etiqueta,
            style: TextStyle(
              color: enMenu ? AppTheme.textWhite : AppTheme.textGrey,
              fontSize: 9,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
