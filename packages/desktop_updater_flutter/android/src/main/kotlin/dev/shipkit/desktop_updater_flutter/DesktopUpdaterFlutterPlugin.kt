package dev.shipkit.desktop_updater_flutter

import android.app.Activity
import android.app.Application
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Instalação do .apk da atualização interna.
 *
 * Canal `desktop_updater_flutter/android`:
 * - `canInstall`: o app pode instalar pacotes ("Instalar apps desconhecidos").
 * - `openInstallSettings`: abre a tela do sistema dessa permissão.
 * - `install(path)`: cria a sessão do PackageInstaller, abre a confirmação do
 *   Android e responde `installed`, `canceled` ou `permissionRequired`;
 *   falha = erro no canal. O arquivo já foi conferido (tamanho e SHA-256)
 *   no Dart; o Android confere a assinatura do .apk.
 * - `freeDiskBytes(path)`: bytes livres no volume de `path`.
 */
class DesktopUpdaterFlutterPlugin : FlutterPlugin, ActivityAware,
    MethodChannel.MethodCallHandler {

    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private var activity: Activity? = null
    private val main = Handler(Looper.getMainLooper())

    /** Instalação em andamento (no máximo uma). */
    private var pending: Pending? = null

    private class Pending(
        val sessionId: Int,
        val result: MethodChannel.Result,
        val receiver: BroadcastReceiver,
    ) {
        /** A confirmação do Android já foi aberta. */
        var prompted = false
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        finish(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        binding.activity.application.registerActivityLifecycleCallbacks(lifecycle)
    }

    override fun onDetachedFromActivity() {
        activity?.application?.unregisterActivityLifecycleCallbacks(lifecycle)
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canInstall" -> result.success(canInstall())
            "openInstallSettings" -> result.success(openInstallSettings())
            "install" -> install(call.argument<String>("path"), result)
            "freeDiskBytes" -> result.success(freeDiskBytes(call.argument<String>("path")))
            else -> result.notImplemented()
        }
    }

    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            context.packageManager.canRequestPackageInstalls()

    private fun openInstallSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${context.packageName}"),
        )
        val from = activity
        return try {
            if (from != null) from.startActivity(intent)
            else context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun freeDiskBytes(path: String?): Long? = try {
        StatFs(path ?: context.filesDir.path).availableBytes
    } catch (e: Exception) {
        null
    }

    private fun install(path: String?, result: MethodChannel.Result) {
        val file = path?.let(::File)
        if (file == null || !file.isFile) {
            result.error("not_found", "instalador não encontrado: $path", null)
            return
        }
        if (pending != null) {
            result.error("busy", "já há uma instalação em andamento", null)
            return
        }
        if (!canInstall()) {
            result.success("permissionRequired")
            return
        }

        val installer = context.packageManager.packageInstaller
        var sessionId = -1
        try {
            val params = PackageInstaller.SessionParams(
                PackageInstaller.SessionParams.MODE_FULL_INSTALL,
            )
            params.setAppPackageName(context.packageName)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // Instalação NÃO silenciosa: o usuário sempre confirma.
                params.setRequireUserAction(
                    PackageInstaller.SessionParams.USER_ACTION_REQUIRED,
                )
            }
            sessionId = installer.createSession(params)
            installer.openSession(sessionId).use { session ->
                file.inputStream().use { input ->
                    session.openWrite("base.apk", 0, file.length()).use { out ->
                        input.copyTo(out)
                        session.fsync(out)
                    }
                }

                val action = "${context.packageName}.$ACTION_SUFFIX.$sessionId"
                val receiver = object : BroadcastReceiver() {
                    override fun onReceive(c: Context, intent: Intent) = onStatus(intent)
                }
                register(receiver, action)
                pending = Pending(sessionId, result, receiver)

                val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                    (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
                        PendingIntent.FLAG_MUTABLE else 0)
                val status = PendingIntent.getBroadcast(
                    context,
                    sessionId,
                    Intent(action).setPackage(context.packageName),
                    flags,
                )
                session.commit(status.intentSender)
            }
        } catch (e: Exception) {
            if (sessionId >= 0) runCatching { installer.abandonSession(sessionId) }
            val p = pending
            if (p != null) {
                finish(null)
            }
            result.error("install_failed", e.message ?: e.toString(), null)
        }
    }

    private fun onStatus(intent: Intent) {
        val p = pending ?: return
        when (val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val confirm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                else intent.getParcelableExtra(Intent.EXTRA_INTENT)
                if (confirm == null) {
                    finishError("sem tela de confirmação do Android")
                    return
                }
                p.prompted = true
                val from = activity
                try {
                    if (from != null) from.startActivity(confirm)
                    else context.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (e: Exception) {
                    finishError("não abriu a confirmação: ${e.message}")
                }
            }
            PackageInstaller.STATUS_SUCCESS -> finish("installed")
            PackageInstaller.STATUS_FAILURE_ABORTED -> finish("canceled")
            else -> {
                val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                finishError("status $status: ${message ?: "falha na instalação"}")
            }
        }
    }

    /**
     * Alguns aparelhos não avisam quando a confirmação é fechada. Ao voltar
     * para o app com a confirmação já aberta, confere se a sessão ainda
     * existe; se não existe mais, conta como cancelada.
     */
    private val lifecycle = object : Application.ActivityLifecycleCallbacks {
        override fun onActivityResumed(a: Activity) {
            if (a !== activity) return
            val p = pending ?: return
            if (!p.prompted) return
            main.postDelayed({
                val still = pending
                if (still === p &&
                    context.packageManager.packageInstaller.getSessionInfo(p.sessionId) == null
                ) {
                    finish("canceled")
                }
            }, RESUME_CHECK_MS)
        }

        override fun onActivityCreated(a: Activity, b: Bundle?) {}
        override fun onActivityStarted(a: Activity) {}
        override fun onActivityPaused(a: Activity) {}
        override fun onActivityStopped(a: Activity) {}
        override fun onActivitySaveInstanceState(a: Activity, b: Bundle) {}
        override fun onActivityDestroyed(a: Activity) {}
    }

    private fun register(receiver: BroadcastReceiver, action: String) {
        val filter = IntentFilter(action)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            context.registerReceiver(receiver, filter)
        }
    }

    /** Encerra a instalação pendente; [value] `null` = sem resposta (motor desligado). */
    private fun finish(value: String?) {
        val p = pending ?: return
        pending = null
        runCatching { context.unregisterReceiver(p.receiver) }
        if (value != null) main.post { p.result.success(value) }
    }

    private fun finishError(message: String) {
        val p = pending ?: return
        pending = null
        runCatching { context.unregisterReceiver(p.receiver) }
        main.post { p.result.error("install_failed", message, null) }
    }

    private companion object {
        const val CHANNEL = "desktop_updater_flutter/android"
        const val ACTION_SUFFIX = "DESKTOP_UPDATER_INSTALL_STATUS"
        const val RESUME_CHECK_MS = 1500L
    }
}
