package io.github.swz0103.expensetracker

import android.content.Context
import androidx.fragment.app.FragmentActivity

/**
 * What MainActivity needs of the self-update, in the sideload build: the
 * installer's channel handler, the daily look for a newer version, and the
 * app back on the screen after one. The play build has a [SelfUpdate] of
 * the same name that does none of it (src/play).
 */
internal object SelfUpdate {
    fun handlers(activity: FragmentActivity): List<ChannelHandler> =
        listOf(UpdateHandler(activity))

    /** Looks for a newer version once a day while 自動檢查新版本 is on. */
    fun start(context: Context) = UpdateWorker.schedule(context)

    /** A newer version took the place of the one running: opens it, or says it is there. */
    fun updated(context: Context) = Reopening.updated(context)

    /** The app is on the screen. */
    fun shown(context: Context) = Reopening.shown(context)
}
