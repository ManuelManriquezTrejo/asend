package com.example.asend

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Avisos de hábitos pendientes.
 *
 * Para gastar poca batería no queda nada corriendo: hay una sola alarma
 * programada a la vez. Al sonar muestra el aviso y programa la siguiente.
 * Los datos los manda la app cada vez que cambian y se guardan aquí, para
 * que funcione con la app cerrada.
 */
object Reminders {
    const val ACCION_AVISAR = "com.example.asend.AVISAR_HABITOS"

    private const val PREFERENCIAS = "recordatorios"
    private const val CLAVE = "datos"
    private const val CANAL = "habitos_pendientes"
    private const val ID = 1001

    private class Datos(
        val activo: Boolean,
        val dia: String,
        val habitos: List<HabitReminder>,
    )

    // ── Datos ──────────────────────────────────────────────

    /** Guarda lo que manda la app, reprograma y corrige el aviso visible. */
    fun sincronizar(context: Context, datos: Map<*, *>) {
        val habitos = JSONArray()
        for (h in datos["habitos"] as List<*>) habitos.put(JSONObject(h as Map<*, *>))

        val json = JSONObject()
            .put("activo", datos["activo"] as Boolean)
            .put("dia", datos["dia"] as String)
            .put("habitos", habitos)

        context.getSharedPreferences(PREFERENCIAS, Context.MODE_PRIVATE)
            .edit()
            .putString(CLAVE, json.toString())
            .apply()

        programar(context)
        corregirVisible(context)
    }

    private fun leer(context: Context): Datos? {
        val texto = context
            .getSharedPreferences(PREFERENCIAS, Context.MODE_PRIVATE)
            .getString(CLAVE, null) ?: return null

        val json = JSONObject(texto)
        val lista = json.getJSONArray("habitos")
        return Datos(
            activo = json.getBoolean("activo"),
            dia = json.getString("dia"),
            habitos = List(lista.length()) { i ->
                val h = lista.getJSONObject(i)
                HabitReminder(
                    nombre = h.getString("nombre"),
                    minuto = h.getInt("minuto"),
                    hecho = h.getBoolean("hecho"),
                )
            },
        )
    }

    // ── Alarma ─────────────────────────────────────────────

    /** Deja programada la siguiente alarma, o ninguna si no hace falta. */
    fun programar(context: Context) {
        val alarmas = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intento = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, ReminderReceiver::class.java).setAction(ACCION_AVISAR),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val datos = leer(context)
        val momento = if (datos == null || !datos.activo) {
            null
        } else {
            ReminderPlan.siguiente(datos.habitos, datos.dia, Calendar.getInstance())
        }

        if (momento == null) {
            alarmas.cancel(intento)
            return
        }

        // Sin permiso de alarma exacta el aviso llega, pero puede atrasarse
        val exacta = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            alarmas.canScheduleExactAlarms()
        if (exacta) {
            alarmas.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, momento, intento)
        } else {
            alarmas.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, momento, intento)
        }
    }

    // ── Notificación ───────────────────────────────────────

    /** Llegó la hora: avisa con sonido si falta algún hábito. */
    fun avisar(context: Context) {
        val datos = leer(context) ?: return
        val ahora = Calendar.getInstance()
        if (!datos.activo || !ReminderPlan.puedeSonar(ahora)) return

        val faltan = ReminderPlan.pendientes(datos.habitos, datos.dia, ahora)
        if (faltan.isNotEmpty()) mostrar(context, faltan, ahora, conSonido = true)
    }

    /**
     * Si el aviso está a la vista, le quita en silencio los hábitos que ya
     * se registraron, o lo borra si ya no falta ninguno.
     */
    private fun corregirVisible(context: Context) {
        val avisos = administrador(context)
        if (avisos.activeNotifications.none { it.id == ID }) return

        val datos = leer(context) ?: return
        val ahora = Calendar.getInstance()
        val faltan = if (datos.activo) {
            ReminderPlan.pendientes(datos.habitos, datos.dia, ahora)
        } else {
            emptyList()
        }

        if (faltan.isEmpty()) {
            avisos.cancel(ID)
        } else {
            mostrar(context, faltan, ahora, conSonido = false)
        }
    }

    private fun mostrar(
        context: Context,
        faltan: List<HabitReminder>,
        ahora: Calendar,
        conSonido: Boolean,
    ) {
        val avisos = administrador(context)
        val nombres = faltan.map { it.nombre }

        val constructor = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            avisos.createNotificationChannel(
                NotificationChannel(
                    CANAL,
                    "Hábitos pendientes",
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            )
            // Al cerrar el día (4 AM) el aviso se quita solo
            Notification.Builder(context, CANAL)
                .setTimeoutAfter(ReminderPlan.hastaElCierre(ahora))
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }

        // Cerrada muestra los nombres en una línea; abierta, uno por renglón
        val lista = if (nombres.size == 1) {
            nombres.first()
        } else {
            nombres.joinToString("\n") { "• $it" }
        }

        constructor
            .setSmallIcon(R.drawable.ic_notificacion)
            .setContentTitle(ReminderPlan.titulo(nombres.size))
            .setContentText(nombres.joinToString(", "))
            .setStyle(Notification.BigTextStyle().bigText(lista))
            .setContentIntent(abrirApp(context))
            .setOnlyAlertOnce(!conSonido)
            .setAutoCancel(true)

        // Un solo identificador: cada aviso reemplaza al anterior
        avisos.notify(ID, constructor.build())
    }

    private fun abrirApp(context: Context): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun administrador(context: Context): NotificationManager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
}
