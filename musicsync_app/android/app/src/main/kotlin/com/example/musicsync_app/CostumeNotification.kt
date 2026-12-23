package com.example.musicsync_app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import com.ryanheise.audioservice.AudioService
import io.flutter.FlutterInjector
import org.json.JSONObject
import java.io.File

/**
 * Notificarea playerului, îmbrăcată în costumul țării: butoanele și pânza sunt desenate de Flutter
 * (costume_notification.dart, aceleași ornamente ca în aplicație) și salvate ca PNG; aici se scrie textul cu
 * fontul culturii (melodia se schimbă și când aplicația e în fundal, când Flutter nu mai poate desena).
 *
 * Cardul media al sistemului (Android 13+) nu acceptă butoane sau fonturi proprii, de aceea notificarea are
 * layoutul ei. Cine preferă cardul sistemului îl alege din „Alege Tema”.
 */
object CostumeNotification : AudioService.NotificationDecorator {
    private class Style(val dir: File, val foreground: Int, val typeface: Typeface?, val bold: Boolean) {
        private val images = HashMap<String, Bitmap?>()
        fun image(name: String): Bitmap? = images.getOrPut(name) { BitmapFactory.decodeFile(File(dir, "$name.png").path) }
    }

    @Volatile private var style: Style? = null
    @Volatile private var loaded = false

    private fun root(context: Context) = File(context.filesDir, "costume_notification")

    fun install(context: Context) {
        AudioService.notificationDecorator = this
        if (!loaded) load(context.applicationContext)
    }

    /** Stilul nou, scris de Flutter în [root]/style.json; notificarea se redesenează. */
    fun reload(context: Context) {
        load(context.applicationContext)
        AudioService.refreshNotification()
    }

    @Synchronized private fun load(context: Context) {
        loaded = true
        style = try {
            val j = JSONObject(File(root(context), "style.json").readText())
            if (!j.optBoolean("enabled", true)) null else {
                val font = j.optString("font")
                val face = if (font.isEmpty()) null else try {
                    Typeface.createFromAsset(context.assets, FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(font))
                } catch (_: RuntimeException) { null }
                Style(File(j.getString("dir")), j.getLong("foreground").toInt(), face, j.optBoolean("bold"))
            }
        } catch (_: Exception) {
            null // încă nu a fost desenat niciun costum: rămâne cardul sistemului
        }
    }

    override fun decorate(
        context: Context, builder: NotificationCompat.Builder, title: CharSequence?, subtitle: CharSequence?,
        art: Bitmap?, playing: Boolean, actions: List<NotificationCompat.Action>
    ): Boolean {
        if (!loaded) load(context.applicationContext)
        val s = style ?: return false
        if (s.image("bg_big") == null || s.image("play") == null) return false
        val song = title?.toString().orEmpty().ifBlank { "MusicSync" }
        val under = subtitle?.toString().orEmpty()
        val d = context.resources.displayMetrics
        // lățimea lăsată de sistem layoutului (cadrul notificării, iconița aplicației)
        val width = minOf(d.widthPixels, d.heightPixels) / d.density - 102f

        val small = RemoteViews(context.packageName, R.layout.costume_notification_small)
        small.setImageViewBitmap(R.id.costume_bg, s.image("bg_small"))
        // la un playlist (înapoi, pauză, înainte) „stop” rămâne doar în varianta deschisă, ca să încapă melodia
        val shown = if (actions.size > 2) actions.filter { it.title != "Stop" }.take(3) else actions
        small.setImageViewBitmap(R.id.costume_text, text(s, song, under, width - 56f - shown.size * 41f, 46f, 15f, 11.5f, 1, d.density))
        small.setContentDescription(R.id.costume_text, "$song, $under")
        buttons(small, s, shown, listOf(R.id.costume_b1, R.id.costume_b2, R.id.costume_b3))

        val big = RemoteViews(context.packageName, R.layout.costume_notification_big)
        big.setImageViewBitmap(R.id.costume_bg, s.image("bg_big"))
        big.setImageViewBitmap(R.id.costume_art, art?.let { rounded(it, (52 * d.density).toInt()) } ?: s.image("radio"))
        big.setImageViewBitmap(R.id.costume_text, text(s, song, under, width - 91f, 58f, 17f, 12.5f, 2, d.density))
        big.setContentDescription(R.id.costume_text, "$song, $under")
        buttons(big, s, actions.take(4), listOf(R.id.costume_b1, R.id.costume_b2, R.id.costume_b3, R.id.costume_b4))

        builder.clearActions() // sunt desenate în layout
        builder.setLargeIcon(null as Bitmap?) // și sigla
        builder.setSubText(null)
        builder.setCustomContentView(small)
        builder.setCustomBigContentView(big)
        builder.setStyle(NotificationCompat.DecoratedCustomViewStyle())
        builder.setCategory(NotificationCompat.CATEGORY_TRANSPORT)
        builder.setSilent(true)
        return true
    }

