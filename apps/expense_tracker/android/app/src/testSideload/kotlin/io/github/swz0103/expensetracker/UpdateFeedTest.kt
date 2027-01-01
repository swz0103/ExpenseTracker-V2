package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL

class UpdateFeedTest {
    @Test
    fun readsTheBuildOfUpdateJson() {
        assertEquals(412, UpdateFeed.build("""{"build":412,"version":"0.9.1","sha256":"x","size":1}"""))
        assertNull(UpdateFeed.build("<html>not found</html>"))
        assertNull(UpdateFeed.build("""{"version":"0.9.1"}"""))
        assertEquals("0.9.1", UpdateFeed.version("""{"build":412,"version":"0.9.1"}"""))
        assertNull(UpdateFeed.version("""{"build":412}"""))
    }

    @Test
    fun saysANewerBuildOnce() {
        assertTrue(worthSaying(newest = 412, said = 0))
        assertFalse(worthSaying(newest = 412, said = 412))
        assertTrue(worthSaying(newest = 413, said = 412))
        assertFalse(worthSaying(current = 412, newest = 412, said = 0))
    }

    private fun worthSaying(
        current: Long = 400,
        newest: Int = 412,
        said: Int = 0,
        asked: UpdateFeed.Asked = UpdateFeed.Asked(),
        now: Long = 1_793_145_600_000,
    ) = UpdateFeed.worthSaying(current, newest, said, asked, now)

    @Test
    fun aBuildPassedOverIsNotSaidButANewerOneIs() {
        val asked = UpdateFeed.Asked(skipped = 412)
        assertFalse(worthSaying(newest = 412, asked = asked))
        assertTrue(worthSaying(newest = 413, asked = asked))
    }

    @Test
    fun nothingIsSaidWhilePutOff() {
        // Put off until 2026-10-29T00:00:00Z, 1,793,232,000,000 ms after 1970.
        val asked = UpdateFeed.Asked(laterUntil = 1_793_232_000_000)
        assertFalse(worthSaying(asked = asked, now = 1_793_231_999_999))
        assertTrue(worthSaying(asked = asked, now = 1_793_232_000_000))
        // A build newer than the one put off waits for the day too, as in the app.
        assertFalse(worthSaying(newest = 413, asked = asked, now = 1_793_231_999_999))
    }

    /** A server's answer: its [status], [body] and where it sends on. */
    private class Answer(val status: Int, val body: ByteArray = ByteArray(0), val location: String? = null)

    /** Opens each address on its answer in [answers], noting it in [asked]. */
    private fun server(
        answers: Map<String, Answer>,
        asked: MutableList<String> = mutableListOf(),
    ): (URL) -> HttpURLConnection = { url ->
        asked += url.toString()
        val answer = answers.getValue(url.toString())
        object : HttpURLConnection(url) {
            override fun connect() {}
            override fun disconnect() {}
            override fun usingProxy() = false
            override fun getResponseCode() = answer.status
            override fun getHeaderField(name: String?) = if (name == "Location") answer.location else null
            override fun getInputStream(): InputStream = ByteArrayInputStream(answer.body)
        }
    }

    private val start = "https://github.com/o/r/releases/latest/download/update.json"

    @Test
    fun readsUpdateJsonThroughGitHubsRedirect() {
        val asked = mutableListOf<String>()
        val json = """{"build":412,"version":"0.9.1"}"""
        val assets = "https://release-assets.githubusercontent.com/x"
        val text = UpdateFeed.fetch(
            URL(start),
            server(mapOf(start to Answer(302, location = assets), assets to Answer(200, json.toByteArray())), asked),
        )
        assertEquals(json, text)
        assertEquals(listOf(start, assets), asked)
    }

    @Test
    fun aLargeAnswerIsNotReadWhole() {
        // An error page or a proxy's answer of any size was read
        // whole in the WorkManager process.
        val big = ByteArray(UpdateFeed.MAX_INFO + 1) { 'x'.code.toByte() }
        try {
            UpdateFeed.fetch(URL(start), server(mapOf(start to Answer(200, big))))
            fail("read past the cap")
        } catch (e: AnswerTooLarge) {
            assertEquals(UpdateFeed.MAX_INFO, e.maxBytes)
        }
        val exact = ByteArray(UpdateFeed.MAX_INFO) { 'x'.code.toByte() }
        assertEquals(UpdateFeed.MAX_INFO, UpdateFeed.fetch(URL(start), server(mapOf(start to Answer(200, exact)))).length)
    }

    @Test
    fun aRedirectAwayFromGitHubIsNotFollowed() {
        val away = listOf(
            "https://example.com/update.json",
            "http://objects.githubusercontent.com/x",
            "https://githubusercontent.com.example.org/x",
        )
        for (to in away) {
            val asked = mutableListOf<String>()
            try {
                UpdateFeed.fetch(URL(start), server(mapOf(start to Answer(302, location = to)), asked))
                fail("followed " + to)
            } catch (e: IOException) {
                assertEquals(listOf(start), asked)
            }
        }
        assertTrue(UpdateFeed.mayFollow(URL("https://objects.githubusercontent.com/x")))
        assertTrue(UpdateFeed.mayFollow(URL("https://github.com/x")))
        assertFalse(UpdateFeed.mayFollow(URL("https://evilgithub.com/x")))
    }

    @Test(expected = IOException::class)
    fun endlessRedirectsAreGivenUp() {
        UpdateFeed.fetch(URL(start), server(mapOf(start to Answer(302, location = start))))
    }

    @Test(expected = IOException::class)
    fun anErrorPageIsNotRead() {
        UpdateFeed.fetch(URL(start), server(mapOf(start to Answer(404, "<html>".toByteArray()))))
    }
}
