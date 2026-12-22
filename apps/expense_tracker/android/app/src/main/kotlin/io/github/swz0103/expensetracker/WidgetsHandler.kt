package io.github.swz0103.expensetracker

import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Shows the home-screen widgets' snapshot again (lib/src/app/android/home_widget_adapter.dart):
 * after every save that changes it, so widget.json is read and the views
 * made off the main thread (AND-07, review 155 R155-7), one refresh after
 * the other, in the order asked, so an older snapshot never lands last.
 */
class WidgetsHandler(private val activity: FragmentActivity) : ChannelHandler {
    private val offMain = OffMain.serial(activity)

    override fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        val context = activity.applicationContext
        when (call.method) {
            "refreshWidgets" -> offMain.answer(result, "widgets") {
                HomeWidgets.updateAll(context)
                // Armed again here too: a force-stop takes the alarm away.
                WidgetMidnight.arm(context)
                null
            }
            // The ones on the home screen now, by the app's names.
            "placedWidgets" -> offMain.answer(result, "widgets") { HomeWidgets.placed(context) }
            "pinWidget" -> result.success(HomeWidgets.pin(activity, call.argument<String>("kind")))
            else -> return false
        }
        return true
    }
}
