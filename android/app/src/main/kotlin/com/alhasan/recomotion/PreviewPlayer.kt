package com.alhasan.recomotion

import android.content.Context
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.os.Handler
import android.os.Looper
import android.view.Surface
import androidx.annotation.OptIn
import androidx.media3.common.util.ExperimentalApi
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.transformer.CompositionPlayer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import kotlin.concurrent.thread

/** Plays the project in the editor with the same VideoComposer the exporter uses. */
@OptIn(UnstableApi::class, ExperimentalApi::class)
class PreviewPlayer(
    private val context: Context,
    messenger: BinaryMessenger,
    private val textures: TextureRegistry,
) : MethodChannel.MethodCallHandler, Player.Listener, TextureRegistry.SurfaceProducer.Callback {

    private val channel = MethodChannel(messenger, "recomotion/player").also { it.setMethodCallHandler(this) }
    private val main = Handler(Looper.getMainLooper())
    private var player: CompositionPlayer? = null
    private var output: TextureRegistry.SurfaceProducer? = null
    private var surface: Surface? = null
    private var loaded = false

    /** The newest place asked for while the player was still busy with an older one. */
    private var nextSeek: Long? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open" -> {
                close()
                val producer = textures.createSurfaceProducer()
                producer.setCallback(this)
                output = producer
                result.success(producer.id())
            }
            "load" -> try {
                load(call.argument<Map<String, Any>>("spec")!!, milliseconds(call.argument("at")))
                result.success(null)
            } catch (e: Exception) {
                result.error("failed", e.toString(), null)
            }
            "play" -> {
                nextSeek = null
                player?.isScrubbingModeEnabled = false
                player?.volume = if (call.argument<Boolean>("muted") == true) 0f else 1f
                player?.play()
                result.success(null)
            }
            "pause" -> {
                player?.pause()
                result.success(null)
            }
            "seek" -> {
                seek(milliseconds(call.argument("at")))
                result.success(null)
            }
            "position" -> result.success(
                player?.let { mapOf("at" to it.currentPosition / 1000.0, "ended" to (it.playbackState == Player.STATE_ENDED)) },
            )
            "size" -> size(call.arguments as String, result)
            "close" -> {
                close()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun milliseconds(seconds: Double?) = ((seconds ?: 0.0) * 1000).toLong().coerceAtLeast(0)

    private fun load(spec: Map<String, Any>, atMs: Long) {
        val producer = checkNotNull(output) { "The preview is closed" }
        val composition = VideoComposer(spec, preview = true).compose()
        val player = player ?: CompositionPlayer.Builder(context).build().also {
            it.addListener(this)
            player = it
        }
        player.pause()
        nextSeek = null
        val width = spec["width"] as Int
        val height = spec["height"] as Int
        if (surface == null || producer.width != width || producer.height != height) {
            producer.setSize(width, height)
            show(player)
        }
        player.setComposition(composition, atMs)
        player.prepare()
        loaded = true
    }

    private fun show(player: CompositionPlayer) {
        val producer = output ?: return
        surface = producer.surface.also { player.setVideoSurface(it, Size(producer.width, producer.height)) }
    }

    /** A finger moves faster than a decoder, so places it already left are skipped. */
    private fun seek(ms: Long) {
        val player = player ?: return
        if (!loaded) return
        if (player.playbackState == Player.STATE_BUFFERING) {
            nextSeek = ms
        } else {
            nextSeek = null
            // Makes many seeks in a row quicker. Playing turns it off again.
            if (!player.playWhenReady) player.isScrubbingModeEnabled = true
            player.seekTo(ms)
        }
    }

    override fun onPlaybackStateChanged(playbackState: Int) {
        val next = nextSeek ?: return
        if (playbackState == Player.STATE_BUFFERING) return
        // Not inside the callback, where the player still reports the old state.
        main.post { if (nextSeek == next) seek(next) }
    }

    override fun onPlayerError(error: PlaybackException) {
        loaded = false
        nextSeek = null
        channel.invokeMethod("error", "${error.errorCodeName}: ${error.cause}")
    }

    override fun onSurfaceAvailable() {
        player?.let { if (loaded) show(it) }
    }

    /** Android takes the picture away while the app is in the background. */
    override fun onSurfaceCleanup() {
        player?.pause()
        player?.clearVideoSurface()
        surface = null
    }

    /** Width and height of a video or photo as it is seen, after its rotation. */
    private fun size(path: String, result: MethodChannel.Result) {
        thread {
            val size = try {
                videoSize(path)
            } catch (_: Exception) {
                null
            } ?: BitmapFactory.Options().apply { inJustDecodeBounds = true }.let {
                BitmapFactory.decodeFile(path, it)
                if (it.outWidth > 0) listOf(it.outWidth, it.outHeight) else null
            }
            main.post { result.success(size) }
        }
    }

    private fun videoSize(path: String): List<Int>? {
        val file = MediaMetadataRetriever()
        try {
            file.setDataSource(path)
            fun number(key: Int) = file.extractMetadata(key)?.toIntOrNull()
            val width = number(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH) ?: return null
            val height = number(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT) ?: return null
            val turned = (number(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION) ?: 0) % 180 != 0
            return if (turned) listOf(height, width) else listOf(width, height)
        } finally {
            file.release()
        }
    }

    private fun close() {
        loaded = false
        nextSeek = null
        // A slow phone reports a timeout here, and nobody needs to hear about a closed player.
        player?.removeListener(this)
        player?.release()
        player = null
        surface = null
        output?.release()
        output = null
    }

    fun dispose() {
        close()
        channel.setMethodCallHandler(null)
    }
}
