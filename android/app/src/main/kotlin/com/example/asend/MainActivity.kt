package com.example.asend

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var respuestaPermiso: MethodChannel.Result? = null

    /** Conecta los avisos con HabitReminderService y CardReminderService. */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CANAL)
            .setMethodCallHandler { llamada, respuesta ->
                when (llamada.method) {
                    "sincronizar" -> {
                        Reminders.sincronizar(applicationContext, llamada.arguments as Map<*, *>)
                        respuesta.success(null)
                    }
                    "sincronizarCortes" -> {
                        CardReminders.sincronizar(
                            applicationContext,
                            llamada.arguments as Map<*, *>,
                        )
                        respuesta.success(null)
                    }
                    "pedirPermiso" -> pedirPermiso(respuesta)
                    "abrirAjustes" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            ),
                        )
                        respuesta.success(null)
                    }
                    else -> respuesta.notImplemented()
                }
            }
    }

    /**
     * Responde true si la app puede mostrar notificaciones. En Android 13 o
     * más nuevo, si falta el permiso, muestra la pregunta del sistema.
     */
    private fun pedirPermiso(respuesta: MethodChannel.Result) {
        val falta = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED

        if (!falta || respuestaPermiso != null) {
            respuesta.success(puedeNotificar())
            return
        }

        respuestaPermiso = respuesta
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PEDIR_PERMISO)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PEDIR_PERMISO) return

        respuestaPermiso?.success(puedeNotificar())
        respuestaPermiso = null
    }

    private fun puedeNotificar(): Boolean =
        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .areNotificationsEnabled()

    private companion object {
        const val CANAL = "asend/recordatorios"
        const val PEDIR_PERMISO = 4101
    }
}