    private fun buttons(views: RemoteViews, s: Style, actions: List<NotificationCompat.Action>, ids: List<Int>) {
        ids.forEachIndexed { i, id ->
            val a = actions.getOrNull(i)
            val image = when (a?.title?.toString()) {
                "Play" -> "play"; "Pause" -> "pause"; "Stop" -> "stop"; "Next" -> "next"; "Previous" -> "prev"; else -> null
            }?.let { s.image(it) }
            if (a == null || image == null) {
                views.setViewVisibility(id, View.GONE)
            } else {
                views.setViewVisibility(id, View.VISIBLE)
                views.setImageViewBitmap(id, image)
                views.setContentDescription(id, a.title)
                views.setOnClickPendingIntent(id, a.actionIntent)
            }
        }
    }

    /** Melodia (cel mult [lines] rânduri) și, sub ea, postul de radio, centrate pe înălțime. */
    private fun text(s: Style, first: String, second: String, wDp: Float, hDp: Float, size: Float, sizeUnder: Float, lines: Int, density: Float): Bitmap {
        val w = (wDp.coerceAtLeast(80f) * density).toInt()
        val h = (hDp * density).toInt()
        fun paint(px: Float, alpha: Int) = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            typeface = s.typeface ?: Typeface.DEFAULT_BOLD
            isFakeBoldText = s.bold
            textSize = px * density
            color = s.foreground
            this.alpha = alpha
        }
        fun lay(t: String, p: TextPaint, max: Int) = StaticLayout.Builder.obtain(t, 0, t.length, p, w)
            .setAlignment(Layout.Alignment.ALIGN_NORMAL).setIncludePad(false).setMaxLines(max).setEllipsize(TextUtils.TruncateAt.END).build()
        val below = if (second.isBlank()) null else lay(second, paint(sizeUnder, 215), 1)
        var px = size
        var top = lay(first, paint(px, 255), lines)
        // un titlu lung: litere puțin mai mici, înainte de a fi tăiat
        while (px > size * .78f && (top.height + (below?.height ?: 0) > h || top.getEllipsisCount(top.lineCount - 1) > 0)) {
            px -= .7f
            top = lay(first, paint(px, 255), lines)
        }
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bitmap)
        c.translate(0f, ((h - top.height - (below?.height ?: 0)) / 2f).coerceAtLeast(0f))
        top.draw(c)
        if (below != null) { c.translate(0f, top.height.toFloat()); below.draw(c) }
        return bitmap
    }

    private fun rounded(src: Bitmap, size: Int): Bitmap {
        val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val side = minOf(src.width, src.height)
        val square = Bitmap.createScaledBitmap(Bitmap.createBitmap(src, (src.width - side) / 2, (src.height - side) / 2, side, side), size, size, true)
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = BitmapShader(square, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP) }
        Canvas(out).drawRoundRect(RectF(0f, 0f, size.toFloat(), size.toFloat()), size * .2f, size * .2f, p)
        return out
    }
}
