package app.kartholder.kartholder

import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pool: SoundPool? = null
    private val samples = mutableMapOf<String, Int>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val manager = getSystemService(AudioManager::class.java)
        MethodChannel(messenger, "kartholder/card_audio").setMethodCallHandler { call, result ->
            when (call.method) {
                "prepare" -> prepareSounds(call.arguments as List<*>)
                "play" -> {
                    val sample = samples[call.argument<String>("asset")]
                    if (sample != null && manager.ringerMode == AudioManager.RINGER_MODE_NORMAL) {
                        val volume = call.argument<Double>("volume")!!.toFloat()
                        val rate = call.argument<Double>("rate")!!.toFloat()
                        pool?.play(sample, volume, volume, 1, 0, rate)
                    }
                }
                "dispose" -> releaseSounds()
                else -> return@setMethodCallHandler result.notImplemented()
            }
            result.success(null)
        }
    }

    private fun prepareSounds(paths: List<*>) {
        releaseSounds()
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val player = SoundPool.Builder().setMaxStreams(2).setAudioAttributes(attributes).build()
        pool = player
        val loader = FlutterInjector.instance().flutterLoader()
        for (path in paths.filterIsInstance<String>()) {
            val key = loader.getLookupKeyForAsset(path)
            assets.openFd(key).use { samples[path] = player.load(it, 1) }
        }
    }

    private fun releaseSounds() {
        pool?.release()
        pool = null
        samples.clear()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        releaseSounds()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
