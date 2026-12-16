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

    @Test
    fun anAnswerWithinTheCapIsReadWhole() {
        assertEquals(10, CappedCopy.answer(ByteArrayInputStream(ByteArray(10)), 10).size)
    }

    @Test(expected = AnswerTooLarge::class)
    fun anAnswerPastTheCapIsRefused() {
        CappedCopy.answer(ByteArrayInputStream(ByteArray(100_001)), 100_000)
    }

    @Test
    fun theCapIsInBytesAndAPieceIsNeverWrittenPastIt() {
        // Review 155 R155-8: one reader for the file copy, the server's
        // answer and the market's lists.
        val out = ByteArrayOutputStream()
        val input = ByteArrayInputStream(ByteArray(CappedCopy.PIECE * 2 + 1))
        try {
            CappedCopy.capped(input, out, CappedCopy.PIECE * 2L) { FileTooLarge(0) }
            org.junit.Assert.fail("read past the cap")
        } catch (e: FileTooLarge) {
            assertEquals(CappedCopy.PIECE * 2, out.size())
        }
        assertEquals(5L, CappedCopy.capped(ByteArrayInputStream(ByteArray(5)), ByteArrayOutputStream(), 5) { FileTooLarge(5) })
    }

    @Test
    fun drivesAnswerIsReadUpToItsCap() {
        // SEC-05: the background upload read Drive's answer whole.
        assertEquals("{}", DriveUploader.body(ByteArrayInputStream("{}".toByteArray())))
        try {
            DriveUploader.body(ByteArrayInputStream(ByteArray(DriveUploader.MAX_ANSWER + 1)))
            org.junit.Assert.fail("read past the cap")
        } catch (e: AnswerTooLarge) {
            assertEquals(DriveUploader.MAX_ANSWER, e.maxBytes)
        }
    }
}
