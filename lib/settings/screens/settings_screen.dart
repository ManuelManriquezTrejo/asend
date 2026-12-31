import 'package:asend/backup/widgets/backup_section.dart';
import 'package:asend/bank/services/card_reminder_service.dart';
import 'package:asend/bank/services/reconciliation_service.dart';
import 'package:asend/home/services/module_layout_service.dart';
import 'package:asend/routine/services/habit_reminder_service.dart';
import 'package:asend/routine/widgets/start_time_picker.dart';
import 'package:asend/settings/services/app_settings_service.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:asend/theme/color_picker_screen.dart';
import 'package:asend/theme/escala.dart';
import 'package:flutter/material.dart';

/// Configuración de la app, desde el engrane del inicio:
/// Tema, Notificaciones, Uso y Copia de seguridad.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final e = Escala(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: ListView(
        padding: EdgeInsets.all(e.w(5)),
        children: [
          _titulo(e, 'Tema'),
          _cuadrosTema(e),
          SizedBox(height: e.h(2.5)),
          _titulo(e, 'Notificaciones'),
          _interruptor(
            e,
            titulo: 'Hábitos pendientes',
            descripcion:
                'Avisa cada hora, hasta las 23:00, de los hábitos con hora '
                'de inicio que no has registrado',
            valor: AppSettingsService.avisoHabitosActivo(),
            onChanged: _cambiarAvisoHabitos,
          ),
          _interruptor(
            e,
            titulo: 'Cortes de tarjeta',
            descripcion:
                'Avisa a las 9:00 del día de corte cuánto hay por pagar y '
                'la fecha límite',
            valor: AppSettingsService.avisoCortesActivo(),
            onChanged: _cambiarAvisoCortes,
          ),
          _interruptor(
            e,
            titulo: 'Diferencias en Banco',
            descripcion: 'Punto rojo cuando un cuadre no cuadra',
            valor: ReconciliationService.avisosActivos(),
            onChanged: (v) async {
              await ReconciliationService.setAvisosActivos(v);
              if (mounted) setState(() {});
            },
          ),
          SizedBox(height: e.h(1)),
          _titulo(e, 'Uso'),
          _interruptor(
            e,
            titulo: 'Stats',
            descripcion: 'Muestra Stats en Actividades',
            valor: AppSettingsService.statsActivo(),
            onChanged: (v) async {
              await AppSettingsService.setStatsActivo(v);
              if (mounted) setState(() {});
            },
          ),
          _interruptor(
            e,
            titulo: 'Notas de cumpleaños',
            descripcion:
                'Al tocar a una persona en Cumpleaños abre su pantalla con '
                'gustos, regalos y más',
            valor: AppSettingsService.notasCumpleActivo(),
            onChanged: (v) async {
              await AppSettingsService.setNotasCumpleActivo(v);
              if (mounted) setState(() {});
            },
          ),
          _botonRestablecer(e),
          SizedBox(height: e.h(1)),
          _titulo(e, 'Copia de seguridad'),
          const BackupSection(),
        ],
      ),
    );
  }

  /// Enciende o apaga los avisos de hábitos. Al encenderlos revisa que la
  /// app tenga permiso para notificar.
  Future<void> _cambiarAvisoHabitos(bool valor) async {
    final avisos = ScaffoldMessenger.of(context);
    await AppSettingsService.setAvisoHabitosActivo(valor);
    if (mounted) setState(() {});

    await HabitReminderService.sincronizar();
    if (valor) await asegurarPermisoAvisos(avisos);
  }

  Future<void> _cambiarAvisoCortes(bool valor) async {
    final avisos = ScaffoldMessenger.of(context);
    await AppSettingsService.setAvisoCortesActivo(valor);
    if (mounted) setState(() {});

    await CardReminderService.sincronizar();
    if (valor) await asegurarPermisoAvisos(avisos);
  }

  /// Pregunta y regresa los botones del inicio a su lugar de fábrica.
  Future<void> _restablecerBotones() async {
    final avisos = ScaffoldMessenger.of(context);

    final seguro = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Restablecer botones',
          style: TextStyle(color: AppTheme.textWhite),
        ),
        content: Text(
          'Los botones del inicio regresarán a su lugar original. '
          'Tus datos no cambian.',
          style: TextStyle(color: AppTheme.textGrey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar', style: TextStyle(color: AppTheme.textGrey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Restablecer',
              style: TextStyle(color: AppTheme.primary),
            ),
          ),
        ],
      ),
    );
    if (seguro != true) return;

    await ModuleLayoutService.restablecer();
    avisos.showSnackBar(
      const SnackBar(content: Text('Botones restablecidos')),
    );
  }

  Widget _botonRestablecer(Escala e) {
    return Padding(
      padding: EdgeInsets.only(bottom: e.h(1.5)),
      child: Material(
        color: AppTheme.bgDarkGrey,
        borderRadius: BorderRadius.circular(e.t(2.5)),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(Icons.restart_alt, color: AppTheme.primary),
          title: Text(
            'Restablecer botones',
            style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4.2)),
          ),
          subtitle: Text(
            'Regresa los botones del inicio a su lugar original',
            style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.5)),
          ),
          onTap: _restablecerBotones,
        ),
      ),
    );
  }

  Widget _titulo(Escala e, String texto) {
    return Padding(
      padding: EdgeInsets.only(bottom: e.h(1)),
      child: Text(
        texto,
        style: TextStyle(
          color: AppTheme.primary,
          fontSize: e.t(4.8),
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _interruptor(
    Escala e, {
    required String titulo,
    required String descripcion,
    required bool valor,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: e.h(1.5)),
      decoration: BoxDecoration(
        color: AppTheme.bgDarkGrey,
        borderRadius: BorderRadius.circular(e.t(2.5)),
      ),
      // Capa Material transparente: el interruptor dibuja su efecto al
      // tocar encima del fondo gris y no debajo
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          value: valor,
          onChanged: onChanged,
          activeThumbColor: AppTheme.primary,
          title: Text(
            titulo,
            style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4.2)),
          ),
          subtitle: Text(
            descripcion,
            style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.5)),
          ),
        ),
      ),
    );
  }

  // ── Tema ───────────────────────────────────────────────

  /// Los 5 cuadros: el morado de fábrica y los 4 que llena el usuario.
  /// Debajo de cada color guardado va su lápiz para editar o eliminar.
  Widget _cuadrosTema(Escala e) {
    final colores = AppSettingsService.coloresGuardados();
    final activo = AppSettingsService.indiceActivo();

    return Container(
      padding: EdgeInsets.symmetric(vertical: e.h(1.5), horizontal: e.w(2)),
      decoration: BoxDecoration(
        color: AppTheme.bgDarkGrey,
        borderRadius: BorderRadius.circular(e.t(2.5)),
      ),
      child: Row(
        children: List.generate(AppSettingsService.maxColores + 1, (i) {
          final Color? color = i == 0
              ? AppTheme.defaultPrimary
              : (i <= colores.length ? colores[i - 1] : null);
          final esSiguienteLibre = i == colores.length + 1;

          return Expanded(
            child: Column(
              children: [
                _cuadro(
                  e,
                  color: color,
                  enUso: color != null && i == activo,
                  libre: esSiguienteLibre,
                  onTap: color != null
                      ? () => _usar(i)
                      : (esSiguienteLibre ? _agregar : null),
                ),
                SizedBox(height: e.h(0.5)),
                // El cuadro 1 y los vacíos no llevan lápiz; el espacio se
                // conserva para que los cuadros queden alineados
                SizedBox(
                  height: e.t(9),
                  child: i > 0 && color != null
                      ? _lapiz(e, i, color)
                      : null,
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _cuadro(
    Escala e, {
    required Color? color,
    required bool enUso,
    required bool libre,
    required VoidCallback? onTap,
  }) {
    final lado = e.w(13);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: lado,
        height: lado,
        decoration: BoxDecoration(
          color: color ?? AppTheme.bgDark,
          borderRadius: BorderRadius.circular(e.t(2)),
          border: Border.all(
            color: enUso
                ? AppTheme.textWhite
                : (color == null ? AppTheme.textHint : Colors.transparent),
            width: enUso ? 3 : 1,
          ),
        ),
        child: color == null
            ? (libre
                  ? Icon(Icons.add, color: AppTheme.textGrey, size: e.t(7))
                  : null)
            : (enUso
                  ? Icon(Icons.check, color: _sobre(color), size: e.t(7))
                  : null),
      ),
    );
  }

  /// Blanco o negro, el que se lea mejor encima de [color].
  Color _sobre(Color color) =>
      ThemeData.estimateBrightnessForColor(color) == Brightness.dark
      ? AppTheme.textWhite
      : AppTheme.textBlack;

  Widget _lapiz(Escala e, int indice, Color color) {
    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      icon: Icon(Icons.edit, color: AppTheme.textHint, size: e.t(5)),
      color: AppTheme.bgDarkGrey,
      onSelected: (opcion) {
        if (opcion == 'editar') {
          _editar(indice, color);
        } else {
          _eliminar(indice);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'editar',
          child: Text('Editar', style: TextStyle(color: AppTheme.textWhite)),
        ),
        PopupMenuItem(
          value: 'eliminar',
          child: Text('Eliminar', style: TextStyle(color: AppTheme.danger)),
        ),
      ],
    );
  }

  /// Usa el color del cuadro y regresa al inicio ya pintado.
  Future<void> _usar(int indice) async {
    await AppSettingsService.usar(indice);
    if (!mounted) return;
    Navigator.popUntil(context, (ruta) => ruta.isFirst);
  }

  /// Abre la rueda para el siguiente cuadro libre; al guardar se usa.
  Future<void> _agregar() async {
    final elegido = await _abrirRueda(AppTheme.primary);
    if (elegido == null) return;

    await AppSettingsService.guardarColor(elegido);
    if (!mounted) return;
    Navigator.popUntil(context, (ruta) => ruta.isFirst);
  }

  /// Cambia el color de un cuadro; al guardar se usa.
  Future<void> _editar(int indice, Color actual) async {
    final elegido = await _abrirRueda(actual);
    if (elegido == null) return;

    await AppSettingsService.guardarColor(elegido, indice: indice);
    if (!mounted) return;
    Navigator.popUntil(context, (ruta) => ruta.isFirst);
  }

  Future<void> _eliminar(int indice) async {
    final seguro = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.bgDarkGrey,
        title: Text(
          'Eliminar color',
          style: TextStyle(color: AppTheme.textWhite),
        ),
        content: Text(
          '¿Eliminar este color? Los de la derecha se recorren.',
          style: TextStyle(color: AppTheme.textGrey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Eliminar', style: TextStyle(color: AppTheme.danger)),
          ),
        ],
      ),
    );
    if (seguro != true) return;

    final cambioElColor = await AppSettingsService.eliminar(indice);
    if (!mounted) return;

    // Si era el color en uso, la app vuelve al morado desde el inicio
    if (cambioElColor) {
      Navigator.popUntil(context, (ruta) => ruta.isFirst);
    } else {
      setState(() {});
    }
  }

  Future<Color?> _abrirRueda(Color inicial) {
    return Navigator.push<Color>(
      context,
      MaterialPageRoute(
        builder: (_) => ColorPickerScreen(colorInicial: inicial, titulo: 'Tema'),
      ),
    );
  }
}
