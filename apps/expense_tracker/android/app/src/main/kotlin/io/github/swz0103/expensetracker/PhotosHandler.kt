package io.github.swz0103.expensetracker

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.FileProvider
import androidx.exifinterface.media.ExifInterface
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Receipt photos from the camera or the gallery, made smaller and upright
 * before the app seals them (lib/src/app/android/receipt_photo_adapter.dart).
 */
class PhotosHandler(private val activity: FragmentActivity) : ChannelHandler {
    private var pendingPhoto: MethodChannel.Result? = null

    /** Where the camera writes before the photo is made smaller. */
    private val cameraFile: File
        get() = File(activity.cacheDir, AppFiles.CAMERA).apply { mkdirs() }.resolve(AppFiles.CAMERA_PHOTO)

    /**
     * A photo taken while the phone closed the app to make room: nothing
     * waited for it (pendingPhoto is null), so it is made ready here and
     * handed over by `takeLeftoverPhoto` when 記一筆 opens again.
     */
    private val leftover: File
        get() = File(activity.cacheDir, AppFiles.RECEIPT_LEFTOVER)

    private val takePicture =
        activity.registerForActivityResult(ActivityResultContracts.TakePicture()) { taken ->
            when {
                taken && pendingPhoto != null -> keepPhoto(Uri.fromFile(cameraFile))
                taken && cameraFile.exists() -> keepPhoto(Uri.fromFile(cameraFile), leftover)
                else -> {
                    cameraFile.delete()
                    finishPhoto(null)
                }
            }
        }

    private val pickImage =
        activity.registerForActivityResult(ActivityResultContracts.GetContent()) { uri ->
            if (uri != null && pendingPhoto != null) keepPhoto(uri) else finishPhoto(null)
        }

    override fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        if (call.method == "takeLeftoverPhoto") {
            result.success(if (leftover.exists()) leftover.absolutePath else null)
            return true
        }
        if (call.method != "takePhoto") return false
        if (pendingPhoto != null) {
            result.error("busy", "A photo is being taken.", null)
            return true
        }
        pendingPhoto = result
        val camera = call.argument<Boolean>("camera") == true
        launchOr(result, { pendingPhoto = null }) {
            if (camera) {
                val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.files", cameraFile)
                takePicture.launch(uri)
            } else {
                pickImage.launch("image/*")
            }
        }
        return true
    }

    private fun finishPhoto(name: String?) {
        val result = pendingPhoto ?: return
        pendingPhoto = null
        result.success(name)
    }

    /**
     * Makes a receipt photo ready to keep: turned upright, at most 1600
     * pixels on its long side, as a JPEG in the cache. The app seals it
     * into the private `receipts` folder and deletes this copy. Off the
     * main thread.
     */
    private fun keepPhoto(source: Uri, into: File = File(activity.cacheDir, AppFiles.RECEIPT_READY)) {
        OffMain.of(activity).run(
            work = {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                activity.contentResolver.openInputStream(source)?.use {
                    BitmapFactory.decodeStream(it, null, bounds)
                }
                val sample = ReceiptPhoto.sampleFor(bounds.outWidth, bounds.outHeight)
                val decoded = activity.contentResolver.openInputStream(source)?.use {
                    BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
                } ?: throw IllegalStateException("The photo cannot be read.")
                // Cameras save sideways, and front cameras mirrored, and
                // note it in the EXIF tags (androidx reads them alike on
                // every Android version).
                val orientation = activity.contentResolver.openInputStream(source)?.use {
                    ExifInterface(it).getAttributeInt(
                        ExifInterface.TAG_ORIENTATION,
                        ExifInterface.ORIENTATION_NORMAL,
                    )
                } ?: ExifInterface.ORIENTATION_NORMAL
                val scale = ReceiptPhoto.scaleFor(decoded.width, decoded.height)
                val matrix = Matrix().apply {
                    postScale(scale, scale)
                    postRotate(ReceiptPhoto.turnFor(orientation))
                    if (ReceiptPhoto.mirroredFor(orientation)) postScale(-1f, 1f)
                }
                val photo = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
                val ready = into
                ready.outputStream().use { photo.compress(Bitmap.CompressFormat.JPEG, 82, it) }
                cameraFile.delete()
                ready.absolutePath
            },
            done = ::finishPhoto,
            // Any failure, running out of memory on a huge photo included,
            // ends the request, so takePhoto is not left busy.
            failed = { e ->
                // The photo as the camera wrote it, not sealed: not left
                // in the cache (review 56).
                if (source == Uri.fromFile(cameraFile)) cameraFile.delete()
                val result = pendingPhoto
                pendingPhoto = null
                result?.error("photo", e.message, OffMain.kindOf(e))
            },
        )
    }
}
