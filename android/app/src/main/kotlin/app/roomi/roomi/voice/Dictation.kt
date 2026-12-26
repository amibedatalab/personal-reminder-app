package app.roomi.roomi

import android.app.Activity
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.SpeechRecognizer
import android.view.WindowManager

/** A user-controlled session spanning Android's individual utterances. */
class Dictation(
    private val activity: Activity,
    private val intent: Intent,
    private val channel: MethodChannel,
    private val complete: (String?,String?) -> Unit
): RecognitionListener {
    private val handler = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var status = "Getting ready…"
    private val phrases = mutableListOf<String>()
    private var partial = ""
    private var waiting = false
    private var stopping = false
    private var closed = false
    private var retries = 0
    private var lastLevel = 0L

    fun start() {
        if(android.os.Build.VERSION.SDK_INT < 31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)) {
            finish(null,"Offline speech is unavailable. Install an on-device language model on Android 12+ or type instead.")
            return
        }
        activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        try {
            recognizer = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
            recognizer?.setRecognitionListener(this)
            listen()
        } catch (_: RuntimeException) {
            finish(null,"Could not open the microphone. Please check your speech service.")
        }
    }

    private fun listen() {
        if(closed || stopping) return
        waiting = true
        try {
            recognizer?.startListening(intent)
        } catch (_: RuntimeException) {
            interrupt()
        }
    }

    private fun transcript() = (phrases + partial).joinToString(" ").trim()

    private fun render(label:String = status) {
        if(closed) return
        status = label
        channel.invokeMethod("voiceProgress",mapOf("status" to status,"text" to transcript()))
    }

    private fun interrupt() {
        waiting = false
        render("Interrupted · Stop to review")
    }

    fun stop() {
        if(stopping || closed) return
        stopping = true
        render("Finishing…")
        if(!waiting) return submit()
        handler.postDelayed({ submit() },3000)
        try { recognizer?.stopListening() } catch (_: RuntimeException) { submit() }
    }

    private fun submit() {
        val words = transcript()
        if(words.isBlank()) finish(null,"I didn’t catch that. Please try speaking again.")
        else finish(words,null)
    }

    fun cancel() = finish(null,null)

    private fun finish(text:String?,error:String?) {
        if(closed) return
        closed = true
        handler.removeCallbacksAndMessages(null)
        recognizer?.cancel()
        recognizer?.destroy()
        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        complete(text,error)
    }

    private fun chunk(words:String?,delay:Long) {
        if(closed || !waiting) return
        waiting = false
        val segment = words?.trim().orEmpty().ifBlank { partial }
        if(segment.isNotBlank()) phrases.add(segment)
        partial = ""
        if(stopping) return submit()
        render("Resuming…")
        handler.postDelayed({ listen() },delay)
    }

    private fun best(data:Bundle?) = data?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()

    override fun onResults(results:Bundle?) {
        retries = 0
        chunk(best(results),100)
    }

    override fun onPartialResults(results:Bundle?) {
        if(!waiting || closed) return
        best(results)?.takeIf { it.isNotBlank() }?.let { partial = it.trim(); render() }
    }

    override fun onError(error:Int) {
        if(closed || !waiting) return
        if(stopping) return submit()
        when(error) {
            SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> chunk(null,200)
            SpeechRecognizer.ERROR_RECOGNIZER_BUSY, SpeechRecognizer.ERROR_NETWORK_TIMEOUT,
            SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_SERVER ->
                if(++retries <= 2) chunk(null,800) else interrupt()
            else -> interrupt()
        }
    }

    override fun onReadyForSpeech(params:Bundle?) { if(!stopping) render("Listening…") }
    override fun onBeginningOfSpeech() { if(!stopping) render("Listening…") }
    override fun onEndOfSpeech() { if(!stopping) render("Processing pause…") }
    override fun onRmsChanged(rmsdB:Float) {
        val now = android.os.SystemClock.elapsedRealtime()
        if(!waiting || stopping || closed || !rmsdB.isFinite() || now-lastLevel<40) return
        lastLevel = now
        channel.invokeMethod("voiceLevel",rmsdB.toDouble())
    }
    override fun onBufferReceived(buffer:ByteArray?) {}
    override fun onEvent(eventType:Int,params:Bundle?) {}
}
