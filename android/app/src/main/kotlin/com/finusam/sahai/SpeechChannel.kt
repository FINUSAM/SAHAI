package com.finusam.sahai

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Speech to text for the Capture tab (M10, E-026, decision record 0012),
 * on the "sahai/speech" channels.
 *
 * Only Android's **on-device** recogniser is used
 * (`createOnDeviceSpeechRecognizer`, Android 12 and later), never the
 * default one, which may send audio to a server. Where the phone has none,
 * `available` says false and the microphone isn't shown. Audio is never
 * stored, and recognised text goes only to the Dart side.
 */
class SpeechChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val methods = MethodChannel(messenger, "sahai/speech")
    private val events = EventChannel(messenger, "sahai/speech/events")
    private var sink: EventChannel.EventSink? = null
    private var recognizer: SpeechRecognizer? = null

    /** A start waiting for the user to answer the permission question. */
    private var pending: Pair<List<String>, MethodChannel.Result>? = null

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "available" -> result.success(available())
            "start" -> start(call.argument<List<String>>("hints") ?: emptyList(), result)
            "stop" -> {
                recognizer?.stopListening()
                result.success(null)
            }
            "cancel" -> {
                close()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    /** From `MainActivity.onRequestPermissionsResult`. */
    fun onPermissionResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != PERMISSION_REQUEST) return
        val (hints, result) = pending ?: return
        pending = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            listen(hints)
            result.success(true)
        } else {
            result.success(false)
        }
    }

    fun close() {
        recognizer?.destroy()
        recognizer = null
    }

    private fun available(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)

    /** Asks for the microphone the first time, then listens. */
    private fun start(hints: List<String>, result: MethodChannel.Result) {
        if (!available()) {
            result.success(false)
            return
        }
        if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            listen(hints)
            result.success(true)
            return
        }
        pending?.second?.success(false)
        pending = hints to result
        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION_REQUEST)
    }

    private fun listen(hints: List<String>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        close()
        val r = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
        recognizer = r
        r.setRecognitionListener(Listener())
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
            )
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            // The names Sahai knows make the recogniser likelier to hear
            // them right (Android 13 and later).
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && hints.isNotEmpty()) {
                putStringArrayListExtra(
                    RecognizerIntent.EXTRA_BIASING_STRINGS,
                    ArrayList(hints.take(MAX_HINTS)),
                )
            }
        }
        r.startListening(intent)
    }

    private fun send(type: String, text: String? = null, code: Int? = null) {
        sink?.success(mapOf("type" to type, "text" to text, "code" to code))
    }

    private inner class Listener : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) = send("ready")

        override fun onBeginningOfSpeech() {}

        override fun onRmsChanged(rmsdB: Float) {}

        override fun onBufferReceived(buffer: ByteArray?) {}

        override fun onEndOfSpeech() = send("end")

        override fun onError(error: Int) {
            send("error", code = error)
            close()
        }

        override fun onResults(results: Bundle?) {
            send("final", text = best(results))
            close()
        }

        override fun onPartialResults(partialResults: Bundle?) {
            best(partialResults)?.let { send("partial", text = it) }
        }

        override fun onEvent(eventType: Int, params: Bundle?) {}

        private fun best(bundle: Bundle?): String? =
            bundle?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
    }

    private companion object {
        const val PERMISSION_REQUEST = 4210
        const val MAX_HINTS = 100
    }
}
