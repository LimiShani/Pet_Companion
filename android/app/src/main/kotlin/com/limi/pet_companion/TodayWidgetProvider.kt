package com.limi.pet_companion

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/**
 * The home screen widget "Today": the app's Today list (meals, walks, routines and medicine
 * doses), with a "Fed" button for the meal that is due.
 *
 * It draws the snapshot the app saves (lib/platform/home_widget/today_widget_snapshot.dart): the
 * texts arrive worded in the app's language. Two things change with the clock while the app is
 * closed, so they are decided here at each draw, as the Dart side does: a row still to do whose
 * time has passed is late, and "Fed" offers the earliest meal still to do that is due within the
 * hour (or late). A snapshot of an earlier day is not shown. Tapping anywhere else opens the app.
 */
class TodayWidgetProvider : HomeWidgetProvider() {

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    for (id in appWidgetIds) {
      appWidgetManager.updateAppWidget(id, render(context, appWidgetManager, id, widgetData))
    }
  }

  /** Resized: as many rows as now fit. */
  override fun onAppWidgetOptionsChanged(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetId: Int,
      newOptions: Bundle,
  ) {
    super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
    appWidgetManager.updateAppWidget(
        appWidgetId,
        render(context, appWidgetManager, appWidgetId, HomeWidgetPlugin.getData(context)),
    )
  }

  private fun render(
      context: Context,
      manager: AppWidgetManager,
      widgetId: Int,
      widgetData: SharedPreferences,
  ): RemoteViews {
    val views = RemoteViews(context.packageName, R.layout.today_widget)
    views.setOnClickPendingIntent(
        R.id.today_widget_root,
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
    )
    views.setViewVisibility(R.id.today_widget_summary, View.GONE)
    views.setViewVisibility(R.id.today_widget_fed, View.GONE)
    for (slot in ROWS) views.setViewVisibility(slot.row, View.GONE)

    val snapshot = parse(widgetData.getString(DATA_KEY, null))
    val now = System.currentTimeMillis()
    if (snapshot == null) {
      showMessage(views, context.getString(R.string.today_widget_open))
      return views
    }
    // The app's language decides the direction (Hebrew in the app reads
    // right to left on an English phone); children inherit it. A text
    // takes its direction from its first letter, so in right to left each
    // starts with a right-to-left mark: "Dana · 08:10" stays in order.
    val rtl = snapshot.optBoolean("rtl")
    views.setInt(
        R.id.today_widget_root,
        "setLayoutDirection",
        if (rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR,
    )
    val say: (String) -> String = if (rtl) { text -> RLM + text } else { text -> text }
    views.setTextViewText(
        R.id.today_widget_title,
        say(snapshot.optString("title").ifEmpty { context.getString(R.string.today_widget_title) }),
    )
    if (now >= snapshot.optLong("until", 0L)) {
      showMessage(
          views,
          say(snapshot.optString("stale").ifEmpty { context.getString(R.string.today_widget_open) }),
      )
      return views
    }
    if (snapshot.optString("state") != "ok") {
      showMessage(views, say(snapshot.optString("message")))
      return views
    }

    views.setViewVisibility(R.id.today_widget_message, View.GONE)
    val summary = snapshot.optString("summary")
    if (summary.isNotEmpty()) {
      views.setTextViewText(R.id.today_widget_summary, say(summary))
      views.setViewVisibility(R.id.today_widget_summary, View.VISIBLE)
    }

    val rows = snapshot.optJSONArray("rows")
    val count = minOf(rows?.length() ?: 0, rowsThatFit(manager, widgetId))
    var fed: JSONObject? = null
    for (i in 0 until (rows?.length() ?: 0)) {
      val row = rows!!.optJSONObject(i) ?: continue
      val at = row.optLong("at")
      if (i < count) drawRow(context, views, ROWS[i], row, at, now, say)
      if (canFeed(row, at, now) && (fed == null || at < fed.optLong("at"))) fed = row
    }
    if (fed != null) {
      views.setTextViewText(R.id.today_widget_fed, say(fed.optString("fed")))
      views.setViewVisibility(R.id.today_widget_fed, View.VISIBLE)
      views.setOnClickPendingIntent(
          R.id.today_widget_fed,
          HomeWidgetBackgroundIntent.getBroadcast(
              context,
              Uri.parse("wegotpets-widget://fed?row=" + Uri.encode(fed.optString("key"))),
          ),
      )
    }
    return views
  }

  private fun drawRow(
      context: Context,
      views: RemoteViews,
      slot: RowSlot,
      row: JSONObject,
      at: Long,
      now: Long,
      say: (String) -> String,
  ) {
    val status = row.optString("status")
    val late = status == "todo" && now >= at
    views.setViewVisibility(slot.row, View.VISIBLE)
    views.setTextViewText(slot.title, say(row.optString("title")))
    views.setTextViewText(slot.line, say(row.optString("line")))
    views.setImageViewResource(
        slot.dot,
        when {
          status == "done" -> R.drawable.today_widget_dot_done
          status == "skipped" -> R.drawable.today_widget_dot_skipped
          late -> R.drawable.today_widget_dot_late
          else -> R.drawable.today_widget_dot_todo
        },
    )
    views.setTextColor(
        slot.line,
        context.getColor(
            when {
              late -> R.color.today_widget_coral_dark
              status == "done" -> R.color.today_widget_sage_deep
              status == "skipped" -> R.color.today_widget_neutral_deep
              else -> R.color.today_widget_brown
            },
        ),
    )
  }

  private fun showMessage(views: RemoteViews, text: String) {
    views.setTextViewText(R.id.today_widget_message, text)
    views.setViewVisibility(R.id.today_widget_message, View.VISIBLE)
  }

  /** A meal still to do, due within [FED_LEAD_MILLIS] or late (todayWidgetFedLead in Dart). */
  private fun canFeed(row: JSONObject, at: Long, now: Long): Boolean =
      row.optString("status") == "todo" && row.has("done") && at - FED_LEAD_MILLIS <= now

  /** About 28 dp a row under a 60 dp header; all four when the launcher does not say. */
  private fun rowsThatFit(manager: AppWidgetManager, widgetId: Int): Int {
    val height = manager.getAppWidgetOptions(widgetId)
        .getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
    if (height <= 0) return ROWS.size
    return ((height - 60) / 28).coerceIn(1, ROWS.size)
  }

  private fun parse(text: String?): JSONObject? {
    if (text.isNullOrEmpty()) return null
    return try {
      JSONObject(text).takeIf { it.optInt("v") == 1 }
    } catch (e: org.json.JSONException) {
      null
    }
  }

  private class RowSlot(val row: Int, val dot: Int, val title: Int, val line: Int)

  companion object {
    /** todayWidgetDataKey in Dart. */
    private const val DATA_KEY = "today_widget"

    private const val FED_LEAD_MILLIS = 60L * 60L * 1000L
    private const val RLM = "\u200F"

    private val ROWS =
        listOf(
            RowSlot(
                R.id.today_widget_row1,
                R.id.today_widget_row1_dot,
                R.id.today_widget_row1_title,
                R.id.today_widget_row1_line,
            ),
            RowSlot(
                R.id.today_widget_row2,
                R.id.today_widget_row2_dot,
                R.id.today_widget_row2_title,
                R.id.today_widget_row2_line,
            ),
            RowSlot(
                R.id.today_widget_row3,
                R.id.today_widget_row3_dot,
                R.id.today_widget_row3_title,
                R.id.today_widget_row3_line,
            ),
            RowSlot(
                R.id.today_widget_row4,
                R.id.today_widget_row4_dot,
                R.id.today_widget_row4_title,
                R.id.today_widget_row4_line,
            ),
        )
  }
}
