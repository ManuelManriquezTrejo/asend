import 'package:asend/bank/services/debt_chart_service.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:asend/theme/color_picker_screen.dart';
import 'package:asend/theme/escala.dart';
import 'package:flutter/material.dart';

/// Ajustes de la gráfica de Deuda: el orden de los grupos dentro de la
/// columna y el color de cada uno. Cada cambio se guarda al momento.
class DebtChartSettingsScreen extends StatefulWidget {
  const DebtChartSettingsScreen({super.key});

  @override
  State<DebtChartSettingsScreen> createState() =>
      _DebtChartSettingsScreenState();
}

class _DebtChartSettingsScreenState extends State<DebtChartSettingsScreen> {
  /// Grupos como se ven en la columna: el primero es el de arriba.
  late final List<DebtChartGroup> _grupos = DebtChartService.getOrden()
      .reversed
      .toList();

  Future<void> _mover(int desde, int hasta) async {
    setState(() => _grupos.insert(hasta, _grupos.removeAt(desde)));
    await DebtChartService.setOrden(_grupos.reversed.toList());
  }

  Future<void> _cambiarColor(DebtChartGroup grupo) async {
    final elegido = await Navigator.push<Color>(
      context,
      MaterialPageRoute(
        builder: (_) => ColorPickerScreen(
          colorInicial: DebtChartService.colorDe(grupo),
          titulo: grupo.titulo,
        ),
      ),
    );
    if (elegido == null) return;

    await DebtChartService.setColor(grupo, elegido);
    if (mounted) setState(() {});
  }

  String _lugar(int i) {
    if (i == 0) return 'Hasta arriba';
    if (i == _grupos.length - 1) return 'Hasta abajo';
    return 'En medio';
  }

  @override
  Widget build(BuildContext context) {
    final e = Escala(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Gráfica de deuda')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.all(e.w(5)),
              child: Text(
                'Arrastra las líneas para cambiar el orden de la columna. '
                'Toca un renglón para cambiar su color. '
                'Los pagos vencidos siempre salen en rojo y los ya pagados '
                'en gris.',
                style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.6)),
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                padding: EdgeInsets.symmetric(horizontal: e.w(4)),
                buildDefaultDragHandles: false,
                itemCount: _grupos.length,
                itemBuilder: (context, i) => _renglon(e, i),
                onReorderItem: _mover,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _renglon(Escala e, int i) {
    final grupo = _grupos[i];

    return Card(
      key: ValueKey(grupo),
      color: AppTheme.bgDarkGrey,
      margin: EdgeInsets.only(bottom: e.h(1)),
      child: ListTile(
        onTap: () => _cambiarColor(grupo),
        leading: Container(
          width: e.t(8),
          height: e.t(8),
          decoration: BoxDecoration(
            color: DebtChartService.colorDe(grupo),
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.textHint),
          ),
        ),
        title: Text(
          grupo.titulo,
          style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4.2)),
        ),
        subtitle: Text(
          _lugar(i),
          style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.4)),
        ),
        trailing: ReorderableDragStartListener(
          index: i,
          child: Padding(
            padding: EdgeInsets.all(e.t(2)),
            child: Icon(
              Icons.drag_handle,
              color: AppTheme.textHint,
              size: e.t(7),
            ),
          ),
        ),
      ),
    );
  }
}
