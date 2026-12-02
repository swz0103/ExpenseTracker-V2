package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream

/** A chosen file is copied only up to what the app takes (review 56). */
class CappedCopyTest {
    @Test
    fun aFileWithinTheLimitIsCopiedWhole() {
        val out = ByteArrayOutputStream()
        assertEquals(10L, CappedCopy.copy(ByteArrayInputStream(ByteArray(10)), out, 10))
        assertEquals(10, out.size())
    }

    @Test(expected = FileTooLarge::class)
    fun theCopyStopsPastTheLimit() {
        CappedCopy.copy(ByteArrayInputStream(ByteArray(200_000)), ByteArrayOutputStream(), 100_000)
    }

    @Test(expected = FileTooLarge::class)
    fun aReportedSizePastTheLimitIsRefusedBeforeCopying() {
        CappedCopy.checkSize(11, 10)
    }

    @Test
    fun anUnknownOrSmallerSizeIsLeftToTheCopy() {
        CappedCopy.checkSize(null, 10)
        CappedCopy.checkSize(10, 10)
    }
}
