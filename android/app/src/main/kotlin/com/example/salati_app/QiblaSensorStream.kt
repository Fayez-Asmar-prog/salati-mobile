package com.example.salati_app

import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.plugin.common.EventChannel

/**
 * قناة بث حساسات البوصلة الأصلية باستخدام دمج الحساسات (TYPE_ROTATION_VECTOR)
 * مع تصحيح الانحراف المغناطيسي تلقائياً عبر GeomagneticField للوصول إلى الشمال الجغرافي الحقيقي.
 */
class QiblaSensorStream(private val context: Context) : EventChannel.StreamHandler, SensorEventListener {

    private var sensorManager: SensorManager? = null
    private var eventSink: EventChannel.EventSink? = null
    private var useRotationVector = false
    private var declinationDegrees: Float = 0f
    private var currentAccuracy: Int = SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM
    private var lastEmitMs: Long = 0L

    private val rotationMatrix = FloatArray(9)
    private val orientationAngles = FloatArray(3)
    private var lastAccel: FloatArray? = null
    private var lastMagnet: FloatArray? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        sensorManager = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager

        var lat = 31.9539
        var lng = 35.9106
        var alt = 750.0
        if (arguments is Map<*, *>) {
            (arguments["lat"] as? Number)?.let { lat = it.toDouble() }
            (arguments["lng"] as? Number)?.let { lng = it.toDouble() }
            (arguments["alt"] as? Number)?.let { alt = it.toDouble() }
        }

        declinationDegrees = try {
            GeomagneticField(
                lat.toFloat(),
                lng.toFloat(),
                alt.toFloat(),
                System.currentTimeMillis()
            ).declination
        } catch (_: Exception) {
            0f
        }

        val sm = sensorManager
        if (sm == null) {
            eventSink?.success(mapOf("available" to false))
            return
        }

        val rotationSensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        if (rotationSensor != null) {
            useRotationVector = true
            sm.registerListener(this, rotationSensor, SensorManager.SENSOR_DELAY_GAME)
            // مراقبة دقة حساس المغناطيس أيضاً لاكتشاف التداخل المعدني بدقة
            sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)?.let { magSensor ->
                sm.registerListener(this, magSensor, SensorManager.SENSOR_DELAY_UI)
            }
            return
        }

        val accelSensor = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        val magSensor = sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        if (accelSensor != null && magSensor != null) {
            useRotationVector = false
            sm.registerListener(this, accelSensor, SensorManager.SENSOR_DELAY_GAME)
            sm.registerListener(this, magSensor, SensorManager.SENSOR_DELAY_GAME)
        } else {
            eventSink?.success(mapOf("available" to false))
        }
    }

    override fun onCancel(arguments: Any?) {
        try {
            sensorManager?.unregisterListener(this)
        } catch (_: Exception) {}
        lastAccel = null
        lastMagnet = null
        eventSink = null
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null || eventSink == null) return

        var headingReady = false
        var magneticAzimuthDeg = 0f

        if (useRotationVector) {
            if (event.sensor.type == Sensor.TYPE_ROTATION_VECTOR) {
                SensorManager.getRotationMatrixFromVector(rotationMatrix, event.values)
                SensorManager.getOrientation(rotationMatrix, orientationAngles)
                magneticAzimuthDeg = Math.toDegrees(orientationAngles[0].toDouble()).toFloat()
                headingReady = true
            }
        } else {
            when (event.sensor.type) {
                Sensor.TYPE_ACCELEROMETER -> lastAccel = event.values.clone()
                Sensor.TYPE_MAGNETIC_FIELD -> lastMagnet = event.values.clone()
            }
            val a = lastAccel
            val m = lastMagnet
            if (a != null && m != null) {
                if (SensorManager.getRotationMatrix(rotationMatrix, null, a, m)) {
                    SensorManager.getOrientation(rotationMatrix, orientationAngles)
                    magneticAzimuthDeg = Math.toDegrees(orientationAngles[0].toDouble()).toFloat()
                    headingReady = true
                }
            }
        }

        if (!headingReady) return

        val now = System.currentTimeMillis()
        if (now - lastEmitMs < 28L) return
        lastEmitMs = now

        val normalizedMagnetic = (magneticAzimuthDeg + 360f) % 360f
        val trueHeading = (normalizedMagnetic + declinationDegrees + 360f) % 360f

        try {
            eventSink?.success(
                mapOf(
                    "available" to true,
                    "heading" to trueHeading.toDouble(),
                    "magneticHeading" to normalizedMagnetic.toDouble(),
                    "declination" to declinationDegrees.toDouble(),
                    "accuracy" to currentAccuracy
                )
            )
        } catch (_: Exception) {}
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        if (sensor == null) return
        if (sensor.type == Sensor.TYPE_MAGNETIC_FIELD || sensor.type == Sensor.TYPE_ROTATION_VECTOR) {
            currentAccuracy = accuracy
        }
    }
}
