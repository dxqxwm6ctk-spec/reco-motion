package com.alhasan.recomotion

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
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
import java.io.File
import java.io.IOException
import java.util.concurrent.ConcurrentHashMap

/**
 * Turns what Dart's RenderSpec describes into one composition: clips, layers, sound, filters,
 * transitions and text images. The exporter and the preview both use it, so they look the same.
 */
@OptIn(UnstableApi::class)
class VideoComposer(private val spec: Map<String, Any>, private val preview: Boolean) {
    private val width = spec["width"] as Int
    private val height = spec["height"] as Int

    fun compose(): Composition {
        val fill = spec["fill"] == true
        val layout = if (fill) Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP else Presentation.LAYOUT_SCALE_TO_FIT
        val transitions = list("transitions")
        val overlays = list("overlays")

        // Declaring both track types fills in silence for clips that have no sound.
        val main = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO, C.TRACK_TYPE_VIDEO))
        var startUs = 0L
        for (clip in list("clips")) {
            val effects = listOf(Presentation.createForWidthAndHeight(width, height, layout)) + color(clip)
            main.addItem(clipItem(clip, effects, startUs))
            startUs += lengthUs(clip)
        }

        // The pictures of the layers are drawn by LayersEffect; here is only their sound.
        val sequences = mutableListOf(main.build())
        list("layers").filter { it["image"] != true && seconds(it, "volume") > 0 && hasSound(it["path"] as String) }.mapTo(sequences) { layerSound(it) }
        list("audio").mapTo(sequences) { audioSequence(it) }

        val builder = Composition.Builder(sequences)
        // The preview player does this by itself.
        if (!preview) builder.setHdrMode(Composition.HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL)

        // These use the time of the whole video, so they cannot be put on the clips.
        val effects = mutableListOf<Effect>()
        val layers = list("layers").map(::layer)
        if (layers.isNotEmpty()) effects.add(LayersEffect(layers))
        if (transitions.isNotEmpty()) {
            effects.add(transitionZoom(transitions))
            effects.add(transitionColor(transitions))
        }
        if (overlays.isNotEmpty()) effects.add(OverlayEffect(listOf(TimedOverlay(overlays, width, height))))
        if (effects.isNotEmpty()) builder.setEffects(Effects(emptyList(), effects))
        return builder.build()
    }

    /** A sequence of only sound fails when the file has none. */
    private fun hasSound(path: String): Boolean = soundOf.getOrPut(path) {
        val file = MediaExtractor()
        try {
            file.setDataSource(path)
            (0 until file.trackCount).any { file.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true }
        } catch (_: IOException) {
            false
        } finally {
            file.release()
        }
    }

    private fun layerSound(layer: Map<String, Any>): EditedMediaItemSequence {
        val sequence = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO))
        val gapUs = (seconds(layer, "at") * 1_000_000).toLong()
        if (gapUs > 0) sequence.addGap(gapUs)
        return sequence.addItem(clipItem(layer, emptyList(), gapUs, soundOnly = true)).build()
    }

    private fun layer(item: Map<String, Any>): Layer {
        val speed = seconds(item, "speed")
        return Layer(
            path = item["path"] as String,
            image = item["image"] == true,
            at = seconds(item, "at"),
            length = (seconds(item, "end") - seconds(item, "start")) / speed,
            sourceStart = seconds(item, "start"),
            speed = speed,
            x = seconds(item, "x").toFloat(),
            y = seconds(item, "y").toFloat(),
            scale = seconds(item, "scale").toFloat(),
            rotation = seconds(item, "rotation").toFloat(),
            opacity = seconds(item, "opacity").toFloat(),
            color = matrix(item) ?: colorMatrix(listOf(1f, 0f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 0f, 1f, 0f)),
        )
    }

    private fun matrix(clip: Map<String, Any>): FloatArray? =
        (clip["matrix"] as? List<*>)?.let { rows -> colorMatrix(rows.map { (it as Number).toFloat() }) }

    private fun color(clip: Map<String, Any>): List<Effect> =
        listOfNotNull(matrix(clip)?.let { m -> RgbMatrix { _, _ -> m } })

    private fun audioSequence(item: Map<String, Any>): EditedMediaItemSequence {
        val sequence = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO))
        val gapUs = (seconds(item, "start") * 1_000_000).toLong()
        if (gapUs > 0) sequence.addGap(gapUs)
        val from = seconds(item, "from")
        return sequence.addItem(
            EditedMediaItem.Builder(media(item, from, from + seconds(item, "duration")))
                .setDurationUs(fileUs(item, from + seconds(item, "duration")))
                .setRemoveVideo(true)
                .setEffects(Effects(volume(item), emptyList()))
                .build(),
        ).build()
    }

    @Suppress("UNCHECKED_CAST")
    private fun list(key: String) = spec[key] as? List<Map<String, Any>> ?: emptyList()

    /** Time on the timeline. */
    private fun lengthUs(clip: Map<String, Any>) =
        ((seconds(clip, "end") - seconds(clip, "start")) / seconds(clip, "speed") * 1_000_000).toLong()

    /** Length of the whole file. The preview player asks for it. */
    private fun fileUs(item: Map<String, Any>, end: Double) =
        (maxOf((item["length"] as? Number)?.toDouble() ?: end, end) * 1_000_000).toLong()

    /** [startUs] is where the clip starts in the finished video. */
    private fun clipItem(clip: Map<String, Any>, effects: List<Effect>, startUs: Long, soundOnly: Boolean = false): EditedMediaItem {
        val start = seconds(clip, "start")
        val end = seconds(clip, "end")
        if (clip["image"] == true) {
            val photo = MediaItem.Builder()
                .setUri(Uri.fromFile(File(clip["path"] as String)))
                .setImageDurationMs(((end - start) * 1000).toLong())
                .build()
            return EditedMediaItem.Builder(photo).setFrameRate(30).setDurationUs(((end - start) * 1_000_000).toLong()).setEffects(Effects(emptyList(), effects)).build()
        }
        val item = EditedMediaItem.Builder(media(clip, start, end)).setDurationUs(fileUs(clip, end)).setRemoveVideo(soundOnly)
        val speed = seconds(clip, "speed").toFloat()
        if (speed == 1f) return item.setEffects(Effects(volume(clip), effects)).build()

        val provider = object : SpeedProvider {
            override fun getSpeed(timeUs: Long) = speed
            override fun getNextSpeedChangeTimeUs(timeUs: Long) = C.TIME_UNSET
        }
        // The preview player only knows setSpeed().
        if (preview) return item.setSpeed(provider).setEffects(Effects(volume(clip), effects)).build()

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

    private companion object {
        /** Files in the app's folder never change, so each one is opened once. */
        val soundOf = ConcurrentHashMap<String, Boolean>()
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
