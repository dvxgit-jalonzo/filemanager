package net.alonzosystem.filemanager

import android.Manifest
import android.content.pm.PackageManager
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val CHANNEL = "sms_channel"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->

                when (call.method) {

                    // =========================
                    // GET SIM CARDS (SAFE)
                    // =========================
                    "getSimCards" -> {
                        try {

                            val subscriptionManager =
                                getSystemService(SubscriptionManager::class.java)

                            val sims = subscriptionManager.activeSubscriptionInfoList ?: emptyList()

                            val list = sims.map {
                                mapOf(
                                    "subscriptionId" to it.subscriptionId,
                                    "displayName" to it.displayName.toString(),
                                    "carrierName" to it.carrierName.toString()
                                )
                            }

                            result.success(list)

                        } catch (e: Exception) {
                            result.error("SIM_ERROR", e.message, null)
                        }
                    }

                    // =========================
                    // SEND SMS (PRODUCTION SAFE)
                    // =========================
                    "sendSms" -> {
                        try {

                            // ❗ CHECK PERMISSION
                            if (checkSelfPermission(Manifest.permission.SEND_SMS)
                                != PackageManager.PERMISSION_GRANTED
                            ) {
                                result.error("NO_PERMISSION", "SEND_SMS not granted", null)
                                return@setMethodCallHandler
                            }

                            val subscriptionId = call.argument<Int>("subscriptionId")
                            val number = call.argument<String>("number")
                            val message = call.argument<String>("message")

                            if (subscriptionId == null || number == null || message == null) {
                                result.error("INVALID_ARGS", "Missing parameters", null)
                                return@setMethodCallHandler
                            }

                            val smsManager =
                                SmsManager.getSmsManagerForSubscriptionId(subscriptionId)

                            smsManager.sendTextMessage(
                                number,
                                null,
                                message,
                                null,
                                null
                            )

                            result.success("SMS SENT SUCCESS")

                        } catch (e: Exception) {
                            result.error("SMS_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}