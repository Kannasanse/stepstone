package app.pocketledger.finance_tracker

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var pendingUpiResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "launchPayment") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val rawUri = call.argument<String>("uri")
                if (rawUri.isNullOrBlank()) {
                    result.error("invalid_uri", "A UPI payment URI is required.", null)
                    return@setMethodCallHandler
                }
                if (pendingUpiResult != null) {
                    result.error("payment_in_progress", "A UPI payment is already in progress.", null)
                    return@setMethodCallHandler
                }

                val paymentIntent = Intent(Intent.ACTION_VIEW, Uri.parse(rawUri))
                pendingUpiResult = result
                try {
                    // Android can hide installed handlers from package queries even though
                    // it can still resolve an implicit activity launch.
                    startActivityForResult(
                        Intent.createChooser(paymentIntent, "Choose a UPI app"),
                        UPI_REQUEST_CODE,
                    )
                } catch (error: ActivityNotFoundException) {
                    pendingUpiResult = null
                    result.error("no_upi_app", "No installed app can handle UPI payments.", null)
                } catch (error: Exception) {
                    pendingUpiResult = null
                    result.error("launch_failed", error.message ?: "Could not open the UPI app.", null)
                }
            }
    }

    @Deprecated("Deprecated in Android, required for the UPI activity result flow")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != UPI_REQUEST_CODE) return

        val result = pendingUpiResult ?: return
        pendingUpiResult = null
        val extras = linkedMapOf<String, Any?>()
        data?.extras?.keySet()?.forEach { key ->
            extras[key] = data.extras?.get(key)?.let(::supportedValue)
        }
        result.success(
            mapOf(
                "resultCode" to resultCode,
                "response" to data?.getStringExtra("response"),
                "extras" to extras,
            ),
        )
    }

    private fun supportedValue(value: Any): Any = when (value) {
        is String, is Boolean, is Int, is Long, is Double, is Float, is ByteArray -> value
        is Bundle -> value.keySet().associateWith { key ->
            value.get(key)?.let(::supportedValue)
        }
        is ArrayList<*> -> value.map { item -> item?.let(::supportedValue) ?: "" }
        else -> value.toString()
    }

    companion object {
        private const val CHANNEL = "talli/upi_payment"
        private const val UPI_REQUEST_CODE = 8251
    }
}
