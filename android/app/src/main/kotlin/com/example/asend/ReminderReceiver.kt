package com.example.asend

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Despierta con la alarma de hábitos o la de cortes de tarjeta y muestra el
 * aviso. También con el encendido del teléfono, una actualización de la app
 * o un cambio de hora, porque en esos casos hay que volver a programar las
 * alarmas.
 */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            when (intent.action) {
                Reminders.ACCION_AVISAR -> Reminders.avisar(context)
                CardReminders.ACCION_AVISAR -> CardReminders.avisar(context)
            }
        } finally {
            Reminders.programar(context)
            CardReminders.programar(context)
        }
    }
}
