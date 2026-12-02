package io.github.swz0103.expensetracker

import androidx.exifinterface.media.ExifInterface

/**
 * How [PhotosHandler] sizes and turns a receipt photo, apart from the
 * bitmaps so it can be tested: at most [LONG_SIDE] pixels on its long
 * side, upright by its EXIF orientation.
 */
object ReceiptPhoto {
    const val LONG_SIDE = 1600

    /**
     * The power of two to decode at, the largest that still leaves the long
     * side at [LONG_SIDE] or more, so the last scaling only shrinks.
     */
    fun sampleFor(width: Int, height: Int): Int {
        var sample = 1
        while (maxOf(width, height) / (sample * 2) >= LONG_SIDE) sample *= 2
        return sample
    }

    /** What to scale a decoded photo by: down to [LONG_SIDE], never up. */
    fun scaleFor(width: Int, height: Int): Float {
        val longSide = maxOf(width, height)
        return if (longSide > LONG_SIDE) LONG_SIDE.toFloat() / longSide else 1f
    }

    /**
     * The degrees to turn a photo clockwise by its EXIF orientation tag,
     * before it is mirrored ([mirroredFor]); as androidx's
     * `ExifInterface.getRotationDegrees` reads it, the mirrored tags
     * (`TRANSPOSE`, `TRANSVERSE`, `FLIP_VERTICAL`) included (review 56).
     */
    fun turnFor(orientation: Int): Float = when (orientation) {
        ExifInterface.ORIENTATION_ROTATE_90, ExifInterface.ORIENTATION_TRANSPOSE -> 90f
        ExifInterface.ORIENTATION_ROTATE_180, ExifInterface.ORIENTATION_FLIP_VERTICAL -> 180f
        ExifInterface.ORIENTATION_ROTATE_270, ExifInterface.ORIENTATION_TRANSVERSE -> 270f
        else -> 0f
    }

    /** Whether a photo is mirrored left to right after it is turned
     *  ([turnFor]); as androidx's `ExifInterface.isFlipped` reads it. */
    fun mirroredFor(orientation: Int): Boolean = when (orientation) {
        ExifInterface.ORIENTATION_FLIP_HORIZONTAL,
        ExifInterface.ORIENTATION_FLIP_VERTICAL,
        ExifInterface.ORIENTATION_TRANSPOSE,
        ExifInterface.ORIENTATION_TRANSVERSE,
        -> true
        else -> false
    }
}
