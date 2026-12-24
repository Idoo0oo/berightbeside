package app.berightbeside.brb

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import java.io.File

class BrbPolaroidWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val widgetData = HomeWidgetPlugin.getData(context)
        val imagePath = widgetData.getString("polaroid_image_path", "") ?: ""
        val sender = widgetData.getString("polaroid_sender", "") ?: ""
        val caption = widgetData.getString("polaroid_caption", "") ?: ""
        val time = widgetData.getString("polaroid_time", "") ?: ""

        val bitmap = decodeSafeWidgetBitmap(imagePath, maxDimension = 512)

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_brb_polaroid).apply {
                if (bitmap != null) {
                    setImageViewBitmap(R.id.widget_polaroid_image, bitmap)
                    setViewVisibility(R.id.widget_polaroid_image, View.VISIBLE)
                    setViewVisibility(R.id.widget_empty_label, View.GONE)
                } else {
                    setViewVisibility(R.id.widget_polaroid_image, View.GONE)
                    setViewVisibility(R.id.widget_empty_label, View.VISIBLE)
                }

                val headerText = when {
                    sender.isNotBlank() && time.isNotBlank() -> "$sender · $time"
                    sender.isNotBlank() -> sender
                    else -> "brb! Polaroid"
                }
                setTextViewText(R.id.widget_sender_time, headerText)

                if (caption.isNotBlank()) {
                    setTextViewText(R.id.widget_caption, caption)
                    setViewVisibility(R.id.widget_caption, View.VISIBLE)
                } else {
                    setViewVisibility(R.id.widget_caption, View.GONE)
                }

                val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("brb://photo")
                )
                setOnClickPendingIntent(R.id.widget_root, pendingIntent)
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    /**
     * Downsamples bitmap before sending over RemoteViews Binder IPC to prevent
     * TransactionTooLargeException on high-DPI Android devices.
     */
    private fun decodeSafeWidgetBitmap(path: String, maxDimension: Int): Bitmap? {
        if (path.isBlank()) return null
        val file = File(path)
        if (!file.exists() || !file.isFile) return null
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.absolutePath, bounds)
            val width = bounds.outWidth
            val height = bounds.outHeight
            if (width <= 0 || height <= 0) return null

            var sampleSize = 1
            while ((width / sampleSize) > maxDimension || (height / sampleSize) > maxDimension) {
                sampleSize *= 2
            }

            val opts = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.RGB_565
            }
            BitmapFactory.decodeFile(file.absolutePath, opts)
        } catch (_: Throwable) {
            null
        }
    }
}
