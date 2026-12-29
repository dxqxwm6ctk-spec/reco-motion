package com.alhasan.recomotion

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var exporter: VideoExporter? = null
    private var preview: PreviewPlayer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        exporter = VideoExporter(this, flutterEngine.dartExecutor.binaryMessenger)
        preview = PreviewPlayer(applicationContext, flutterEngine.dartExecutor.binaryMessenger, flutterEngine.renderer)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        exporter?.dispose()
        exporter = null
        preview?.dispose()
        preview = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
