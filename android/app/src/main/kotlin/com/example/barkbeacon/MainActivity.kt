package com.example.barkbeacon

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.content.Context
import android.os.Build
import android.os.ParcelUuid
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Member 4 - Bluetooth & Proximity Detection.
 *
 * Exposes a tiny native BLE *advertiser* to Dart so that a second Android
 * phone can behave as a BarkBeacon "pet tag" (a real, physical BLE
 * transmitter) while the first phone scans for it.
 *
 * Advertisement layout (legacy, non-connectable, fits in 31 bytes):
 *   - Advertising packet : flags + 128-bit service UUID (carries the tag id)
 *   - Scan response      : manufacturer data (company 0xFFFF) = pet name (UTF-8, max 20 bytes)
 */
class MainActivity : FlutterActivity() {

    private val channelName = "barkbeacon/ble_advertiser"
    private var activeCallback: AdvertiseCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSupported" -> result.success(isSupported())
                    "isAdvertising" -> result.success(activeCallback != null)
                    "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                    "start" -> start(
                        call.argument<String>("serviceUuid"),
                        call.argument<String>("petName") ?: "",
                        result
                    )
                    "stop" -> {
                        stopAdvertising()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun adapter(): BluetoothAdapter? {
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }

    private fun isSupported(): Boolean {
        val bt = adapter() ?: return false
        return bt.isMultipleAdvertisementSupported
    }

    private fun start(serviceUuid: String?, petName: String, result: MethodChannel.Result) {
        if (serviceUuid == null) {
            result.error("ARGUMENT", "serviceUuid is missing", null)
            return
        }

        val bt = adapter()
        if (bt == null) {
            result.error("UNSUPPORTED", "This phone has no Bluetooth adapter", null)
            return
        }
        if (!bt.isEnabled) {
            result.error("BLUETOOTH_OFF", "Bluetooth is turned off", null)
            return
        }

        try {
            stopAdvertising()
            begin(bt, serviceUuid, petName, true, result)
        } catch (e: SecurityException) {
            result.error("PERMISSION", "Bluetooth advertise permission not granted", null)
        } catch (e: Exception) {
            result.error("FAILED", e.message ?: "Could not start advertising", null)
        }
    }

    @SuppressLint("MissingPermission") // permission is requested from Dart before start()
    private fun begin(
        bt: BluetoothAdapter,
        serviceUuid: String,
        petName: String,
        withScanResponse: Boolean,
        result: MethodChannel.Result
    ) {
        val advertiser = bt.bluetoothLeAdvertiser
        if (advertiser == null) {
            result.error("UNSUPPORTED", "BLE advertising is not supported on this phone", null)
            return
        }

        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .setConnectable(false)
            .setTimeout(0)
            .build()

        val data = AdvertiseData.Builder()
            .setIncludeDeviceName(false)
            .setIncludeTxPowerLevel(false)
            .addServiceUuid(ParcelUuid.fromString(serviceUuid))
            .build()

        val scanResponse: AdvertiseData? =
            if (withScanResponse && petName.isNotEmpty()) {
                val bytes = petName.toByteArray(Charsets.UTF_8)
                val limited = if (bytes.size > 20) bytes.copyOf(20) else bytes
                AdvertiseData.Builder()
                    .setIncludeDeviceName(false)
                    .addManufacturerData(0xFFFF, limited)
                    .build()
            } else {
                null
            }

        val callback = object : AdvertiseCallback() {
            override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) {
                activeCallback = this
                result.success(true)
            }

            override fun onStartFailure(errorCode: Int) {
                activeCallback = null
                if (scanResponse != null && errorCode != ADVERTISE_FAILED_ALREADY_STARTED) {
                    // Some chipsets reject a scan response: retry with the tag id only.
                    try {
                        begin(bt, serviceUuid, petName, false, result)
                    } catch (e: Exception) {
                        result.error("FAILED", "Advertising failed (code $errorCode)", null)
                    }
                } else {
                    result.error("FAILED", "Advertising failed (code $errorCode)", null)
                }
            }
        }

        if (scanResponse != null) {
            advertiser.startAdvertising(settings, data, scanResponse, callback)
        } else {
            advertiser.startAdvertising(settings, data, callback)
        }
    }

    @SuppressLint("MissingPermission")
    private fun stopAdvertising() {
        val callback = activeCallback ?: return
        try {
            adapter()?.bluetoothLeAdvertiser?.stopAdvertising(callback)
        } catch (_: Exception) {
            // Bluetooth may already be switched off; nothing else to clean up.
        }
        activeCallback = null
    }

    override fun onDestroy() {
        stopAdvertising()
        super.onDestroy()
    }
}
