package com.example.barkbeacon

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.content.Context
import android.os.ParcelUuid
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Makes this phone behave like a BarkBeacon pet tag by broadcasting a
 * non-connectable BLE advertisement containing:
 *   - the BarkBeacon 128-bit service UUID (so scanners can recognise a tag)
 *   - manufacturer data = 6 ASCII characters (the pet's tag id)
 *
 * Size check (legacy 31-byte advertising packet, no flags because it is
 * not connectable): 18 (UUID) + 10 (manufacturer data) = 28 bytes.
 */
class TagAdvertiser(private val context: Context) : MethodChannel.MethodCallHandler {

    private var callback: AdvertiseCallback? = null
    private var advertising = false

    private fun adapter(): BluetoothAdapter? {
        val manager =
            context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isSupported" -> {
                val a = adapter()
                // isMultipleAdvertisementSupported is only meaningful when BT is on.
                result.success(a != null)
            }
            "isAdvertising" -> result.success(advertising)
            "start" -> start(call, result)
            "stop" -> {
                stop()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    @SuppressLint("MissingPermission")
    private fun start(call: MethodCall, result: MethodChannel.Result) {
        val a = adapter()
        if (a == null) {
            result.error("NO_BLUETOOTH", "This device has no Bluetooth adapter.", null)
            return
        }
        if (!a.isEnabled) {
            result.error("BLUETOOTH_OFF", "Bluetooth is turned off.", null)
            return
        }
        if (!a.isMultipleAdvertisementSupported) {
            result.error(
                "NOT_SUPPORTED",
                "This phone cannot broadcast Bluetooth LE advertisements.",
                null
            )
            return
        }
        val advertiser = a.bluetoothLeAdvertiser
        if (advertiser == null) {
            result.error("NOT_SUPPORTED", "BLE advertiser is unavailable.", null)
            return
        }

        val uuid = call.argument<String>("serviceUuid")
        val tagId = call.argument<String>("tagId")
        val manufacturerId = call.argument<Int>("manufacturerId") ?: 0xFFFF
        val nameManufacturerId = call.argument<Int>("nameManufacturerId") ?: 0xFFFE
        val tagName = call.argument<String>("tagName")
        if (uuid == null || tagId == null || tagId.isEmpty() || tagId.length > 8) {
            result.error("BAD_ARGS", "serviceUuid and a tagId (1-8 chars) are required.", null)
            return
        }

        // Replace any previous advertisement.
        stop()

        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .setConnectable(false)
            .setTimeout(0)
            .build()

        val data = AdvertiseData.Builder()
            .setIncludeDeviceName(false)
            .setIncludeTxPowerLevel(false)
            .addServiceUuid(ParcelUuid.fromString(uuid))
            .addManufacturerData(manufacturerId, tagId.toByteArray(Charsets.US_ASCII))
            .build()

        // The custom tag name travels in the scan response (separate 31-byte packet).
        var scanResponse: AdvertiseData? = null
        if (!tagName.isNullOrBlank()) {
            var bytes = tagName.trim().toByteArray(Charsets.UTF_8)
            if (bytes.size > 20) bytes = bytes.copyOf(20)
            scanResponse = AdvertiseData.Builder()
                .setIncludeDeviceName(false)
                .setIncludeTxPowerLevel(false)
                .addManufacturerData(nameManufacturerId, bytes)
                .build()
        }

        val cb = object : AdvertiseCallback() {
            override fun onStartSuccess(settingsInEffect: AdvertiseSettings) {
                advertising = true
                result.success(true)
            }

            override fun onStartFailure(errorCode: Int) {
                advertising = false
                callback = null
                result.error("ADVERTISE_FAILED", describe(errorCode), errorCode)
            }
        }
        callback = cb

        try {
            if (scanResponse != null) {
                advertiser.startAdvertising(settings, data, scanResponse, cb)
            } else {
                advertiser.startAdvertising(settings, data, cb)
            }
        } catch (e: SecurityException) {
            callback = null
            result.error(
                "PERMISSION",
                "Bluetooth advertise permission was not granted.",
                null
            )
        } catch (e: Exception) {
            callback = null
            result.error("ADVERTISE_FAILED", e.message ?: "Unknown error", null)
        }
    }

    @SuppressLint("MissingPermission")
    fun stop() {
        val cb = callback
        if (cb != null) {
            try {
                adapter()?.bluetoothLeAdvertiser?.stopAdvertising(cb)
            } catch (e: Exception) {
                // Bluetooth may already be off or permission revoked.
            }
        }
        callback = null
        advertising = false
    }

    private fun describe(code: Int): String = when (code) {
        AdvertiseCallback.ADVERTISE_FAILED_DATA_TOO_LARGE -> "Advertisement data is too large."
        AdvertiseCallback.ADVERTISE_FAILED_TOO_MANY_ADVERTISERS ->
            "Too many Bluetooth advertisers are active. Close other apps and retry."
        AdvertiseCallback.ADVERTISE_FAILED_ALREADY_STARTED -> "Already advertising."
        AdvertiseCallback.ADVERTISE_FAILED_INTERNAL_ERROR -> "Internal Bluetooth error."
        AdvertiseCallback.ADVERTISE_FAILED_FEATURE_UNSUPPORTED ->
            "BLE advertising is not supported on this phone."
        else -> "Advertising failed (code $code)."
    }
}
