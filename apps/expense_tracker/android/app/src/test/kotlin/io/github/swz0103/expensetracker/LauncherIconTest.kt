package io.github.swz0103.expensetracker

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The launcher icons have a one-colour layer, so the phone's themed icons theme this one too. */
class LauncherIconTest {
    @Test
    fun bothIconsHaveAMonochromeLayer() {
        for (icon in listOf("ic_launcher", "ic_launcher_round")) {
            val xml = File("src/main/res/mipmap-anydpi-v26/$icon.xml").readText()
            assertTrue(icon, xml.contains("<monochrome android:drawable=\"@drawable/ic_launcher_monochrome\" />"))
        }
        assertTrue(File("src/main/res/drawable/ic_launcher_monochrome.xml").readText().contains("<vector"))
    }
}
