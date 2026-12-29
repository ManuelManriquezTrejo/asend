import 'package:asend/backup/services/backup_files.dart';
import 'package:asend/backup/services/backup_service.dart';
import 'package:asend/settings/services/app_settings_service.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:asend/theme/escala.dart';
import 'package:flutter/material.dart';

/// Botones de Configuración para generar e importar la copia de seguridad.
class BackupSection extends StatefulWidget {
  const BackupSection({super.key});

  @override
  State<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends State<BackupSection> {
  // Mientras se genera o se revisa una copia, los botones no responden
  bool _ocupado = false;

  static String _fecha(DateTime f) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}/${dos(f.month)}/${f.year} '
        '${dos(f.hour)}:${dos(f.minute)}';
  }

  void _aviso(String mensaje, {required bool esError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? AppTheme.danger : AppTheme.success,
      ),
    );
  }

  /// Corre [accion] con los botones apagados y muestra el error si falla.
  Future<void> _correr(String alFallar, Future<void> Function() accion) async {
    setState(() => _ocupado = true);
    try {
      await accion();
    } on BackupException catch (e) {
      _aviso(e.mensaje, esError: true);
    } catch (e) {
      debugPrint('❌ $alFallar: $e');
      _aviso(alFallar, esError: true);
    }
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _generar() async {
    final destino = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text(
          'Generar copia',
          style: TextStyle(color: AppTheme.textWhite),
        ),
        children: [
          _opcion(ctx, 'guardar', Icons.save_alt, 'Guardar en el dispositivo'),
          _opcion(ctx, 'enviar', Icons.share, 'Enviar por otra app'),
        ],
      ),
    );
    if (destino == null || !mounted) return;

    await _correr('No se pudo generar la copia', () async {
      if (destino == 'guardar') {
        final listo = await BackupService.guardarEnDispositivo();
        if (listo) _aviso('Copia guardada', esError: false);
      } else {
        await BackupService.enviar();
      }
    });
  }

  Widget _opcion(
    BuildContext ctx,
    String valor,
    IconData icono,
    String texto,
  ) {
    return SimpleDialogOption(
      onPressed: () => Navigator.pop(ctx, valor),
      child: Row(
        children: [
          Icon(icono, color: AppTheme.primary),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              texto,
              style: const TextStyle(color: AppTheme.textWhite),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _importar() async {
    await _correr('No se pudo importar la copia', () async {
      final copia = await BackupService.elegir();
      if (copia == null || !mounted) return;

      final seguro = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text(
            'Importar copia',
            style: TextStyle(color: AppTheme.textWhite),
          ),
          content: Text(
            'Copia del ${_fecha(copia.creada)}.\n\n'
            'Todos los datos que tienes ahora en Asend se cambiarán por los '
            'de esta copia. Lo que hayas agregado después se pierde.',
            style: TextStyle(color: AppTheme.textGrey),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Cancelar',
                style: TextStyle(color: AppTheme.textGrey),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text(
                'Importar',
                style: TextStyle(color: AppTheme.danger),
              ),
            ),
          ],
        ),
      );
      if (seguro != true) return;

      await BackupService.importar(copia);
      if (!mounted) return;

      // Los datos se cambian al arrancar, así que no se puede seguir
      // usando la app: lo que se registre ahora se perdería
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text(
              'Copia lista',
              style: TextStyle(color: AppTheme.textWhite),
            ),
            content: Text(
              'Asend se va a cerrar. Ábrela otra vez para ver tus datos.',
              style: TextStyle(color: AppTheme.textGrey),
            ),
            actions: [
              TextButton(
                onPressed: BackupService.cerrarApp,
                child: Text(
                  'Cerrar Asend',
                  style: TextStyle(color: AppTheme.primary),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final e = Escala(context);
    final ultima = AppSettingsService.ultimaCopia();

    return Column(
      children: [
        _boton(
          e,
          icono: Icons.cloud_upload,
          titulo: 'Generar copia',
          descripcion: ultima == null
              ? 'Guarda todos tus datos en un archivo'
              : 'Última copia: ${_fecha(ultima)}',
          onTap: _generar,
        ),
        _boton(
          e,
          icono: Icons.cloud_download,
          titulo: 'Importar copia',
          descripcion: 'Recupera tus datos desde un archivo',
          onTap: _importar,
        ),
      ],
    );
  }

  Widget _boton(
    Escala e, {
    required IconData icono,
    required String titulo,
    required String descripcion,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: e.h(1.5)),
      child: Material(
        color: AppTheme.bgDarkGrey,
        borderRadius: BorderRadius.circular(e.t(2.5)),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          enabled: !_ocupado,
          leading: Icon(
            icono,
            color: _ocupado ? AppTheme.textHint : AppTheme.primary,
          ),
          title: Text(
            titulo,
            style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4.2)),
          ),
          subtitle: Text(
            descripcion,
            style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.5)),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
