package com.example.alarm_clock

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Serializes schema initialization across this process's Flutter engines.
 * Channel handlers and engine lifecycle callbacks run on the main thread.
 */
internal object AlarmDatabaseOpenGate {
    private const val CHANNEL = "com.example.alarm_clock/database_open"
    private val waiting = LinkedHashMap<FlutterEngine, MethodChannel.Result>()
    private var owner: FlutterEngine? = null

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "acquire" -> {
                        if (owner == engine || waiting.containsKey(engine)) {
                            result.error("DUPLICATE_ACQUIRE", "Engine already requested the database lock", null)
                        } else if (owner == null) {
                            owner = engine
                            result.success(null)
                        } else {
                            waiting[engine] = result
                        }
                    }
                    "release" -> {
                        release(engine)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        engine.addEngineLifecycleListener(object : FlutterEngine.EngineLifecycleListener {
            override fun onPreEngineRestart() = release(engine)
            override fun onEngineWillDestroy() = release(engine)
        })
    }

    private fun release(engine: FlutterEngine) {
        waiting.remove(engine)
        if (owner != engine) return
        val next = waiting.entries.firstOrNull()
        owner = next?.key
        if (next != null) {
            val result = waiting.remove(next.key)
            result?.success(null)
        }
    }
}
