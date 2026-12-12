package com.example.alarm_clock

import android.app.Activity
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.view.Surface
import io.flutter.plugin.common.EventChannel

/** Only active while Flutter has a visible, motion-enabled background. */
class WaterTilt(private val activity: Activity) : EventChannel.StreamHandler, SensorEventListener {
    private val manager = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var sink: EventChannel.EventSink? = null
    private var lastSample = 0L

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        val sensor = manager.getDefaultSensor(Sensor.TYPE_GRAVITY)
            ?: manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        if (sensor == null || !manager.registerListener(this, sensor, 33_333)) {
            events.endOfStream()
            return
        }
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        manager.unregisterListener(this)
        sink = null
        lastSample = 0L
    }

    @Suppress("DEPRECATION")
    override fun onSensorChanged(event: SensorEvent) {
        if (event.timestamp - lastSample < 30_000_000L) return
        lastSample = event.timestamp
        val x = event.values[0].toDouble()
        val y = event.values[1].toDouble()
        // Sensor axes use natural device orientation; Flutter y grows downwards.
        val tilt = when (activity.windowManager.defaultDisplay.rotation) {
            Surface.ROTATION_90 -> listOf(y, x)
            Surface.ROTATION_180 -> listOf(x, -y)
            Surface.ROTATION_270 -> listOf(-y, -x)
            else -> listOf(-x, y)
        }
        sink?.success(tilt)
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}
