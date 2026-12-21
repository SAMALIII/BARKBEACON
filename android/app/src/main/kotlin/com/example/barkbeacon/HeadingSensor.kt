package com.example.barkbeacon

import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Compass heading provider.
 *
 * Uses the fused TYPE_ROTATION_VECTOR sensor when available and falls back to
 * accelerometer + magnetometer. Heading is measured clockwise from MAGNETIC
 * north in degrees [0, 360). Dart adds the magnetic declination to get true
 * north so it matches GPS bearings.
 *
 * The phone may be held flat (typical for a radar) or upright; when it is
 * upright the axes are remapped so the heading is the direction the back of
 * the phone is facing.
 */
class HeadingSensor(context: Context) :
    EventChannel.StreamHandler,
    SensorEventListener,
    MethodChannel.MethodCallHandler {

    private val sensorManager =
        context.getSystemService(Context.SENSOR_SERVICE) as SensorManager

    private var sink: EventChannel.EventSink? = null
    private var accuracy: Int = SensorManager.SENSOR_STATUS_UNRELIABLE
    private var lastEmitMs: Long = 0L

    private val rotation = FloatArray(9)
    private val remapped = FloatArray(9)
    private val orientation = FloatArray(3)
    private val gravity = FloatArray(3)
    private val geomagnetic = FloatArray(3)
    private var haveGravity = false
    private var haveMagnetic = false
    private var usingRotationVector = false

    // ---- MethodChannel: "barkbeacon/heading" -------------------------------

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(isAvailable())
            "declination" -> {
                val lat = call.argument<Double>("lat") ?: 0.0
                val lon = call.argument<Double>("lon") ?: 0.0
                val alt = call.argument<Double>("alt") ?: 0.0
                val field = GeomagneticField(
                    lat.toFloat(),
                    lon.toFloat(),
                    alt.toFloat(),
                    System.currentTimeMillis()
                )
                result.success(field.declination.toDouble())
            }
            else -> result.notImplemented()
        }
    }

    private fun isAvailable(): Boolean {
        if (sensorManager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) != null) return true
        return sensorManager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) != null &&
            sensorManager.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD) != null
    }

    // ---- EventChannel: "barkbeacon/heading_stream" -------------------------

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        haveGravity = false
        haveMagnetic = false

        val rotationVector = sensorManager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        if (rotationVector != null) {
            usingRotationVector = true
            sensorManager.registerListener(
                this, rotationVector, SensorManager.SENSOR_DELAY_GAME
            )
            return
        }

        val acc = sensorManager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        val mag = sensorManager.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        if (acc == null || mag == null) {
            events?.error("NO_SENSOR", "This phone has no compass sensor.", null)
            return
        }
        usingRotationVector = false
        sensorManager.registerListener(this, acc, SensorManager.SENSOR_DELAY_GAME)
        sensorManager.registerListener(this, mag, SensorManager.SENSOR_DELAY_GAME)
    }

    override fun onCancel(arguments: Any?) {
        sensorManager.unregisterListener(this)
        sink = null
    }

    fun shutdown() {
        sensorManager.unregisterListener(this)
        sink = null
    }

    // ---- SensorEventListener ----------------------------------------------

    override fun onAccuracyChanged(sensor: Sensor?, newAccuracy: Int) {
        accuracy = newAccuracy
    }

    override fun onSensorChanged(event: SensorEvent) {
        when (event.sensor.type) {
            Sensor.TYPE_ROTATION_VECTOR -> {
                // Some devices report 5 values; getRotationMatrixFromVector wants <= 4.
                val values =
                    if (event.values.size > 4) event.values.copyOfRange(0, 4) else event.values
                SensorManager.getRotationMatrixFromVector(rotation, values)
            }
            Sensor.TYPE_ACCELEROMETER -> {
                lowPass(event.values, gravity, haveGravity)
                haveGravity = true
                if (!haveMagnetic) return
                if (!SensorManager.getRotationMatrix(rotation, null, gravity, geomagnetic)) return
            }
            Sensor.TYPE_MAGNETIC_FIELD -> {
                lowPass(event.values, geomagnetic, haveMagnetic)
                haveMagnetic = true
                if (!haveGravity) return
                if (!SensorManager.getRotationMatrix(rotation, null, gravity, geomagnetic)) return
            }
            else -> return
        }

        val now = System.currentTimeMillis()
        if (now - lastEmitMs < 25) return // ~40 Hz max
        lastEmitMs = now

        // rotation[8] = how much the phone's Z axis points up. ~1 when flat.
        val flat = Math.abs(rotation[8]) > 0.7f
        val matrix: FloatArray
        if (flat) {
            matrix = rotation
        } else {
            SensorManager.remapCoordinateSystem(
                rotation,
                SensorManager.AXIS_X,
                SensorManager.AXIS_Z,
                remapped
            )
            matrix = remapped
        }
        SensorManager.getOrientation(matrix, orientation)

        var degrees = Math.toDegrees(orientation[0].toDouble())
        if (degrees < 0) degrees += 360.0

        sink?.success(
            mapOf(
                "heading" to degrees,
                "accuracy" to accuracy,
                "flat" to flat
            )
        )
    }

    private fun lowPass(input: FloatArray, output: FloatArray, initialised: Boolean) {
        if (!initialised) {
            for (i in 0..2) output[i] = input[i]
            return
        }
        val alpha = 0.15f
        for (i in 0..2) output[i] = output[i] + alpha * (input[i] - output[i])
    }
}
