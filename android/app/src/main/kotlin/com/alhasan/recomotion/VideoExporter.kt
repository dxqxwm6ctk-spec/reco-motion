package com.alhasan.recomotion

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.view.WindowManager
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.ChannelMixingAudioProcessor
import androidx.media3.common.audio.ChannelMixingMatrix
import androidx.media3.common.audio.SpeedChangingAudioProcessor
import androidx.media3.common.audio.SpeedProvider
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.MatrixTransformation
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.RgbMatrix
import androidx.media3.effect.TimestampAdjustment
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

        val transitions = call.argument<List<Map<String, Any>>>("transitions") ?: emptyList()
        val layout = if (call.argument<Boolean>("fill") == true) {
            Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP
        } else {
            Presentation.LAYOUT_SCALE_TO_FIT
        }

        // Declaring both track types fills in silence for clips that have no sound.
        val video = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO, C.TRACK_TYPE_VIDEO))
        var startUs = 0L
        for (clip in clips) {
            val effects = mutableListOf<Effect>(Presentation.createForWidthAndHeight(width, height, layout))
            (clip["matrix"] as? List<*>)?.let { rows ->
                val matrix = colorMatrix(rows.map { (it as Number).toFloat() })
                effects.add(RgbMatrix { _, _ -> matrix })
            }
            video.addItem(clipItem(clip, effects, startUs))
            startUs += ((seconds(clip, "end") - seconds(clip, "start")) / seconds(clip, "speed") * 1_000_000).toLong()
        }

        val sequences = mutableListOf(video.build())
        for (item in audio) {
            val sequence = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO))
            val gapUs = (seconds(item, "start") * 1_000_000).toLong()
            if (gapUs > 0) sequence.addGap(gapUs)
            sequence.addItem(
                EditedMediaItem.Builder(media(item, seconds(item, "from"), seconds(item, "from") + seconds(item, "duration")))
                    .setRemoveVideo(true)
                    .setEffects(Effects(volume(item), emptyList()))
                    .build(),
            )
            sequences.add(sequence.build())
        }

        val builder = Composition.Builder(sequences)
            .setHdrMode(Composition.HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL)
        // These use the time of the whole video, so they cannot be put on the clips.
        val effects = mutableListOf<Effect>()
        if (transitions.isNotEmpty()) {
            effects.add(transitionZoom(transitions))
            effects.add(transitionColor(transitions))
        }
        if (overlays.isNotEmpty()) effects.add(OverlayEffect(listOf(TimedOverlay(overlays, width, height))))
        if (effects.isNotEmpty()) builder.setEffects(Effects(emptyList(), effects))
        return builder.build()
    }

    /** [startUs] is where the clip starts in the finished video. */
    private fun clipItem(clip: Map<String, Any>, effects: List<Effect>, startUs: Long): EditedMediaItem {
        val start = seconds(clip, "start")
        val end = seconds(clip, "end")
        if (clip["image"] == true) {
            val photo = MediaItem.Builder()
                .setUri(Uri.fromFile(File(clip["path"] as String)))
                .setImageDurationMs(((end - start) * 1000).toLong())
                .build()
            return EditedMediaItem.Builder(photo).setFrameRate(30).setEffects(Effects(emptyList(), effects)).build()
        }
        val item = EditedMediaItem.Builder(media(clip, start, end))
        val speed = seconds(clip, "speed").toFloat()
        if (speed == 1f) return item.setEffects(Effects(volume(clip), effects)).build()

        val provider = object : SpeedProvider {
            override fun getSpeed(timeUs: Long) = speed
            override fun getNextSpeedChangeTimeUs(timeUs: Long) = C.TIME_UNSET
        }
        // Not setSpeed(): it divides the time since the start of the whole video, which moves
        // every clip but the first to the wrong place. Sound is counted from the clip's start.
        val pictures = TimestampAdjustment({ timeUs, done ->
            done.onTimestamp(startUs + ((timeUs - startUs) / speed.toDouble()).toLong())
        }, provider)
        return item
            .setEffects(Effects(listOf(SpeedChangingAudioProcessor(provider)) + volume(clip), listOf(pictures) + effects))
            .build()
    }

    /** Nothing at full volume, so ordinary sound is left untouched. */
    private fun volume(item: Map<String, Any>): List<AudioProcessor> {
        val volume = seconds(item, "volume").toFloat()
        if (volume == 1f) return emptyList()
        val mixer = ChannelMixingAudioProcessor()
        for (channels in 1..2) {
            mixer.putChannelMixingMatrix(ChannelMixingMatrix.createForConstantGain(channels, channels).scaleBy(volume))
        }
        return listOf(mixer)
    }

    /** From rows of red, green, blue and offset to the column order OpenGL wants. */
    private fun colorMatrix(rows: List<Float>) = FloatArray(16).also { m ->
        for (row in 0..2) for (column in 0..3) m[column * 4 + row] = rows[row * 4 + column]
        m[15] = 1f
    }

    /** The transition at [timeUs] and its strength from 0 to 1. Same as TransitionSpan in Dart. */
    private fun transitionAt(transitions: List<Map<String, Any>>, timeUs: Long): Pair<String, Float> {
        val t = timeUs / 1_000_000.0
        for (item in transitions) {
            val start = seconds(item, "start")
            val cut = seconds(item, "cut")
            val end = seconds(item, "end")
            if (t <= start || t >= end) continue
            val amount = if (t < cut) (t - start) / (cut - start) else (end - t) / (end - cut)
            return (item["kind"] as String) to amount.toFloat()
        }
        return "none" to 0f
    }

    private fun transitionZoom(transitions: List<Map<String, Any>>) = MatrixTransformation { timeUs ->
        val (kind, amount) = transitionAt(transitions, timeUs)
        val scale = if (kind == "zoom") 1 + 0.5f * amount * amount else 1f
        Matrix().apply { setScale(scale, scale) }
    }

    private fun transitionColor(transitions: List<Map<String, Any>>) = RgbMatrix { timeUs, _ ->
        val (kind, amount) = transitionAt(transitions, timeUs)
        val keep = if (kind == "fade" || kind == "flash") 1 - amount else 1f
        val white = if (kind == "flash") amount else 0f
        colorMatrix(listOf(keep, 0f, 0f, white, 0f, keep, 0f, white, 0f, 0f, keep, white))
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
