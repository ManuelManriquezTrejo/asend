package com.example.asend

import java.util.Calendar
import java.util.Locale

/** Un hábito con hora de inicio. [minuto] cuenta desde la medianoche. */
data class HabitReminder(val nombre: String, val minuto: Int, val hecho: Boolean)

/**
 * Decide qué hábitos faltan y cuándo toca el siguiente aviso. Solo hace
 * cuentas: no usa nada del teléfono.
 *
 * [dia] es el día para el que valen los "hecho" guardados. Si ya cambió el
 * día, todos los hábitos cuentan como pendientes.
 */
object ReminderPlan {
    /** El día de la app empieza a las 4 AM, igual que en AppConfig. */
    private const val CORTE = 4 * 60

    /** Último aviso del día: 23:00. */
    private const val ULTIMO = 23 * 60

    private const val DIA = 24 * 60

    /** Medianoche del día de la app: antes de las 4 AM todavía es ayer. */
    private fun inicioDelDia(ahora: Calendar): Calendar {
        val dia = ahora.clone() as Calendar
        if (minutoDelReloj(ahora) < CORTE) dia.add(Calendar.DAY_OF_MONTH, -1)
        dia.set(Calendar.HOUR_OF_DAY, 0)
        dia.set(Calendar.MINUTE, 0)
        dia.set(Calendar.SECOND, 0)
        dia.set(Calendar.MILLISECOND, 0)
        return dia
    }

    private fun minutoDelReloj(ahora: Calendar): Int =
        ahora.get(Calendar.HOUR_OF_DAY) * 60 + ahora.get(Calendar.MINUTE)

    /** Minutos desde que empezó el día de la app. A la 1 AM son 25 horas. */
    private fun minutoDelDia(ahora: Calendar): Int {
        val minuto = minutoDelReloj(ahora)
        return if (minuto < CORTE) minuto + DIA else minuto
    }

    /** Día de la app como texto, por ejemplo 2026-12-28. */
    fun dia(ahora: Calendar): String {
        val inicio = inicioDelDia(ahora)
        return String.format(
            Locale.US,
            "%04d-%02d-%02d",
            inicio.get(Calendar.YEAR),
            inicio.get(Calendar.MONTH) + 1,
            inicio.get(Calendar.DAY_OF_MONTH),
        )
    }

    private fun sinRegistrar(
        habitos: List<HabitReminder>,
        dia: String,
        ahora: Calendar,
    ): List<HabitReminder> =
        if (dia == dia(ahora)) habitos.filter { !it.hecho } else habitos

    /** Hábitos sin registrar cuya hora ya llegó. */
    fun pendientes(
        habitos: List<HabitReminder>,
        dia: String,
        ahora: Calendar,
    ): List<HabitReminder> {
        val minuto = minutoDelDia(ahora)
        return sinRegistrar(habitos, dia, ahora).filter { it.minuto <= minuto }
    }

    /** Si todavía es hora de sonar. Un aviso muy atrasado ya no suena. */
    fun puedeSonar(ahora: Calendar): Boolean = minutoDelDia(ahora) < ULTIMO + 60

    /**
     * Momento del siguiente aviso en milisegundos, o null si no hay hábitos
     * con hora. Es lo que ocurra primero: la hora de inicio de un hábito
     * pendiente, o la siguiente hora en punto si alguno ya está atrasado.
     * Con todo registrado, es la primera hora de inicio de mañana.
     */
    fun siguiente(
        habitos: List<HabitReminder>,
        dia: String,
        ahora: Calendar,
    ): Long? {
        if (habitos.isEmpty()) return null

        val minuto = minutoDelDia(ahora)
        val faltan = sinRegistrar(habitos, dia, ahora)
        val opciones = faltan.map { it.minuto }.filter { it > minuto }.toMutableList()

        if (faltan.any { it.minuto <= minuto }) {
            val enPunto = (minuto / 60 + 1) * 60
            if (enPunto <= ULTIMO) opciones.add(enPunto)
        }

        val momento = inicioDelDia(ahora)
        val hoy = opciones.minOrNull()
        if (hoy == null) momento.add(Calendar.DAY_OF_MONTH, 1)
        val elegido = hoy ?: habitos.minOf { it.minuto }

        momento.set(Calendar.HOUR_OF_DAY, elegido / 60)
        momento.set(Calendar.MINUTE, elegido % 60)
        return momento.timeInMillis
    }

    /** Milisegundos que faltan para que cierre el día de la app. */
    fun hastaElCierre(ahora: Calendar): Long {
        val cierre = inicioDelDia(ahora)
        cierre.add(Calendar.DAY_OF_MONTH, 1)
        cierre.set(Calendar.HOUR_OF_DAY, CORTE / 60)
        return cierre.timeInMillis - ahora.timeInMillis
    }

    fun titulo(cantidad: Int): String =
        if (cantidad == 1) "Hábito pendiente" else "Hábitos pendientes"
}
