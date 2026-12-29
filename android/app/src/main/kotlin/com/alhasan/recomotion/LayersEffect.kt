package com.alhasan.recomotion

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.SurfaceTexture
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.Matrix
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import android.view.Surface
import androidx.annotation.OptIn
import androidx.media3.common.VideoFrameProcessingException
import androidx.media3.common.util.GlProgram
import androidx.media3.common.util.GlUtil
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BaseGlShaderProgram
import androidx.media3.effect.GlEffect
import java.util.concurrent.Semaphore
import java.util.concurrent.TimeUnit

/** A video or photo over the main video. Times are in seconds, places as in Dart's LayerItem. */
class Layer(
    val path: String,
    val image: Boolean,
    val at: Double,
    val length: Double,
    val sourceStart: Double,
    val speed: Double,
    val x: Float,
    val y: Float,
    val scale: Float,
    val rotation: Float,
    val opacity: Float,
    /** For OpenGL: 4 x 4, by columns. */
    val color: FloatArray,
)

/**
 * Draws the layers, the first one lowest. It fetches the picture for each moment by itself, so
 * the main video never waits in a queue for a layer, and the preview and the export look the same.
 */
@OptIn(UnstableApi::class)
class LayersEffect(private val layers: List<Layer>) : GlEffect {
    override fun toGlShaderProgram(context: Context, useHdr: Boolean) = LayersProgram(layers, useHdr)
}

@OptIn(UnstableApi::class)
class LayersProgram(private val layers: List<Layer>, useHdr: Boolean) :
    BaseGlShaderProgram(/* useHighPrecisionColorComponents= */ useHdr, /* texturePoolCapacity= */ 1) {

    private val copy = GlProgram(VERTEX, fragment(external = false))
    private val video by lazy { GlProgram(VERTEX, fragment(external = true)) }
    private val open = HashMap<Layer, LayerPicture>()
    private val broken = HashSet<Layer>()
    private var width = 1
    private var height = 1

    override fun configure(inputWidth: Int, inputHeight: Int): Size {
        width = inputWidth
        height = inputHeight
        return Size(inputWidth, inputHeight)
    }

    override fun drawFrame(inputTexId: Int, presentationTimeUs: Long) {
        try {
            GLES20.glDisable(GLES20.GL_BLEND)
            draw(copy, inputTexId, IDENTITY, IDENTITY, IDENTITY, 1f, null)
            val now = presentationTimeUs / 1_000_000.0
            // A decoder needs a moment to start, and a phone has only a few of them.
            for (layer in layers) {
                if (now < layer.at - OPEN_BEFORE || now > layer.at + layer.length + CLOSE_AFTER) open.remove(layer)?.release()
            }
            GLES20.glEnable(GLES20.GL_BLEND)
            GLES20.glBlendFuncSeparate(GLES20.GL_SRC_ALPHA, GLES20.GL_ONE_MINUS_SRC_ALPHA, GLES20.GL_ONE, GLES20.GL_ONE_MINUS_SRC_ALPHA)
            for (layer in layers) {
                if (now < layer.at - OPEN_BEFORE || now >= layer.at + layer.length || layer in broken) continue
                try {
                    val picture = open.getOrPut(layer) { if (layer.image) LayerPhoto(layer.path) else LayerVideo(layer.path) }
                    if (now >= layer.at && picture.show(layer.sourceStart + (now - layer.at) * layer.speed)) paint(layer, picture)
                } catch (e: Exception) {
                    // The rest of the video is still worth seeing.
                    Log.e("LayersEffect", "A layer cannot be shown", e)
                    broken.add(layer)
                    open.remove(layer)?.release()
                }
            }
            GLES20.glDisable(GLES20.GL_BLEND)
            GlUtil.checkGlError()
        } catch (e: GlUtil.GlException) {
            throw VideoFrameProcessingException(e, presentationTimeUs)
        }
    }

    private fun paint(layer: Layer, picture: LayerPicture) {
        val frame = width.toFloat() / height
        // Fitted into the frame, then measured in frame heights so that turning does not skew it.
        val halfHeight = (if (picture.aspect > frame) frame / picture.aspect else 1f) * layer.scale
        val halfWidth = halfHeight * picture.aspect
        val place = IDENTITY.copyOf()
        Matrix.translateM(place, 0, layer.x * 2 - 1, 1 - layer.y * 2, 0f)
        Matrix.scaleM(place, 0, 1 / frame, 1f, 1f)
        Matrix.rotateM(place, 0, -layer.rotation, 0f, 0f, 1f)
        Matrix.scaleM(place, 0, halfWidth, halfHeight, 1f)
        val pixels = floatArrayOf(halfWidth * height, halfHeight * height)
        draw(if (layer.image) copy else video, picture.texture, place, picture.matrix, layer.color, layer.opacity, pixels)
    }

    private fun draw(
        program: GlProgram, texture: Int, place: FloatArray, picture: FloatArray, color: FloatArray, opacity: Float, pixels: FloatArray?,
    ) {
        program.use()
        program.setBufferAttribute("aCorner", CORNERS, GlUtil.HOMOGENEOUS_COORDINATE_VECTOR_SIZE)
        program.setFloatsUniform("uPlace", place)
        program.setFloatsUniform("uPicture", picture)
        program.setFloatsUniform("uColor", color)
        program.setFloatUniform("uOpacity", opacity)
        // Very large for the main video, whose edges stay hard.
        program.setFloatsUniform("uPixels", pixels ?: floatArrayOf(1e6f, 1e6f))
        program.setSamplerTexIdUniform("uTexture", texture, /* texUnitIndex= */ 0)
        program.bindAttributesAndUniforms()
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
    }

    override fun release() {
        super.release()
        open.values.forEach { it.release() }
        open.clear()
        try {
            copy.delete()
            video.delete()
        } catch (e: GlUtil.GlException) {
            throw VideoFrameProcessingException(e)
        }
    }

    private companion object {
        const val OPEN_BEFORE = 0.5
        const val CLOSE_AFTER = 1.0
        val IDENTITY = GlUtil.create4x4IdentityMatrix()
        val CORNERS = floatArrayOf(-1f, -1f, 0f, 1f, 1f, -1f, 0f, 1f, -1f, 1f, 0f, 1f, 1f, 1f, 0f, 1f)

        const val VERTEX = """
            attribute vec4 aCorner;
            uniform mat4 uPlace;
            uniform mat4 uPicture;
            varying vec2 vPicture;
            varying vec2 vCorner;
            void main() {
              gl_Position = uPlace * aCorner;
              vCorner = aCorner.xy;
              vPicture = (uPicture * vec4(aCorner.xy * 0.5 + 0.5, 0.0, 1.0)).xy;
            }"""

        /** Android's photos have their colours multiplied by the alpha; uColor wants them plain. */
        fun fragment(external: Boolean) = (if (external) "#extension GL_OES_EGL_image_external : require\n" else "") + """
            precision highp float;
            uniform ${if (external) "samplerExternalOES" else "sampler2D"} uTexture;
            uniform mat4 uColor;
            uniform float uOpacity;
            uniform vec2 uPixels;
            varying vec2 vPicture;
            varying vec2 vCorner;
            void main() {
              vec4 c = texture2D(uTexture, vPicture);
              vec3 plain = c.a > 0.0 ? c.rgb / c.a : c.rgb;
              vec2 inside = clamp((1.0 - abs(vCorner)) * uPixels * 0.5 + 0.5, 0.0, 1.0);
              gl_FragColor = vec4(clamp((uColor * vec4(plain, 1.0)).rgb, 0.0, 1.0), c.a * uOpacity * inside.x * inside.y);
            }"""
    }
}

