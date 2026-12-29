package com.alhasan.recomotion

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.view.WindowManager
import androidx.annotation.OptIn
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.transformer.Composition
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/** Joins clips, mixes audio, draws text images on top and saves the MP4 to the gallery. */
@OptIn(UnstableApi::class)
class VideoExporter(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, "recomotion/export").also { it.setMethodCallHandler(this) }
    private val context: Context = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private var transformer: Transformer? = null
    private var pending: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "export" -> start(call, result)
            "progress" -> {
                val holder = ProgressHolder()
                val state = transformer?.getProgress(holder)
                result.success(if (state == Transformer.PROGRESS_STATE_AVAILABLE) holder.progress / 100.0 else null)
            }
            "cancel" -> {
                transformer?.cancel()
                finish { it.error("cancelled", null, null) }
                result.success(null)
            }
            "keepAwake" -> {
                if (pending == null) keepAwake(call.arguments == true)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Stops any running export when the activity goes away. */
    fun dispose() {
        transformer?.cancel()
        transformer = null
        pending = null
        channel.setMethodCallHandler(null)
    }

    /** The screen stays on, because the phone stops the export when it sleeps. */
    private fun keepAwake(on: Boolean) {
        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (on) activity.window.addFlags(flag) else activity.window.clearFlags(flag)
    }

    private fun finish(reply: (MethodChannel.Result) -> Unit) {
        transformer = null
        keepAwake(false)
        pending?.let(reply)
        pending = null
    }

    private fun start(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "An export is already running", null)
            return
        }
        pending = result
        keepAwake(true)
        try {
            val output = File(call.argument<String>("output")!!)
            val composition = VideoComposer(call.arguments()!!, preview = false).compose()
            transformer = Transformer.Builder(context)
                .setVideoMimeType(MimeTypes.VIDEO_H264)
                .setAudioMimeType(MimeTypes.AUDIO_AAC)
                .setPortraitEncodingEnabled(true)
                .addListener(object : Transformer.Listener {
                    override fun onCompleted(composition: Composition, exportResult: ExportResult) = save(output)

                    override fun onError(
                        composition: Composition,
                        exportResult: ExportResult,
                        exportException: ExportException,
                    ) = finish {
                        it.error("failed", "${exportException.errorCodeName}: ${exportException.cause}", null)
                    }
                })
                .build()
                .also { it.start(composition, output.path) }
        } catch (e: Exception) {
            finish { it.error("failed", e.toString(), null) }
        }
    }

    /** Copies the finished file to Movies/RECO MOTION. */
    private fun save(file: File) {
        transformer = null
        thread {
            val error = try {
                val resolver = context.contentResolver
                val values = ContentValues().apply {
                    put(MediaStore.Video.Media.DISPLAY_NAME, file.name)
                    put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                    put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/RECO MOTION")
                    put(MediaStore.Video.Media.IS_PENDING, 1)
                }
                val collection = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                val uri = checkNotNull(resolver.insert(collection, values)) { "Gallery refused the video" }
                try {
                    checkNotNull(resolver.openOutputStream(uri)).use { out -> file.inputStream().use { it.copyTo(out) } }
                    values.clear()
                    values.put(MediaStore.Video.Media.IS_PENDING, 0)
                    resolver.update(uri, values, null, null)
                } catch (e: Exception) {
                    resolver.delete(uri, null, null)
                    throw e
                }
                null
            } catch (e: Exception) {
                e
            }
            main.post {
                finish { if (error == null) it.success(null) else it.error("save_failed", error.toString(), null) }
            }
        }
    }
}
