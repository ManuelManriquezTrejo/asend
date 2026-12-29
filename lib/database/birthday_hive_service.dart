import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:asend/models/birthday.dart';
import 'package:asend/models/birthday_adapter.dart';

class BirthdayHiveService {
  static const String birthdaysBox = 'birthdays';

  /// Apartados de cada persona, con su id como clave. Guarda tipos
  /// simples, así que no necesita adapter.
  static const String sectionsBox = 'birthday_sections';

  static Future<void> initializeBirthdayHive() async {
    try {
      Hive.registerAdapter(BirthdayAdapter());

      // 🧨 BORRAR DATOS - descomentar, correr UNA vez y volver a comentar
      // await Hive.deleteBoxFromDisk(birthdaysBox);

      await Hive.openBox<Birthday>(birthdaysBox);
      await Hive.openBox(sectionsBox);
    } catch (e) {
      debugPrint('❌ Error al inicializar Birthdays Hive: $e');
    }
  }

  static Box<Birthday> getBirthdaysBox() => Hive.box<Birthday>(birthdaysBox);

  static Box getSectionsBox() => Hive.box(sectionsBox);
}