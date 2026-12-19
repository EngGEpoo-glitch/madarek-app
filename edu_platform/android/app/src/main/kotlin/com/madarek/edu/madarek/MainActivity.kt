package com.madarek.edu.madarek

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Hosts the Flutter app and answers the two platform calls it needs.
 *
 * One turns `FLAG_SECURE` on while an exam is open, which blocks screenshots
 * and screen recording and blanks the app in the recent-apps preview.
 *
 * The other is the update flow: whether this phone allows the app to install
 * packages at all, the settings screen that grants it, and handing a downloaded
 * APK to the system installer. The install itself is always the student's tap
 * on Android's own screen; nothing here installs silently.
 */
class MainActivity : FlutterActivity() {

    private var pendingWelcome: Pair<String, String>? = null


    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SECURE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        setSecureScreen(enabled)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WELCOME_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "showWelcome" -> {
                    val title = call.argument<String>("title") ?: "برهان"
                    val body = call.argument<String>("body") ?: ""
                    showWelcome(title, body)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INSTALL_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallPackages" -> result.success(canInstallPackages())
                    "openInstallPermissionSettings" -> {
                        openInstallPermissionSettings()
                        result.success(null)
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("bad_arguments", "no apk path", null)
                        } else {
                            try {
                                installApk(path)
                                result.success(null)
                            } catch (error: Exception) {
                                result.error(
                                    "install_failed",
                                    error.message ?: "could not open the installer",
                                    null,
                                )
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** The one welcome notification after an update. Android 13+ needs the
     *  user's permission; asking is the whole flow, a no just stays silent. */
    private fun showWelcome(title: String, body: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            pendingWelcome = title to body
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                WELCOME_PERMISSION_REQUEST,
            )
            return
        }
        postWelcome(title, body)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == WELCOME_PERMISSION_REQUEST) {
            val pending = pendingWelcome
            pendingWelcome = null
            if (pending != null &&
                grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
            ) {
                postWelcome(pending.first, pending.second)
            }
        }
    }

    private fun postWelcome(title: String, body: String) {
        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    WELCOME_CHANNEL_ID,
                    "برهان",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
        }
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(this, WELCOME_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
            .build()
        manager.notify(WELCOME_NOTIFICATION_ID, notification)
    }

    private fun setSecureScreen(enabled: Boolean) {
        if (enabled) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    /** Android 8 and later asks per app, and starts at "no". Older versions
     *  have no such setting, so the answer there is always yes. */
    private fun canInstallPackages(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }

    private fun openInstallPermissionSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
            data = Uri.parse("package:$packageName")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun installApk(path: String) {
        val file = File(path)
        require(file.exists()) { "the downloaded file is gone" }
        // The cache is private, so the installer gets a grant for this one file
        // through the provider declared in the manifest, and nothing else.
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    companion object {
        private const val SECURE_CHANNEL = "madarek/secure_screen"
        private const val INSTALL_CHANNEL = "madarek/apk_install"
        private const val WELCOME_CHANNEL = "madarek/welcome_notification"
        private const val WELCOME_CHANNEL_ID = "borhan_welcome"
        private const val WELCOME_NOTIFICATION_ID = 2049
        private const val WELCOME_PERMISSION_REQUEST = 71
    }
}
