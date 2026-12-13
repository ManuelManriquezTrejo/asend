import 'package:asend/models/magic.dart';
import 'package:asend/models/stat.dart';
import 'package:asend/stats/screens/edit_magic_screen.dart';
import 'package:asend/stats/screens/edit_stat_screen.dart';
import 'package:asend/stats/services/stat_service.dart';
import 'package:asend/stats/widgets/stat_widgets.dart';
import 'package:asend/theme/app_theme.dart';
import 'package:asend/theme/escala.dart';
import 'package:flutter/material.dart';

/// Cómo se calcula la letra general de Stats: la de estadísticas y la de
/// magia. Desde aquí se abre cada estadística o magia para cambiar sus
/// umbrales.
class GeneralRankScreen extends StatefulWidget {
  const GeneralRankScreen({super.key});

  @override
  State<GeneralRankScreen> createState() => _GeneralRankScreenState();
}

class _GeneralRankScreenState extends State<GeneralRankScreen> {
  Future<void> _abrir(Widget pantalla) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => pantalla),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final e = Escala(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Nota general')),
      body: ListView(
        padding: EdgeInsets.all(e.w(5)),
        children: [
          _explicacion(e),
          SizedBox(height: e.h(2.5)),
          _seccionEstadisticas(e),
          SizedBox(height: e.h(2.5)),
          _seccionMagias(e),
        ],
      ),
    );
  }

  Widget _explicacion(Escala e) {
    return Recuadro(
      child: Text(
        'Estadísticas: cada una vale su letra más la fracción que falta para '
        'la siguiente. La letra general es el promedio de todas (Mana '
        'incluida).\n\n'
        'Magia: se suman los puntos de todas las magias y se compara contra el '
        'promedio de los umbrales de cada letra. Las magias en cero cuentan.\n\n'
        'Toca una estadística o una magia para cambiar sus umbrales.',
        style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.5)),
      ),
    );
  }

  // ── Estadísticas ───────────────────────────────────────

  Widget _seccionEstadisticas(Escala e) {
    final stats = StatService.getStats();
    final valor = StatService.valorEstadisticas();
    final letra = StatService.letra(StatService.rangoEstadisticas());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const TituloSeccion('Estadísticas'),
        Text(
          'Promedio ${valor.toStringAsFixed(2)} → letra $letra',
          style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4)),
        ),
        SizedBox(height: e.h(1.2)),
        if (stats.isEmpty)
          Text(
            'Aún no hay estadísticas',
            style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.6)),
          ),
        for (final s in stats) _tarjetaEstadistica(e, s),
      ],
    );
  }

  Widget _tarjetaEstadistica(Escala e, Stat s) {
    final puntos = StatService.puntos(s.id);
    final valor = StatService.valorStat(s);

    return Recuadro(
      child: InkWell(
        onTap: () => _abrir(EditStatScreen(statId: s.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.esMana ? '${s.nombre} (Mana)' : s.nombre,
                    style: TextStyle(
                      color: AppTheme.textWhite,
                      fontSize: e.t(4.2),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${valor.toStringAsFixed(2)} · '
                  '${StatService.letra(valor.floor())}',
                  style: TextStyle(color: AppTheme.primary, fontSize: e.t(3.8)),
                ),
              ],
            ),
            SizedBox(height: e.h(0.8)),
            BarraProgreso(puntos: puntos, umbrales: s.umbrales),
          ],
        ),
      ),
    );
  }

  // ── Magias ─────────────────────────────────────────────

  Widget _seccionMagias(Escala e) {
    final magias = StatService.getMagias();
    final rango = StatService.rangoMagiaGeneral();
    final umbrales = StatService.umbralesMagiaGeneral();
    final total = StatService.puntosMagiaGeneral();
    final siguiente = rango < umbrales.length ? umbrales[rango] : null;

    final resumen = siguiente == null
        ? 'Suma $total pts · rango máximo'
        : 'Suma $total / ${StatService.numero(siguiente)} pts → '
              '${StatService.letra(rango + 1)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const TituloSeccion('Magia'),
        Text(
          'Letra general: ${StatService.letra(rango)}',
          style: TextStyle(color: AppTheme.textWhite, fontSize: e.t(4)),
        ),
        SizedBox(height: e.h(0.4)),
        Text(
          resumen,
          style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.5)),
        ),
        SizedBox(height: e.h(1)),
        Text(
          'Umbral promedio por letra',
          style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.3)),
        ),
        SizedBox(height: e.h(0.6)),
        Wrap(
          spacing: e.w(3),
          runSpacing: e.h(0.6),
          children: [
            for (var k = 0; k < umbrales.length; k++)
              Text(
                '${StatService.letra(k + 1)} '
                '${StatService.numero(umbrales[k])}',
                style: TextStyle(
                  color: k < rango ? AppTheme.primary : AppTheme.textHint,
                  fontSize: e.t(3.5),
                ),
              ),
          ],
        ),
        SizedBox(height: e.h(1.5)),
        if (magias.isEmpty)
          Text(
            'Aún no hay magias',
            style: TextStyle(color: AppTheme.textGrey, fontSize: e.t(3.6)),
          ),
        for (final m in magias) _tarjetaMagia(e, m),
      ],
    );
  }

  Widget _tarjetaMagia(Escala e, Magic m) {
    return Recuadro(
      child: InkWell(
        onTap: () => _abrir(EditMagicScreen(magicId: m.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    m.nombre,
                    style: TextStyle(
                      color: AppTheme.textWhite,
                      fontSize: e.t(4.2),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  StatService.letra(StatService.rangoMagia(m)),
                  style: TextStyle(color: AppTheme.primary, fontSize: e.t(3.8)),
                ),
              ],
            ),
            SizedBox(height: e.h(0.8)),
            BarraProgreso(puntos: m.puntos, umbrales: m.umbrales),
          ],
        ),
      ),
    );
  }
}
