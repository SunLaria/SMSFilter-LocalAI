package com.hebsmsfilter.app

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import kotlin.concurrent.thread

class MainActivity : Activity() {
    private lateinit var button: TextView
    private lateinit var status: TextView
    private lateinit var date: TextView
    private var available = false
    private var busy = false
    private val prefs by lazy { getSharedPreferences("app", MODE_PRIVATE) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.decorView.layoutDirection = View.LAYOUT_DIRECTION_RTL
        window.statusBarColor = Color.parseColor("#121733")
        window.navigationBarColor = Color.parseColor("#17295C")

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(24), dp(48), dp(24), dp(24))
            background = gradient(GradientDrawable.Orientation.TOP_BOTTOM, "#121733", "#17295C")
        }
        root.addView(label("חוסם ספאם", 34f, 1f, bold = true))
        root.addView(label("ההודעות נבדקות בטלפון ולא יוצאות ממנו", 14f, 0.7f))
        root.addView(View(this), LinearLayout.LayoutParams(0, 0, 1f))

        button = label("", 20f, 1f, bold = true).apply {
            gravity = Gravity.CENTER
            elevation = dp(12).toFloat()
            isClickable = true
            setOnClickListener { if (available) update() else check() }
        }
        val halo = FrameLayout(this).apply {
            background = oval(Color.argb(20, 255, 255, 255))
            addView(button, FrameLayout.LayoutParams(dp(188), dp(188), Gravity.CENTER))
        }
        root.addView(halo, LinearLayout.LayoutParams(dp(236), dp(236)))
        status = label("", 20f, 1f, bold = true)
        date = label("", 13f, 0.65f)
        root.addView(status, margins(top = 24))
        root.addView(date, margins(top = 6))
        root.addView(View(this), LinearLayout.LayoutParams(0, 0, 1f))

        val settings = label("⚙  הגדרות התראות", 17f, 1f, bold = true).apply {
            gravity = Gravity.CENTER
            isClickable = true
            setPadding(0, dp(16), 0, dp(16))
            background = rounded(Color.argb(30, 255, 255, 255))
            setOnClickListener {
                startActivity(
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                )
            }
        }
        root.addView(settings, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, -2))
        root.addView(label("הודעה חשודה תופיע כהתראה. רק אפליקציית ההודעות הראשית יכולה להעביר לזבל", 12f, 0.6f), margins(top = 10))
        setContentView(root)

        val wanted = mutableListOf(Manifest.permission.RECEIVE_SMS)
        if (Build.VERSION.SDK_INT >= 33) wanted.add(Manifest.permission.POST_NOTIFICATIONS)
        val missing = wanted.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isNotEmpty()) requestPermissions(missing.toTypedArray(), 1)
    }

    override fun onResume() {
        super.onResume()
        check()
    }

    private fun show(title: String, action: String, highlight: Boolean = false) {
        status.text = title
        button.text = action
        button.background =
            if (highlight) gradient(GradientDrawable.Orientation.TL_BR, "#FF9500", "#FF2D55", oval = true)
            else gradient(GradientDrawable.Orientation.TL_BR, "#4FA3FF", "#5C4DF2", oval = true)
        val updated = prefs.getString("modelDate", "").orEmpty()
        date.text = if (updated.isEmpty()) "מודל מובנה באפליקציה" else "עדכון אחרון: $updated"
    }

    private fun fetch(name: String): ByteArray {
        val connection = URL("${ModelStore.BASE_URL}/$name").openConnection() as HttpURLConnection
        connection.useCaches = false
        connection.connectTimeout = 10_000
        connection.readTimeout = 20_000
        try {
            check(connection.responseCode == 200)
            return connection.inputStream.use { it.readBytes() }
        } finally {
            connection.disconnect()
        }
    }

    private fun sha256(bytes: ByteArray) =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

    private fun background(title: String, work: () -> Unit) {
        if (busy) return
        busy = true
        show(title, "...")
        thread {
            val failed = runCatching(work).isFailure
            runOnUiThread {
                busy = false
                if (failed) show("אין חיבור. נסו שוב", "↻\nבדוק עדכון")
            }
        }
    }

    private fun check() = background("בודק עדכונים...") {
        val remote = JSONObject(String(fetch("version.json")))
        val current = sha256(ModelStore.bytes(this)) == remote.getString("sha256")
        runOnUiThread {
            available = !current
            if (current) show("המודל מעודכן", "✓\nבדוק עדכון") else show("יש עדכון חדש", "↓\nעדכן", highlight = true)
        }
    }

    /** רק מוריד. שום הודעה לא נשלחת */
    private fun update() = background("מוריד...") {
        val remote = JSONObject(String(fetch("version.json")))
        val bytes = fetch("model.bin")
        check(sha256(bytes) == remote.getString("sha256") && Classifier.from(bytes) != null)
        val temp = java.io.File(filesDir, "model.tmp")
        temp.writeBytes(bytes)
        check(temp.renameTo(ModelStore.downloaded(this)))
        prefs.edit().putString("modelDate", remote.getString("date")).apply()
        runOnUiThread {
            available = false
            show("המודל מעודכן", "✓\nבדוק עדכון")
        }
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    private fun label(value: String, size: Float, opacity: Float, bold: Boolean = false) = TextView(this).apply {
        text = value
        textSize = size
        alpha = opacity
        setTextColor(Color.WHITE)
        textAlignment = View.TEXT_ALIGNMENT_CENTER
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    private fun margins(top: Int) = LinearLayout.LayoutParams(-2, -2).apply { topMargin = dp(top) }

    private fun oval(color: Int) = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(color) }

    private fun rounded(color: Int) = GradientDrawable().apply { cornerRadius = dp(18).toFloat(); setColor(color) }

    private fun gradient(direction: GradientDrawable.Orientation, from: String, to: String, oval: Boolean = false) =
        GradientDrawable(direction, intArrayOf(Color.parseColor(from), Color.parseColor(to))).apply {
            if (oval) shape = GradientDrawable.OVAL
        }
}
