import 'package:asend/birthdays/services/birthday_section_service.dart';
import 'package:asend/birthdays/services/birthday_service.dart';
import 'package:asend/models/birthday.dart';
import 'package:asend/models/birthday_section.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:asend/theme/escala.dart';
import 'package:flutter/material.dart';

/// Pantalla de una persona: su fecha y sus apartados de información.
///
/// Los cambios se quedan en la pantalla hasta tocar Guardar. Devuelve
/// true al cerrarse si se guardó.
class BirthdayDetailScreen extends StatefulWidget {
  final Birthday persona;

  const BirthdayDetailScreen({super.key, required this.persona});

  @override
  State<BirthdayDetailScreen> createState() => _BirthdayDetailScreenState();
}

class _BirthdayDetailScreenState extends State<BirthdayDetailScreen> {
  static const List<String> _meses = [
    '',
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  late List<BirthdaySection> _secciones = BirthdaySectionService.getSecciones(
    widget.persona,
  );

  // Un campo por apartado: en las listas es el elemento que se está
  // escribiendo y en los de texto es todo el contenido
  final Map<String, TextEditingController> _campos = {};

  // Lista que tiene abierto su campo para escribir, o null si ninguna
  String? _escribiendo;

  bool _hayCambios = false;
  bool _guardando = false;

  @override
  void dispose() {
    for (final campo in _campos.values) {
      campo.dispose();
    }
    super.dispose();
  }

  TextEditingController _campo(BirthdaySection s) => _campos.putIfAbsent(
    s.id,
    () => TextEditingController(text: s.esTexto ? s.texto : ''),
  );

  /// Información del apartado, incluido lo escrito que falta agregar.
  bool _tieneInfo(BirthdaySection s) =>
      _campo(s).text.trim().isNotEmpty || (!s.esTexto && s.tieneInfo);

  /// Pasa a los apartados lo que está escrito en los campos.
  void _recogerCampos() {
    for (final s in _secciones) {
      final texto = _campo(s).text.trim();
      if (s.esTexto) {
        s.texto = texto;
      } else if (texto.isNotEmpty) {
        s.elementos.add(texto);
        _campo(s).clear();
      }
    }
  }

  void _aviso(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje), backgroundColor: AppTheme.danger),
    );
  }

  // ── Elementos ──────────────────────────────────────────

  /// Abre el campo para escribir en una lista, o lo cierra si ya estaba
  /// abierto. Lo que quede escrito en la lista anterior se agrega.
  void _escribirEn(BirthdaySection s) {
    for (final otra in _secciones) {
      if (!otra.esTexto) _agregarElemento(otra);
    }

    // Se suelta el campo anterior para que el nuevo tome el teclado
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _escribiendo = _escribiendo == s.id ? null : s.id);
  }

  void _agregarElemento(BirthdaySection s) {
    final texto = _campo(s).text.trim();
    if (texto.isEmpty) return;

    setState(() {
      s.elementos.add(texto);
      _campo(s).clear();
      _hayCambios = true;
    });
  }

  Future<void> _editarElemento(BirthdaySection s, int indice) async {
    final texto = await _pedirTexto(
      titulo: s.titulo,
      inicial: s.elementos[indice],
    );
    if (texto == null || !mounted) return;

    setState(() {
      s.elementos[indice] = texto;
      _hayCambios = true;
    });
  }

  // ── Apartados ──────────────────────────────────────────

  /// Con [padre] el apartado queda dentro de ese cuadro; sin él es un
  /// cuadro nuevo.
  Future<void> _agregarSeccion({BirthdaySection? padre}) async {
    final titulo = await _pedirTexto(
      titulo: padre == null
          ? 'Nuevo cuadro'
          : 'Nuevo apartado en ${padre.titulo}',
    );
    if (titulo == null || !mounted) return;

    if (BirthdaySectionService.existeTitulo(_secciones, titulo)) {
      _aviso('Ya existe $titulo');
      return;
    }

    setState(() {
      _secciones.add(
        BirthdaySectionService.nueva(_secciones, titulo, padre: padre?.id),
      );
      _hayCambios = true;
    });
  }

  Future<void> _renombrarSeccion(BirthdaySection s) async {
    final titulo = await _pedirTexto(
      titulo: 'Cambiar nombre',
      inicial: s.titulo,
    );
    if (titulo == null || !mounted) return;

    if (BirthdaySectionService.existeTitulo(_secciones, titulo, excepto: s)) {
      _aviso('Ya existe $titulo');
      return;
    }

    setState(() {
      s.titulo = titulo;
      _hayCambios = true;
    });
  }

  /// Apartados que se muestran dentro del cuadro de [s].
  List<BirthdaySection> _hijos(BirthdaySection s) =>
      _secciones.where((h) => h.padre == s.id).toList();

  /// Quita el apartado junto con los que lleva dentro.
  Future<void> _eliminarSeccion(BirthdaySection s) async {
    final quitar = [s, ..._hijos(s)];

    // Si no hay nada escrito ni apartados dentro, se quita sin preguntar
    if (quitar.length > 1 || _tieneInfo(s)) {
      final seguro = await _confirmar(
        titulo: 'Eliminar apartado',
        mensaje: '¿Eliminar ${s.titulo} con todo lo que tiene dentro?',
        aceptar: 'Eliminar',
      );
      if (!seguro || !mounted) return;
    }

    setState(() {
      for (final x in quitar) {
        _secciones.remove(x);
        _campo(x).clear();
      }
      _hayCambios = true;
    });
  }

  /// Regresa al formato inicial. Si hay información, pregunta qué hacer
  /// con ella.
  Future<void> _restablecer() async {
    final hayInfo = _secciones.any(_tieneInfo);

    final opcion = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Restablecer apartados',
          style: TextStyle(color: AppTheme.textWhite),
        ),
        content: Text(
          hayInfo
              ? 'Regresan los apartados iniciales.\n\n'
                    'Guardar información: se queda lo que ya escribiste y '
                    'regresan los apartados eliminados.\n\n'
                    'Borrar todo: los apartados quedan vacíos y se quitan '
                    'los que agregaste.'
              : 'Regresan los apartados iniciales y se quitan los que '
                    'agregaste.',
          style: TextStyle(color: AppTheme.textGrey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancelar', style: TextStyle(color: AppTheme.textGrey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'borrar'),
            child: Text(
              hayInfo ? 'Borrar todo' : 'Restablecer',
              style: TextStyle(
                color: hayInfo ? AppTheme.danger : AppTheme.primary,
              ),
            ),
          ),
          if (hayInfo)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'guardar'),
              child: Text(
                'Guardar información',
                style: TextStyle(color: AppTheme.primary),
              ),
            ),
        ],
      ),
    );
    if (opcion == null || !mounted) return;

    setState(() {
      _recogerCampos();
      _escribiendo = null;
      _secciones = BirthdaySectionService.restablecer(
        _secciones,
        conservar: opcion == 'guardar',
      );
      for (final s in _secciones) {
        _campo(s).text = s.esTexto ? s.texto : '';
      }
      _hayCambios = true;
    });
  }

  // ── Guardar y salir ────────────────────────────────────

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    _recogerCampos();
    await BirthdaySectionService.guardar(widget.persona, _secciones);
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  /// Hay algo sin guardar, contando lo escrito en un campo de lista que
  /// todavía no se agrega.
  bool get _sinGuardar =>
      _hayCambios ||
      _secciones.any((s) => !s.esTexto && _campo(s).text.trim().isNotEmpty);

  Future<void> _salir() async {
    if (_sinGuardar) {
      final seguro = await _confirmar(
        titulo: 'Salir sin guardar',
        mensaje: 'Los cambios que hiciste se van a perder.',
        aceptar: 'Salir',
      );
      if (!seguro) return;
    }
    if (mounted) Navigator.pop(context);
  }

  // ── Diálogos ───────────────────────────────────────────

  Future<bool> _confirmar({
    required String titulo,
    required String mensaje,
    required String aceptar,
  }) async {
    final respuesta = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo, style: const TextStyle(color: AppTheme.textWhite)),
        content: Text(mensaje, style: TextStyle(color: AppTheme.textGrey)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar', style: TextStyle(color: AppTheme.textGrey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              aceptar,
              style: const TextStyle(color: AppTheme.danger),
            ),
          ),
        ],
      ),
    );
    return respuesta ?? false;
  }

  /// Devuelve el texto escrito, o null si cancela o lo deja vacío.
  Future<String?> _pedirTexto({
    required String titulo,
    String inicial = '',
  }) async {
    final controller = TextEditingController(text: inicial);

    final texto = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo, style: const TextStyle(color: AppTheme.textWhite)),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(color: AppTheme.textWhite),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancelar', style: TextStyle(color: AppTheme.textGrey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text('Aceptar', style: TextStyle(color: AppTheme.primary)),
          ),
        ],
      ),
    );

    // El TextField sigue usando el controlador durante la animación
    // de cierre; liberarlo antes rompe el árbol de widgets
    await Future.delayed(const Duration(milliseconds: 300));
    controller.dispose();

    return texto == null || texto.isEmpty ? null : texto;
  }

  // ── UI ─────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final e = Escala(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) _salir();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Cumpleaños'),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.restart_alt),
              tooltip: 'Restablecer apartados',
              onPressed: _restablecer,
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(e.w(4)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _encabezado(e),
                      ..._secciones
                          .where((s) => s.padre == null)
                          .map((s) => _tarjeta(e, s)),
                      TextButton.icon(
                        onPressed: () => _agregarSeccion(),
                        icon: Icon(Icons.add, color: AppTheme.primary),
                        label: Text(
                          'Agregar cuadro',
                          style: TextStyle(color: AppTheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Fijo abajo, para que siempre se vea que falta guardar
              Padding(
                padding: EdgeInsets.fromLTRB(e.w(4), e.h(1), e.w(4), e.h(1.5)),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _guardando ? null : _guardar,
                    child: const Text('Guardar'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _encabezado(Escala e) {
    final p = widget.persona;
    final edad = BirthdayService.edadActual(p);
    final anio = p.anio == null ? '' : ' de ${p.anio}';

    return Padding(
      padding: EdgeInsets.only(bottom: e.h(2)),
      child: Column(
        children: [
          Text(
            p.nombre,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppTheme.primary,
              fontSize: e.t(6),
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: e.h(0.5)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.cake, color: AppTheme.textGrey, size: e.t(4.5)),
              SizedBox(width: e.w(2)),
              Flexible(
                child: Text(
                  '${p.dia} de ${_meses[p.mes]}$anio'
                  '${edad == null ? '' : ' · $edad años'}',
                  style: TextStyle(
                    color: AppTheme.textGrey,
                    fontSize: e.t(3.8),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Cuadro de un apartado principal, con los que lleva dentro debajo.
  Widget _tarjeta(Escala e, BirthdaySection s) {
    final esGustos = s.id == BirthdaySectionService.idGustos;
    final hijos = _hijos(s);

    return Container(
      key: ValueKey(s.id),
      margin: EdgeInsets.only(bottom: e.h(1.5)),
      padding: EdgeInsets.fromLTRB(e.w(4), e.h(0.5), e.w(2), e.h(1.5)),
      decoration: BoxDecoration(
        color: AppTheme.bgDarkGrey,
        borderRadius: BorderRadius.circular(e.t(2.5)),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _titulo(
              e,
              s,
              s.titulo,
              TextStyle(
                color: AppTheme.primary,
                fontSize: e.t(4.6),
                fontWeight: FontWeight.bold,
              ),
            ),
            if (s.esTexto)
              _texto(e, s)
            else
              // Con apartados dentro, la línea vacía sobra
              ..._lista(e, s, mostrarVacia: hijos.isEmpty),

            for (final h in hijos) ...[
              _titulo(
                e,
                h,
                '•  ${h.titulo}',
                TextStyle(
                  color: AppTheme.textWhite,
                  fontSize: e.t(4),
                  fontWeight: FontWeight.w600,
                ),
              ),
              Padding(
                padding: EdgeInsets.only(left: e.w(6)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _lista(e, h, mostrarVacia: true),
                ),
              ),
            ],

            if (esGustos)
              TextButton.icon(
                onPressed: () => _agregarSeccion(padre: s),
                icon: Icon(Icons.add, color: AppTheme.textGrey, size: e.t(4.5)),
                label: Text(
                  'Agregar apartado',
                  style: TextStyle(color: AppTheme.textGrey),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Nombre del apartado con su + para escribir y su menú.
  Widget _titulo(Escala e, BirthdaySection s, String texto, TextStyle estilo) {
    return Row(
      children: [
        Expanded(child: Text(texto, style: estilo)),
        if (!s.esTexto)
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(
              _escribiendo == s.id ? Icons.check : Icons.add,
              color: AppTheme.primary,
            ),
            tooltip: _escribiendo == s.id ? 'Listo' : 'Agregar',
            onPressed: () => _escribirEn(s),
          ),
        _menu(s),
      ],
    );
  }

  Widget _menu(BirthdaySection s) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, color: AppTheme.textHint),
      color: AppTheme.bgDarkGrey,
      onSelected: (opcion) =>
          opcion == 'nombre' ? _renombrarSeccion(s) : _eliminarSeccion(s),
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'nombre',
          child: Text(
            'Cambiar nombre',
            style: TextStyle(color: AppTheme.textWhite),
          ),
        ),
        PopupMenuItem(
          value: 'eliminar',
          child: Text('Eliminar', style: TextStyle(color: AppTheme.danger)),
        ),
      ],
    );
  }

  Widget _texto(Escala e, BirthdaySection s) {
    return Padding(
      padding: EdgeInsets.only(right: e.w(2)),
      child: TextField(
        controller: _campo(s),
        minLines: 3,
        maxLines: null,
        textCapitalization: TextCapitalization.sentences,
        style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(3.8)),
        decoration: const InputDecoration(hintText: 'Escribe lo que quieras'),
        onChanged: (_) => _hayCambios = true,
      ),
    );
  }

  /// Elementos con guion. Tocar uno lo edita; la X lo quita. El campo
  /// para escribir solo aparece en la lista que se abrió con su +.
  List<Widget> _lista(
    Escala e,
    BirthdaySection s, {
    required bool mostrarVacia,
  }) {
    final escribiendo = _escribiendo == s.id;

    return [
      if (s.elementos.isEmpty && mostrarVacia && !escribiendo)
        InkWell(
          onTap: () => _escribirEn(s),
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: e.h(0.6),
              horizontal: e.w(1),
            ),
            child: Text(
              '–',
              style: TextStyle(color: AppTheme.textHint, fontSize: e.t(3.8)),
            ),
          ),
        ),

      ...List.generate(
        s.elementos.length,
        (i) => Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => _editarElemento(s, i),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: e.h(0.6),
                    horizontal: e.w(1),
                  ),
                  child: Text(
                    '–  ${s.elementos[i]}',
                    style: TextStyle(
                      color: AppTheme.textWhite,
                      fontSize: e.t(3.8),
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close, color: AppTheme.textHint, size: e.t(4.5)),
              tooltip: 'Quitar',
              onPressed: () => setState(() {
                s.elementos.removeAt(i);
                _hayCambios = true;
              }),
            ),
          ],
        ),
      ),

      if (escribiendo)
        Padding(
          padding: EdgeInsets.only(right: e.w(2), top: e.h(0.5)),
          child: TextField(
            key: ValueKey('campo_${s.id}'),
            controller: _campo(s),
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(3.8)),
            decoration: const InputDecoration(
              hintText: 'Escribe y toca Enter',
              isDense: true,
            ),
            // Sin cerrar el teclado, para escribir varios seguidos
            onEditingComplete: () => _agregarElemento(s),
          ),
        ),
    ];
  }
}
