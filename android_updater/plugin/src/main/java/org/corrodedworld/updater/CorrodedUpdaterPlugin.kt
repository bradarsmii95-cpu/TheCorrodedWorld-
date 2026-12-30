package org.corrodedworld.updater

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import java.io.File

class CorrodedUpdaterPlugin(godot: Godot) : GodotPlugin(godot) {
    override fun getPluginName() = "CorrodedUpdater"

    @UsedByGodot
    fun installApk(apkPath: String): String {
        val host = activity ?: return "activity_unavailable"
        val apk = File(apkPath)
        if (!apk.isFile || !apk.canRead() || apk.length() < 4L) return "file_missing"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !host.packageManager.canRequestPackageInstalls()
        ) {
            host.runOnUiThread {
                val settingsIntent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:" + host.packageName)
                )
                settingsIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                host.startActivity(settingsIntent)
            }
            return "permission_required"
        }

        return try {
            val contentUri = FileProvider.getUriForFile(
                host,
                host.packageName + ".updateprovider",
                apk
            )
            host.runOnUiThread {
                val installIntent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                    setDataAndType(contentUri, "application/vnd.android.package-archive")
                    flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK
                    putExtra(Intent.EXTRA_RETURN_RESULT, true)
                }
                host.startActivity(installIntent)
            }
            "opened"
        } catch (_: Exception) {
            "install_error"
        }
    }
}