/** What a layer shows, in a texture of the current OpenGL context. */
private interface LayerPicture {
    val texture: Int
    val aspect: Float

    /** From 0..1 across the picture, y up, to its place in the texture. */
    val matrix: FloatArray

    /** Puts the picture of this second of the file into the texture. False when there is none. */
    fun show(second: Double): Boolean
    fun release()
}

@OptIn(UnstableApi::class)
private class LayerPhoto(path: String) : LayerPicture {
    override val texture: Int
    override val aspect: Float
    override val matrix = GlUtil.create4x4IdentityMatrix().also {
        Matrix.translateM(it, 0, 0f, 1f, 0f)
        Matrix.scaleM(it, 0, 1f, -1f, 1f)
    }

    init {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, options)
        options.inJustDecodeBounds = false
        options.inSampleSize = 1
        while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > 4096) options.inSampleSize *= 2
        val bitmap = checkNotNull(BitmapFactory.decodeFile(path, options)) { "Cannot read $path" }
        aspect = bitmap.width.toFloat() / bitmap.height
        texture = GlUtil.createTexture(bitmap)
        bitmap.recycle()
    }

    override fun show(second: Double) = true

    override fun release() = GlUtil.deleteTexture(texture)
}

/** Decodes a video on demand: the newest frame that is not after the wanted moment. */
@OptIn(UnstableApi::class)
private class LayerVideo(path: String) : LayerPicture {
    override val texture = GlUtil.createExternalTexture()
    override val matrix = FloatArray(16)
    override var aspect = 1f
        private set

    private val extractor = MediaExtractor()
    private val thread = HandlerThread("LayerVideo").also { it.start() }
    private val arrived = Semaphore(0)
    private val surfaceTexture = SurfaceTexture(texture)
    private val surface = Surface(surfaceTexture)
    private var codec: MediaCodec? = null
    private val info = MediaCodec.BufferInfo()

