package com.alhasan.recomotion

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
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
class VideoExporter(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, "recomotion/export").also { it.setMethodCallHandler(this) }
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

    private fun finish(reply: (MethodChannel.Result) -> Unit) {
        transformer = null
        pending?.let(reply)
        pending = null
    }

    private fun start(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "An export is already running", null)
            return
        }
        pending = result
        try {
            val output = File(call.argument<String>("output")!!)
            val composition = compose(call)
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

    private fun compose(call: MethodCall): Composition {
        val width = call.argument<Int>("width")!!
        val height = call.argument<Int>("height")!!
        val clips = call.argument<List<Map<String, Any>>>("clips")!!
        val audio = call.argument<List<Map<String, Any>>>("audio")!!
        val overlays = call.argument<List<Map<String, Any>>>("overlays")!!

        // Declaring both track types fills in silence for clips that have no sound.
        val video = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO, C.TRACK_TYPE_VIDEO))
        for (clip in clips) {
            val fit = Presentation.createForWidthAndHeight(width, height, Presentation.LAYOUT_SCALE_TO_FIT)
            video.addItem(
                EditedMediaItem.Builder(media(clip, seconds(clip, "start"), seconds(clip, "end")))
                    .setEffects(Effects(emptyList(), listOf(fit)))
                    .build(),
            )
        }

        val sequences = mutableListOf(video.build())
        for (item in audio) {
            val sequence = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO))
            val gapUs = (seconds(item, "start") * 1_000_000).toLong()
            if (gapUs > 0) sequence.addGap(gapUs)
            sequence.addItem(
                EditedMediaItem.Builder(media(item, 0.0, seconds(item, "duration"))).setRemoveVideo(true).build(),
            )
            sequences.add(sequence.build())
        }

        val builder = Composition.Builder(sequences)
            .setHdrMode(Composition.HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL)
        if (overlays.isNotEmpty()) {
            val text = TimedOverlay(overlays, width, height)
            builder.setEffects(Effects(emptyList(), listOf(OverlayEffect(listOf(text)))))
        }
        return builder.build()
    }

    private fun seconds(map: Map<String, Any>, key: String) = (map[key] as Number).toDouble()

    private fun media(map: Map<String, Any>, start: Double, end: Double): MediaItem =
        MediaItem.Builder()
            .setUri(Uri.fromFile(File(map["path"] as String)))
            .setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder()
                    .setStartPositionMs((start * 1000).toLong())
                    .setEndPositionMs((end * 1000).toLong())
                    .build(),
            )
            .build()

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

/** Shows the right full-frame text image for each moment of the video. */
@OptIn(UnstableApi::class)
private class TimedOverlay(
    private val spans: List<Map<String, Any>>,
    width: Int,
    height: Int,
) : BitmapOverlay() {
    private val empty = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    private var loadedIndex = -1
    private var loaded: Bitmap = empty

    override fun getBitmap(presentationTimeUs: Long): Bitmap {
        val t = presentationTimeUs / 1_000_000.0
        val index = spans.indexOfFirst {
            t >= (it["start"] as Number).toDouble() && t < (it["end"] as Number).toDouble()
        }
        if (index != loadedIndex) {
            loaded = if (index < 0) empty else BitmapFactory.decodeFile(spans[index]["path"] as String) ?: empty
            loadedIndex = index
        }
        return loaded
    }
}
