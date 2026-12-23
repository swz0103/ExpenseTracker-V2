package io.github.swz0103.expensetracker

import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.fragment.app.FragmentActivity
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.Scope
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Access tokens for what the app does with the person's Google account,
 * each asked for by itself: its own files on Drive
 * (lib/src/app/android/drive_adapter.dart), and reading their mail
 * (lib/src/app/android/mail_adapter.dart).
 */
class GoogleHandler(private val activity: FragmentActivity) : ChannelHandler {
    private val drive = GoogleTokens(activity, "https://www.googleapis.com/auth/drive.file")
    private val mail = GoogleTokens(activity, "https://www.googleapis.com/auth/gmail.readonly")

    override fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "driveToken" -> drive.token(call.argument<Boolean>("interactive") == true, result)
            "mailToken" -> mail.token(call.argument<Boolean>("interactive") == true, result)
            "clearGoogleToken" -> {
                val token = call.argument<String>("token")
                if (token == null) {
                    result.error("bad-arguments", "token is required", null)
                } else {
                    Identity.getAuthorizationClient(activity)
                        .clearToken(ClearTokenRequest.builder().setToken(token).build())
                        .addOnCompleteListener { result.success(null) }
                }
            }
            else -> return false
        }
        return true
    }
}

/** Access tokens for one [scope], through Google Identity's AuthorizationClient. */
private class GoogleTokens(private val activity: FragmentActivity, private val scope: String) {
    private var pending: MethodChannel.Result? = null

    /** Google's account and consent screens. */
    private val ask =
        activity.registerForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { outcome ->
            val result = pending ?: return@registerForActivityResult
            pending = null
            try {
                val granted = Identity.getAuthorizationClient(activity)
                    .getAuthorizationResultFromIntent(outcome.data)
                result.success(granted.accessToken)
            } catch (e: ApiException) {
                // Closed by the person, or refused.
                result.success(null)
            }
        }

    /**
     * An access token for [scope]. With [interactive] Google may show its
     * account and consent screens; without, a token comes only when
     * already granted, and null otherwise.
     */
    fun token(interactive: Boolean, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Already asking Google.", null)
            return
        }
        val request = AuthorizationRequest.builder()
            .setRequestedScopes(listOf(Scope(scope)))
            .build()
        pending = result
        Identity.getAuthorizationClient(activity).authorize(request)
            .addOnSuccessListener { granted: AuthorizationResult ->
                val screens = granted.pendingIntent
                if (!granted.hasResolution()) {
                    finish(granted.accessToken)
                } else if (!interactive || screens == null) {
                    finish(null)
                } else {
                    pending?.let { waiting ->
                        launchOr(waiting, { pending = null }) {
                            ask.launch(IntentSenderRequest.Builder(screens.intentSender).build())
                        }
                    }
                }
            }
            .addOnFailureListener { e ->
                val waiting = pending ?: return@addOnFailureListener
                pending = null
                val code = (e as? ApiException)?.statusCode?.toString() ?: "google"
                waiting.error(code, e.message, null)
            }
    }

    private fun finish(token: String?) {
        val result = pending ?: return
        pending = null
        result.success(token)
    }
}
