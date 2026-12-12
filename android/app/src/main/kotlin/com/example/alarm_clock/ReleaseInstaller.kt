package com.example.alarm_clock

import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.lifecycle.Lifecycle
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import java.util.zip.ZipFile
import kotlin.concurrent.thread

/** Android package checks and the handoff to the system package installer. */
internal class ReleaseInstaller(private val activity: MainActivity) {
    companion object {
        private const val CHANNEL = "com.example.alarm_clock/release_update"
        private const val INSTALL_REQUEST = 2801
        private const val APK_TYPE = "application/vnd.android.package-archive"
        private const val MAX_APK_BYTES = 128L * 1024 * 1024
        private val MAX_AGE = TimeUnit.DAYS.toMillis(1)
        private val FILE_NAME = Regex("release-[A-Za-z0-9]+\\.apk")
        private val HASH = Regex("[a-f0-9]{64}")
    }

    private val root get() = File(activity.cacheDir, "release-update")
    private val staging get() = File(root, "staging")
    private val verified get() = File(root, "verified")
    private var installing: Pair<Uri, MethodChannel.Result>? = null
    private var verifying = false
    private val foreground get() = activity.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)

    private class Rejected(val code: String) : Exception()

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "device" -> {
                        val pkg = installed()
                        // The headless alarm engine never registers this channel.
                        if (!foreground) throw Rejected("unavailable")
                        cleanExpired()
                        result.success(mapOf(
                            "versionCode" to versionCode(pkg),
                            "versionName" to pkg.versionName,
                            "abis" to Build.SUPPORTED_ABIS.toList()
                        ))
                    }
                    "prepare" -> {
                        if (!foreground) throw Rejected("unavailable")
                        cleanExpired()
                        staging.mkdirs()
                        result.success(File.createTempFile("release-", ".apk", staging).absolutePath)
                    }
                    "verify", "install" -> verifyAsync(call, result)
                    "openInstallSettings" -> {
                        if (!foreground) throw Rejected("unavailable")
                        if (!canInstall()) {
                            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.fromParts("package", activity.packageName, null))
                            } else {
                                Intent(Settings.ACTION_SECURITY_SETTINGS)
                            }
                            activity.startActivity(systemActivity(intent))
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Rejected) {
                result.error(e.code, null, null)
            } catch (_: Exception) {
                result.error("unavailable", null, null)
            }
        }
    }

    private fun verifyAsync(call: MethodCall, result: MethodChannel.Result) {
        if (!foreground || verifying || installing != null) throw Rejected("unavailable")
        val install = call.method == "install"
        verifying = true
        thread(name = "verify-release-apk") {
            val outcome = runCatching {
                val apk = File(call.argument<String>("path") ?: throw Rejected("expired")).canonicalFile
                val directory = if (install) verified else staging
                if (apk.parentFile != directory.canonicalFile ||
                    !FILE_NAME.matches(apk.name) || !apk.isFile || expired(apk)
                ) throw Rejected("expired")
                validate(apk, call)
                if (install) {
                    apk
                } else {
                    verified.mkdirs()
                    val destination = File(verified, apk.name)
                    if (destination.exists() || !apk.renameTo(destination)) throw Rejected("unavailable")
                    destination
                }
            }
            activity.runOnUiThread {
                verifying = false
                try {
                    val apk = outcome.getOrThrow()
                    if (install) launchInstaller(apk, result) else result.success(apk.absolutePath)
                } catch (e: Rejected) {
                    result.error(e.code, null, null)
                } catch (_: Exception) {
                    result.error(if (install) "installer" else "corrupt", null, null)
                }
            }
        }
    }

    private fun validate(apk: File, call: MethodCall) {
        val size = call.argument<Number>("size")?.toLong() ?: throw Rejected("corrupt")
        val hash = call.argument<String>("sha256") ?: throw Rejected("corrupt")
        if (size !in 1L..MAX_APK_BYTES || apk.length() != size || !HASH.matches(hash)) {
            throw Rejected("corrupt")
        }
        val sha256 = MessageDigest.getInstance("SHA-256")
        apk.inputStream().buffered().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                sha256.update(buffer, 0, read)
            }
        }
        if (sha256.digest().joinToString("") { "%02x".format(it) } != hash) {
            throw Rejected("corrupt")
        }
        val abi = call.argument<String>("abi")
        if (abi == null || abi !in Build.SUPPORTED_ABIS ||
            !ZipFile(apk).use { it.getEntry("lib/$abi/libflutter.so") != null }
        ) throw Rejected("abi")

        val archive = activity.packageManager.getPackageArchiveInfo(apk.absolutePath, signingFlag())
            ?: throw Rejected("corrupt")
        val installed = installed()
        if (archive.packageName != installed.packageName) throw Rejected("package")
        if (versionCode(archive) != call.argument<Number>("versionCode")?.toLong() ||
            archive.versionName != call.argument<String>("versionName") ||
            versionCode(archive) <= versionCode(installed)
        ) throw Rejected("version")
        val signers = signers(archive)
        // Only accept the same current signer set. The OS verifies the APK again.
        if (signers.isEmpty() || signers != signers(installed)) throw Rejected("signature")
    }

    @Suppress("DEPRECATION")
    private fun installed(): PackageInfo =
        activity.packageManager.getPackageInfo(activity.packageName, signingFlag())

    @Suppress("DEPRECATION")
    private fun signingFlag() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
        PackageManager.GET_SIGNING_CERTIFICATES
    } else {
        PackageManager.GET_SIGNATURES
    }

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<Signature> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners?.toSet().orEmpty()
        } else {
            info.signatures?.toSet().orEmpty()
        }

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun canInstall(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            activity.packageManager.canRequestPackageInstalls()
        } else {
            Settings.Secure.getInt(activity.contentResolver, Settings.Secure.INSTALL_NON_MARKET_APPS, 0) == 1
        }

    @Suppress("DEPRECATION")
    private fun launchInstaller(apk: File, result: MethodChannel.Result) {
        if (!foreground) throw Rejected("unavailable")
        if (!canInstall()) throw Rejected("installPermission")
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.release_update", apk)
        val intent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
            setDataAndType(uri, APK_TYPE)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            putExtra(Intent.EXTRA_RETURN_RESULT, true)
        }
        activity.startActivityForResult(systemActivity(intent, "installer"), INSTALL_REQUEST)
        installing = uri to result
    }

    private fun systemActivity(intent: Intent, error: String = "unavailable"): Intent {
        val target = activity.packageManager.resolveActivity(
            intent, PackageManager.MATCH_DEFAULT_ONLY or PackageManager.MATCH_SYSTEM_ONLY
        )?.activityInfo ?: throw Rejected(error)
        if ((target.applicationInfo.flags and ApplicationInfo.FLAG_SYSTEM) == 0) {
            throw Rejected(error)
        }
        return intent.setClassName(target.packageName, target.name)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int) {
        if (requestCode != INSTALL_REQUEST) return
        val (uri, reply) = installing ?: return
        installing = null
        activity.revokeUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        reply.success(when (resultCode) {
            Activity.RESULT_OK -> "installed"
            Activity.RESULT_CANCELED -> "cancelled"
            else -> "failed"
        })
    }

    private fun expired(file: File) = System.currentTimeMillis() - file.lastModified() !in 0L..MAX_AGE

    private fun cleanExpired() {
        if (verifying || installing != null) return
        for (directory in listOf(staging, verified)) {
            directory.listFiles()?.forEach { file ->
                if (FILE_NAME.matches(file.name) && expired(file)) file.delete()
            }
        }
    }
}

class ReleaseUpdateFileProvider : FileProvider()