    /** The next decoded frame, not shown yet because its time has not come. */
    private var waiting: Int? = null
    private var waitingUs = 0L
    private var shownUs = NOTHING
    private var inputEnded = false
    private var outputEnded = false

    /** Nothing was given to the decoder since it started or was emptied. */
    private var untouched = true

    /** The decoder has given something back, so it keeps its settings when it is emptied. */
    private var answered = false

    /** The settings of the video, and which of them still have to be given again. */
    private val settings = mutableListOf<ByteArray>()
    private val settingsToSend = ArrayDeque<ByteArray>()

    init {
        try {
            surfaceTexture.setOnFrameAvailableListener({ arrived.release() }, Handler(thread.looper))
            extractor.setDataSource(path)
            val track = (0 until extractor.trackCount).first {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true
            }
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            val turned = format.containsKey(MediaFormat.KEY_ROTATION) && format.getInteger(MediaFormat.KEY_ROTATION) % 180 != 0
            for (key in listOf("csd-0", "csd-1", "csd-2")) {
                val bytes = format.getByteBuffer(key)?.duplicate() ?: continue
                settings.add(ByteArray(bytes.remaining()).also { bytes.get(it) })
            }
            val ratio = format.getInteger(MediaFormat.KEY_WIDTH).toFloat() / format.getInteger(MediaFormat.KEY_HEIGHT)
            aspect = if (turned) 1 / ratio else ratio
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                format.setInteger(MediaFormat.KEY_COLOR_TRANSFER_REQUEST, MediaFormat.COLOR_TRANSFER_SDR_VIDEO)
            }
            codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!).also {
                it.configure(format, surface, null, 0)
                it.start()
            }
        } catch (e: Exception) {
            release()
            throw e
        }
    }

    override fun show(second: Double): Boolean {
        val codec = codec ?: return false
        val wantedUs = (second * 1_000_000).toLong()
        if (wantedUs < shownUs || shownUs == NOTHING || wantedUs > shownUs + JUMP_US) jump(codec, wantedUs)

        var best: Int? = null
        var bestUs = 0L
        val giveUp = System.nanoTime() + TimeUnit.SECONDS.toNanos(3)
        while (System.nanoTime() < giveUp) {
            val next = waiting ?: decode(codec) ?: if (outputEnded) break else continue
            // Half a millisecond for rounding.
            if (waitingUs > wantedUs + 500 && (best != null || shownUs != NOTHING)) break
            best?.let { codec.releaseOutputBuffer(it, false) }
            best = next
            bestUs = waitingUs
            waiting = null
            if (bestUs > wantedUs) break
        }
        if (best == null && shownUs == NOTHING) Log.w("LayersEffect", "No picture of a layer at $second")
        if (best != null) {
            arrived.drainPermits()
            codec.releaseOutputBuffer(best, true)
            if (arrived.tryAcquire(1, TimeUnit.SECONDS)) {
                surfaceTexture.updateTexImage()
                surfaceTexture.getTransformMatrix(matrix)
                shownUs = bestUs
            }
        }
        return shownUs != NOTHING
    }

    private fun jump(codec: MediaCodec, wantedUs: Long) {
        extractor.seekTo(wantedUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        // Emptying a decoder before its first answer makes it forget the settings of the video.
        if (!untouched) {
            codec.flush()
            if (!answered) {
                settingsToSend.clear()
                settingsToSend.addAll(settings)
            }
        }
        untouched = true
        waiting = null
        shownUs = NOTHING
        inputEnded = false
        outputEnded = false
    }

    /** Feeds the decoder and returns the next frame, or null if there is none yet. */
    private fun decode(codec: MediaCodec): Int? {
        while (!inputEnded) {
            val index = codec.dequeueInputBuffer(0)
            if (index < 0) break
            untouched = false
            val setting = settingsToSend.removeFirstOrNull()
            if (setting != null) {
                codec.getInputBuffer(index)!!.put(setting)
                codec.queueInputBuffer(index, 0, setting.size, 0, MediaCodec.BUFFER_FLAG_CODEC_CONFIG)
                continue
            }
            val size = extractor.readSampleData(codec.getInputBuffer(index)!!, 0)
            if (size < 0) {
                codec.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                inputEnded = true
            } else {
                codec.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                extractor.advance()
            }
        }
        val index = codec.dequeueOutputBuffer(info, 5_000)
        if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED || index >= 0) answered = true
        if (index < 0) return null
        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputEnded = true
        if (info.size == 0) {
            codec.releaseOutputBuffer(index, false)
            return null
        }
        waiting = index
        waitingUs = info.presentationTimeUs
        return index
    }

    override fun release() {
        try {
            codec?.release()
        } finally {
            codec = null
            extractor.release()
            surface.release()
            surfaceTexture.release()
            thread.quitSafely()
            GlUtil.deleteTexture(texture)
        }
    }

    private companion object {
        const val NOTHING = -1L
        const val JUMP_US = 1_500_000L
    }
}
