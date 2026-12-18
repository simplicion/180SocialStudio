package com.workspace180.socialmanager

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.os.StatFs
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Exposes device physical RAM, available memory, free storage, and ABI capabilities
 * so the Flutter layer can determine eligible on-device Gemma 4 model tiers safely.
 */
object DeviceCapabilityPlugin {
    private const val CHANNEL = "com.workspace180.socialmanager/device_capability"

    fun register(flutterEngine: FlutterEngine, context: Context) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCapabilities" -> {
                        try {
                            val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                            val memInfo = ActivityManager.MemoryInfo()
                            am.getMemoryInfo(memInfo)

                            val stat = StatFs(context.filesDir.absolutePath)
                            val freeDisk = stat.availableBytes
                            val totalDisk = stat.totalBytes

                            result.success(
                                mapOf(
                                    "platform" to "android",
                                    "totalRamBytes" to memInfo.totalMem,
                                    "availRamBytes" to memInfo.availMem,
                                    "lowMemory" to memInfo.lowMemory,
                                    "thresholdBytes" to memInfo.threshold,
                                    "freeDiskBytes" to freeDisk,
                                    "totalDiskBytes" to totalDisk,
                                    "abis" to Build.SUPPORTED_ABIS.toList(),
                                    "deviceModel" to "${Build.MANUFACTURER} ${Build.MODEL}".trim(),
                                    "sdkInt" to Build.VERSION.SDK_INT,
                                )
                            )
                        } catch (t: Throwable) {
                            result.error("CAPABILITY_ERROR", t.message ?: "Failed to read device capabilities", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
