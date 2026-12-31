import 'package:asend/bank/services/credit_card_service.dart';
import 'package:asend/bank/services/debt_service.dart';
import 'package:asend/models/credit_card.dart';
import 'package:asend/routine/widgets/start_time_picker.dart';
import 'package:asend/settings/services/app_settings_service.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:asend/theme/escala.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Agrega una tarjeta de crédito, o edita o elimina la de [editar].
/// Al cerrarse devuelve el id guardado, o null si no se guardó.
class EditCardScreen extends StatefulWidget {
  final CreditCard? editar;

  const EditCardScreen({super.key, this.editar});

  @override
  State<EditCardScreen> createState() => _EditCardScreenState();
}

class _EditCardScreenState extends State<EditCardScreen> {
  late final _nombreCtrl = TextEditingController(text: widget.editar?.nombre);
  late final _corteCtrl = TextEditingController(
    text: widget.editar?.corte.toString(),
  );
  late final _limiteCtrl = TextEditingController(
    text: widget.editar?.limite.toString(),
  );

  String? _error;

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _corteCtrl.dispose();
    _limiteCtrl.dispose();
    super.dispose();
  }

  Future<bool> _confirmar({
    required String titulo,
    required String texto,
    required String accion,
    Color? color,
  }) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo, style: const TextStyle(color: AppTheme.textWhite)),
        content: Text(
          texto,
          style: TextStyle(color: AppTheme.textGrey, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar', style: TextStyle(color: AppTheme.textGrey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              accion,
              style: TextStyle(color: color ?? AppTheme.primary),
            ),
          ),
        ],
      ),
    );
    return si == true;
  }

  Future<void> _guardar() async {
    final navigator = Navigator.of(context);
    final avisos = ScaffoldMessenger.of(context);
    final previa = widget.editar;
    final corte = int.tryParse(_corteCtrl.text);
    final limite = int.tryParse(_limiteCtrl.text);

    // Al cambiar los días, avisar a qué afecta antes de guardar
    if (previa != null &&
        (corte != previa.corte || limite != previa.limite)) {
      final cuantos = DebtService.porCortarDe(previa.id).length;
      final seguir = await _confirmar(
        titulo: 'Cambiar fechas',
        texto:
            'Se actualizará para compras futuras.'
            '${cuantos == 0 ? '' : '\n\nTambién se '
                      '${cuantos == 1 ? 'corregirá 1 pago pendiente que todavía no corta' : 'corregirán $cuantos pagos pendientes que todavía no cortan'}.'}'
            '\n\nLos que ya cortaron o cambiaste a mano no se mueven.',
        accion: 'Actualizar',
      );
      if (!seguir || !mounted) return;
    }

    final r = await CreditCardService.guardar(
      id: previa?.id,
      nombre: _nombreCtrl.text,
      corte: corte,
      limite: limite,
    );
    if (!mounted) return;

    if (r.error != null) {
      setState(() => _error = r.error);
      return;
    }
    navigator.pop(r.id);

    // Sin permiso, el aviso del día de corte no llegaría
    if (previa == null && AppSettingsService.avisoCortesActivo()) {
      await asegurarPermisoAvisos(avisos);
    }
  }

  Future<void> _eliminar() async {
    final navigator = Navigator.of(context);
    final tarjeta = widget.editar!;

    final seguir = await _confirmar(
      titulo: '¿Eliminar "${tarjeta.nombre}"?',
      texto:
          'Ya no aparecerá al registrar compras. Los pagos que ya tienes con '
          'ella se quedan igual.',
      accion: 'Eliminar',
      color: AppTheme.danger,
    );
    if (!seguir) return;

    await CreditCardService.eliminar(tarjeta.id);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final e = Escala(context);
    final editando = widget.editar != null;

    return Scaffold(
      appBar: AppBar(title: Text(editando ? 'Editar tarjeta' : 'Nueva tarjeta')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.all(e.w(5)),
                children: [
                  TextField(
                    controller: _nombreCtrl,
                    autofocus: !editando,
                    textCapitalization: TextCapitalization.sentences,
                    style: TextStyle(
                      color: AppTheme.textWhite,
                      fontSize: e.t(4.2),
                    ),
                    decoration: const InputDecoration(labelText: 'Nombre'),
                  ),
                  SizedBox(height: e.h(2)),
                  _dia(e, 'Día de corte', _corteCtrl),
                  SizedBox(height: e.h(2)),
                  _dia(e, 'Día límite de pago', _limiteCtrl),
                  SizedBox(height: e.h(2)),
                  Text(
                    'Solo el número del día, de 1 a 31. Si el día límite es '
                    'menor al de corte, se toma del mes siguiente. En los '
                    'meses cortos se usa el último día.',
                    style: TextStyle(
                      color: AppTheme.textGrey,
                      fontSize: e.t(3.5),
                    ),
                  ),
                  if (_error != null) ...[
                    SizedBox(height: e.h(2)),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: AppTheme.danger,
                        fontSize: e.t(3.8),
                      ),
                    ),
                  ],
                  if (editando) ...[
                    SizedBox(height: e.h(4)),
                    TextButton.icon(
                      onPressed: _eliminar,
                      icon: Icon(
                        Icons.delete_outline,
                        color: AppTheme.danger,
                        size: e.t(5),
                      ),
                      label: Text(
                        'Eliminar tarjeta',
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
            Padding(
              padding: EdgeInsets.fromLTRB(e.w(5), e.h(1), e.w(5), e.h(2)),
              child: SizedBox(
                width: double.infinity,
                height: e.h(6.5),
                child: ElevatedButton(
                  onPressed: _guardar,
                  child: Text('Guardar', style: TextStyle(fontSize: e.t(4.2))),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dia(Escala e, String titulo, TextEditingController ctrl) {
    return TextField(
      controller: ctrl,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(2),
      ],
      style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4.2)),
      decoration: InputDecoration(labelText: titulo),
    );
  }
}
