package io.github.swz0103.expensetracker

/**
 * The only words this side keeps: those it must show, or read for, while
 * the app cannot run to hand its own over. Everywhere else the app hands the words over
 * with the call (lib/src/core/messages/native_messages.dart). A test
 * there holds each word here to the app's
 * (test/core/messages/native_messages_test.dart), and another keeps
 * Chinese text out of every other Kotlin file
 * (test/rules/kotlin_literals_test.dart).
 */
internal object NativeWords {
    /**
     * The home-screen widget with no snapshot to read (no figure may be
     * shown): `WidgetWords` in widget_messages.dart.
     */
    const val WIDGET_HIDDEN_TITLE = "Extra 記帳"
    const val WIDGET_HIDDEN = "已隱藏金額"
    const val WIDGET_HIDDEN_OPEN = "點此打開"

    /**
     * The widget with a snapshot of an earlier month written before the
     * app handed these words over in it (`WidgetWords.stale…`).
     */
    const val WIDGET_STALE_TITLE = "本月概況"
    const val WIDGET_STALE_FIGURE = "—"
    const val WIDGET_STALE_DETAIL = "打開 App 更新本月數字"

    /**
     * A reminder kept by a version before the app handed its words over
     * with the plan, going off before the app is next opened.
     */
    const val REMINDER_CONFIRM = "確認入帳"
    const val REMINDER_PUBLIC_TITLE = "Extra 記帳"
    const val REMINDER_PUBLIC_TEXT = "有一則提醒"

    /** What 國泰世華 begins the notice of a card purchase with
     *  (CardNotices.kt), as `NoticeWords.cathayMark` reads it. */
    const val CATHAY_CARD_NOTICE = "【刷卡通知】"

    /** A newer version noticed in the background (UpdateWorker, sideload build). */
    const val UPDATE_CHANNEL = "新版本"
    const val UPDATE_CHANNEL_ABOUT = "有新版本可以更新時"
    const val UPDATE_TITLE = "Extra 記帳有新版本"

    /** With the version in place of `%s`. */
    const val UPDATE_TITLE_OF = "Extra 記帳 %s 可以更新"
    const val UPDATE_TEXT = "打開 App 就能更新"

    /** An update installed, the app not open again by itself (Reopening, sideload build). */
    const val UPDATED_CHANNEL = "更新完成"
    const val UPDATED_CHANNEL_ABOUT = "新版裝好、App 沒有自己打開時"
    const val UPDATED_TITLE = "Extra 記帳已更新"

    /** With the version in place of `%s`. */
    const val UPDATED_TITLE_OF = "Extra 記帳已更新到 %s"
    const val UPDATED_TEXT = "點一下打開"
}
