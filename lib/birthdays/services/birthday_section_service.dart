import 'package:asend/birthdays/services/birthday_service.dart';
import 'package:asend/database/birthday_hive_service.dart';
import 'package:asend/models/birthday.dart';
import 'package:asend/models/birthday_section.dart';

/// Apartados de cada persona: gustos, comidas, regalos y los que agregue
/// el usuario. Cada persona tiene los suyos y empiezan iguales para todos.
class BirthdaySectionService {
  /// Notas adicionales no se guarda aquí: su texto es la nota de la
  /// persona, para que exista una sola nota en toda la app.
  static const String idNotas = 'notas';

  /// Cuadro que lleva dentro comidas, postres, dulces, bebidas y lugares.
  static const String idGustos = 'gustos';

  /// Formato inicial, en el orden en que se muestra.
  static List<BirthdaySection> formatoInicial() => [
    BirthdaySection(id: idGustos, titulo: 'Gustos'),
    BirthdaySection(id: 'comidas', titulo: 'Comidas', padre: idGustos),
    BirthdaySection(id: 'postres', titulo: 'Postres', padre: idGustos),
    BirthdaySection(id: 'dulces', titulo: 'Dulces', padre: idGustos),
    BirthdaySection(id: 'bebidas', titulo: 'Bebidas', padre: idGustos),
    BirthdaySection(id: 'lugares', titulo: 'Lugares', padre: idGustos),
    BirthdaySection(id: 'regalos', titulo: 'Posibles regalos'),
    BirthdaySection(id: idNotas, titulo: 'Notas adicionales', esTexto: true),
    BirthdaySection(id: 'no_gusta', titulo: 'Cosas que no le gustan'),
  ];

  // ── Lectura ────────────────────────────────────────────

  static List<BirthdaySection> getSecciones(Birthday persona) {
    final guardado = BirthdayHiveService.getSectionsBox().get(persona.id);
    final secciones = guardado == null
        ? formatoInicial()
        : (guardado as List).map((m) => _desdeMapa(m as Map)).toList();

    // Lo que va dentro de Gustos necesita su cuadro para poder verse
    if (secciones.any((s) => s.padre == idGustos) &&
        !secciones.any((s) => s.id == idGustos)) {
      secciones.insert(
        0,
        formatoInicial().firstWhere((s) => s.id == idGustos),
      );
    }

    final nota = persona.nota ?? '';
    final notas = secciones.where((s) => s.id == idNotas).firstOrNull;
    if (notas != null) {
      notas.texto = nota;
    } else if (nota.isNotEmpty) {
      // Se quitó el apartado y luego se escribió una nota con el
      // interruptor apagado: vuelve a aparecer para no quedar escondida
      secciones.add(
        formatoInicial().firstWhere((s) => s.id == idNotas)..texto = nota,
      );
    }

    return secciones;
  }

  /// True si algún apartado de la persona tiene información.
  static bool tieneInfo(Birthday persona) =>
      getSecciones(persona).any((s) => s.tieneInfo);

  // ── Escritura ──────────────────────────────────────────

  static Future<void> guardar(
    Birthday persona,
    List<BirthdaySection> secciones,
  ) async {
    await BirthdayHiveService.getSectionsBox().put(
      persona.id,
      secciones.map(_aMapa).toList(),
    );

    final notas = secciones.where((s) => s.id == idNotas).firstOrNull;
    await BirthdayService.editar(
      birthdayId: persona.id,
      nota: notas?.texto.trim() ?? '',
    );
  }

  // ── Cambios al formato ─────────────────────────────────

  /// True si ya hay un apartado con ese nombre, sin contar [excepto].
  static bool existeTitulo(
    List<BirthdaySection> secciones,
    String titulo, {
    BirthdaySection? excepto,
  }) => secciones.any((s) => s != excepto && _igual(s.titulo, titulo));

  /// Apartado nuevo del usuario, con un id que no se repite. Con [padre]
  /// queda dentro de ese cuadro; sin él es un cuadro aparte.
  static BirthdaySection nueva(
    List<BirthdaySection> actuales,
    String titulo, {
    String? padre,
  }) {
    var maximo = 0;
    for (final s in actuales) {
      final numero = s.id.startsWith('extra_')
          ? int.tryParse(s.id.substring(6)) ?? 0
          : 0;
      if (numero > maximo) maximo = numero;
    }
    return BirthdaySection(
      id: 'extra_${maximo + 1}',
      titulo: titulo,
      padre: padre,
    );
  }

  /// Regresa al formato inicial.
  ///
  /// Con [conservar], los apartados que coinciden mantienen su información,
  /// los eliminados regresan vacíos y los que agregó el usuario se quedan
  /// al final. Sin él, todo queda vacío y solo con los apartados iniciales.
  static List<BirthdaySection> restablecer(
    List<BirthdaySection> actuales, {
    required bool conservar,
  }) {
    final iniciales = formatoInicial();
    if (!conservar) return iniciales;

    // Primero los que son el mismo apartado, aunque se hayan renombrado
    final sobrantes = List.of(actuales);
    for (final inicial in iniciales) {
      _unir(sobrantes, inicial, (s) => s.id == inicial.id);
    }

    // Luego los que el usuario volvió a crear con el mismo nombre
    for (final inicial in iniciales) {
      _unir(sobrantes, inicial, (s) => _igual(s.titulo, inicial.titulo));
    }

    return [...iniciales, ...sobrantes];
  }

  /// Pasa a [destino] la información de los apartados que cumplen
  /// [coincide] y los quita de [sobrantes].
  static void _unir(
    List<BirthdaySection> sobrantes,
    BirthdaySection destino,
    bool Function(BirthdaySection) coincide,
  ) {
    for (final origen in sobrantes.where(coincide).toList()) {
      if (destino.esTexto) {
        final texto = origen.esTexto
            ? origen.texto
            : origen.elementos.join('\n');
        destino.texto = [
          destino.texto,
          texto,
        ].where((t) => t.trim().isNotEmpty).join('\n');
      } else {
        destino.elementos.addAll(
          origen.esTexto
              ? origen.texto.split('\n').where((l) => l.trim().isNotEmpty)
              : origen.elementos,
        );
      }
      sobrantes.remove(origen);
    }
  }

  static bool _igual(String a, String b) =>
      a.trim().toLowerCase() == b.trim().toLowerCase();

  // ── Conversión para Hive ───────────────────────────────

  // Son tipos simples, así que la caja no necesita adapter
  static Map<String, dynamic> _aMapa(BirthdaySection s) => {
    'id': s.id,
    'titulo': s.titulo,
    'esTexto': s.esTexto,
    'padre': s.padre,
    'elementos': List<String>.of(s.elementos),
  };

  static BirthdaySection _desdeMapa(Map m) => BirthdaySection(
    id: m['id'] as String,
    titulo: m['titulo'] as String,
    esTexto: m['esTexto'] as bool,
    // Los datos sin este campo toman el lugar que tienen en el formato
    // inicial
    padre: m.containsKey('padre')
        ? m['padre'] as String?
        : formatoInicial().where((s) => s.id == m['id']).firstOrNull?.padre,
    elementos: List<String>.from(m['elementos'] as List),
  );
}
