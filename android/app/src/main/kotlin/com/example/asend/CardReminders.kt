package com.example.asend

import android.app.Notification
import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Avisos del día de corte de las tarjetas. La app manda la lista de los que
 * vienen, ya con su texto, y aquí se programa solo el siguiente.
 */
object CardReminders {
    const val ACCION_AVISAR = "com.example.asend.AVISAR_CORTES"

    private const val PREFERENCIAS = "cortes"
    private const val CLAVE = "datos"
    private const val CLAVE_ULTIMO = "ultimo"
    private const val CANAL = "cortes_tarjeta"
    private const val ID = 1002

    private class Aviso(val momento: Long, val titulo: String, val texto: String)

    /** Guarda los avisos que manda la app y programa el siguiente. */
    fun sincronizar(context: Context, datos: Map<*, *>) {
        val avisos = JSONArray()
        if (datos["activo"] as Boolean) {
            for (a in datos["avisos"] as List<*>) avisos.put(JSONObject(a as Map<*, *>))
        }

        preferencias(context).edit().putString(CLAVE, avisos.toString()).apply()
        programar(context)
    }

    /** Los que no se han mostrado, por fecha. */
    private fun pendientes(context: Context): List<Aviso> {
        val texto = preferencias(context).getString(CLAVE, null) ?: return emptyList()
        val ultimo = preferencias(context).getLong(CLAVE_ULTIMO, 0)
        val lista = JSONArray(texto)

        return List(lista.length()) { i ->
            val a = lista.getJSONObject(i)
            Aviso(a.getLong("momento"), a.getString("titulo"), a.getString("texto"))
        }.filter { it.momento > ultimo }.sortedBy { it.momento }
    }

    fun programar(context: Context) {
        Reminders.ponerAlarma(
            context,
            ACCION_AVISAR,
            pendientes(context).firstOrNull()?.momento,
        )
    }

    /** Muestra los que ya tocan. Dos tarjetas el mismo día salen aparte. */
    fun avisar(context: Context) {
        val ahora = System.currentTimeMillis()
        for (aviso in pendientes(context).filter { it.momento <= ahora }) {
            val constructor = Reminders
                .nuevoAviso(context, CANAL, "Cortes de tarjeta")
                .setContentTitle(aviso.titulo)
                .setContentText(aviso.texto)
                .setStyle(Notification.BigTextStyle().bigText(aviso.texto))
            Reminders.administrador(context).notify(aviso.titulo, ID, constructor.build())
        }
        preferencias(context).edit().putLong(CLAVE_ULTIMO, ahora).apply()
    }

    private fun preferencias(context: Context) =
        context.getSharedPreferences(PREFERENCIAS, Context.MODE_PRIVATE)
}
