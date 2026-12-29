package dev.svihalek.renoworkshop

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity (ne FlutterActivity) je podmínka pluginu local_auth -
// systémový dialog s otiskem je fragment a v čisté FlutterActivity spadne.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Protějšek je v lib/src/core/platform/kanal_zarizeni.dart.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "renoworkshop/zarizeni",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "nezhasinej" -> {
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(null)
                }
                "otevriNastaveni" -> {
                    startActivity(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        ),
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
