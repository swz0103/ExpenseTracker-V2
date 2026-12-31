package io.github.swz0103.expensetracker

import android.security.keystore.KeyPermanentlyInvalidatedException
import androidx.biometric.BiometricPrompt
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec

/**
 * The shape of what [KeystoreHandler] hands the app: the 12-byte AES-GCM
 * IV followed by the ciphertext, with the caller's context bound in as
 * associated data. Kept apart from the Keystore so it can be tested on
 * any JVM key.
 */
object DeviceKeyBlob {
    const val TRANSFORMATION = "AES/GCM/NoPadding"
    const val IV_BYTES = 12
    const val TAG_BITS = 128

    /** The IV at the head of [blob], or null when it is too short to hold one. */
    fun ivOf(blob: ByteArray): GCMParameterSpec? =
        if (blob.size <= IV_BYTES) null else GCMParameterSpec(TAG_BITS, blob.copyOfRange(0, IV_BYTES))

    /** Seals [data] with a cipher made ready to encrypt. */
    fun seal(cipher: Cipher, data: ByteArray, context: ByteArray): ByteArray {
        cipher.updateAAD(context)
        return cipher.iv + cipher.doFinal(data)
    }

    /** Opens [blob] with a cipher made ready, with its IV, to decrypt. */
    fun open(cipher: Cipher, blob: ByteArray, context: ByteArray): ByteArray {
        cipher.updateAAD(context)
        return cipher.doFinal(blob, IV_BYTES, blob.size - IV_BYTES)
    }

    /**
     * The app's word for [error], thrown opening a blob with the key that
     * needs no confirmation: "key-invalidated" when the blob does not
     * open with the key there is (the Keystore reset and a new key made
     * since, or the blob changed), which no later try mends, as when the
     * key is missing; "keystore" for anything else, which a later try may
     * (the settings' sealed part is then let go).
     */
    fun failure(error: Throwable): String =
        if (error is AEADBadTagException) "key-invalidated" else "keystore"

    /**
     * The app's word for [error], thrown making the fingerprint key's
     * cipher ready. A key invalidated by a fingerprint added or removed
     * is gone for good: it is [delete]d, so the next password unlock
     * enrols a new one, and the app hears "key-invalidated" even when the
     * deleting fails too. "keystore" for anything else, which a later try
     * may mend: the key stays.
     */
    fun startFailure(error: Exception, delete: () -> Unit): String {
        if (error !is KeyPermanentlyInvalidatedException) return "keystore"
        try {
            delete()
        } catch (e: Exception) {
            // Still gone for good; the next enrolment replaces it.
            error.addSuppressed(e)
        }
        return "key-invalidated"
    }

    /** A prompt the phone took away or could not show: the app left the screen. */
    const val INTERRUPTED = "interrupted"

    /**
     * The app's word for a prompt that ended without a fingerprint:
     * "declined" only when the person turned it down themselves,
     * [INTERRUPTED] when the phone took it away, "cancelled" for the rest
     * (too many tries, no answer in time).
     */
    fun refusal(code: Int): String = when (code) {
        BiometricPrompt.ERROR_USER_CANCELED, BiometricPrompt.ERROR_NEGATIVE_BUTTON -> "declined"
        BiometricPrompt.ERROR_CANCELED -> INTERRUPTED
        else -> "cancelled"
    }
}
