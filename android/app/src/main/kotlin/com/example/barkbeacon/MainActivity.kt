package com.example.barkbeacon

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Registers BarkBeacon's two native bridges:
 *  - "barkbeacon/tag"      : BLE advertising, so a phone can act as a pet tag.
 *  - "barkbeacon/heading"  : compass heading (+ stream) for the Radar screen.
 */
class MainActivity : FlutterActivity() {

    private var tagAdvertiser: TagAdvertiser? = null
    private var headingSensor: HeadingSensor? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val messenger = flutterEngine.dartExecutor.binaryMessenger

        val advertiser = TagAdvertiser(applicationContext)
        tagAdvertiser = advertiser
        MethodChannel(messenger, "barkbeacon/tag")
            .setMethodCallHandler(advertiser)

        val heading = HeadingSensor(applicationContext)
        headingSensor = heading
        MethodChannel(messenger, "barkbeacon/heading")
            .setMethodCallHandler(heading)
        EventChannel(messenger, "barkbeacon/heading_stream")
            .setStreamHandler(heading)
    }

    override fun onDestroy() {
        tagAdvertiser?.stop()
        headingSensor?.shutdown()
        super.onDestroy()
    }
}
