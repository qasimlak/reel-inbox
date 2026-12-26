package app.reelinbox.reel_inbox

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

/** The home screen widget: how many reels wait, and the newest three. */
class ReelWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val kept = context.getSharedPreferences(NAME, Context.MODE_PRIVATE)
        val views = RemoteViews(context.packageName, R.layout.reel_widget)
        views.setTextViewText(R.id.title, kept.getString("title", "Reel Inbox"))
        val reels = kept.getString("reels", "").orEmpty().split('\n').filter { it.isNotEmpty() }
        listOf(R.id.first, R.id.second, R.id.third).forEachIndexed { index, line ->
            views.setTextViewText(line, reels.getOrNull(index).orEmpty())
            views.setViewVisibility(line, if (index < reels.size) View.VISIBLE else View.GONE)
        }
        val open = Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
        views.setOnClickPendingIntent(
            R.id.widget,
            PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE),
        )
        manager.updateAppWidget(ids, views)
    }

    companion object {
        private const val NAME = "widget"

        fun show(context: Context, title: String, reels: List<String>) {
            context.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit()
                .putString("title", title)
                .putString("reels", reels.joinToString("\n") { it.replace('\n', ' ') })
                .apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, ReelWidget::class.java))
            if (ids.isNotEmpty()) ReelWidget().onUpdate(context, manager, ids)
        }
    }
}
