/// Un apartado de la pantalla de una persona en Cumpleaños.
///
/// Con [esTexto] guarda un texto libre en [texto]; sin él guarda una
/// lista en [elementos]. Con [padre] se muestra dentro del cuadro de ese
/// apartado; sin él tiene su propio cuadro.
class BirthdaySection {
  final String id;
  String titulo;
  final bool esTexto;
  final String? padre;
  List<String> elementos;
  String texto;

  BirthdaySection({
    required this.id,
    required this.titulo,
    this.esTexto = false,
    this.padre,
    List<String>? elementos,
    this.texto = '',
  }) : elementos = elementos ?? [];

  bool get tieneInfo =>
      esTexto ? texto.trim().isNotEmpty : elementos.isNotEmpty;
}
