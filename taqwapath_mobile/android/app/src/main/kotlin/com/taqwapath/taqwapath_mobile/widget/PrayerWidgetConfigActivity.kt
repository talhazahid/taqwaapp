package com.taqwapath.taqwapath_mobile.widget

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.RadioGroup
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.widget.SwitchCompat
import com.taqwapath.taqwapath_mobile.R

class PrayerWidgetConfigActivity : AppCompatActivity() {
    private var appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.prayer_widget_config)

        appWidgetId = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        // If the user backs out, the host should treat configuration as cancelled.
        setResult(
            RESULT_CANCELED,
            Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId),
        )

        val btnClose = findViewById<View>(R.id.btn_close)
        val btnSave = findViewById<View>(R.id.btn_save)

        val switchDayNight = findViewById<SwitchCompat>(R.id.switch_day_night)
        val radioBg = findViewById<RadioGroup>(R.id.radio_bg)
        val radioText = findViewById<RadioGroup>(R.id.radio_text)
        val radioTransparency = findViewById<RadioGroup>(R.id.radio_transparency)

        val style = PrayerWidgetPrefs.getStyle(this, appWidgetId)
        switchDayNight.isChecked = style.dayNightMode

        radioBg.check(
            if (style.background == PrayerWidgetPrefs.BG_BLACK) R.id.rb_bg_black else R.id.rb_bg_white,
        )
        radioText.check(
            if (style.textColor == PrayerWidgetPrefs.TEXT_WHITE) R.id.rb_text_white else R.id.rb_text_black,
        )
        radioTransparency.check(
            when (style.transparency) {
                20 -> R.id.rb_trans_20
                40 -> R.id.rb_trans_40
                60 -> R.id.rb_trans_60
                80 -> R.id.rb_trans_80
                100 -> R.id.rb_trans_100
                else -> R.id.rb_trans_0
            },
        )

        fun updateManualGroupsEnabled() {
            val enabled = !switchDayNight.isChecked
            setEnabledRecursive(radioBg, enabled)
            setEnabledRecursive(radioText, enabled)
        }

        switchDayNight.setOnCheckedChangeListener { _, _ ->
            updateManualGroupsEnabled()
        }
        updateManualGroupsEnabled()

        btnClose.setOnClickListener {
            finish()
        }

        btnSave.setOnClickListener {
            val background =
                if (radioBg.checkedRadioButtonId == R.id.rb_bg_black) {
                    PrayerWidgetPrefs.BG_BLACK
                } else {
                    PrayerWidgetPrefs.BG_WHITE
                }

            val textColor =
                if (radioText.checkedRadioButtonId == R.id.rb_text_white) {
                    PrayerWidgetPrefs.TEXT_WHITE
                } else {
                    PrayerWidgetPrefs.TEXT_BLACK
                }

            val transparency =
                when (radioTransparency.checkedRadioButtonId) {
                    R.id.rb_trans_20 -> 20
                    R.id.rb_trans_40 -> 40
                    R.id.rb_trans_60 -> 60
                    R.id.rb_trans_80 -> 80
                    R.id.rb_trans_100 -> 100
                    else -> 0
                }

            PrayerWidgetPrefs.saveStyle(
                this,
                appWidgetId,
                PrayerWidgetPrefs.Style(
                    configured = true,
                    dayNightMode = switchDayNight.isChecked,
                    background = background,
                    textColor = textColor,
                    transparency = transparency,
                ),
            )

            // Apply immediately.
            WidgetDataHelper.refreshWidgets(this)

            setResult(
                RESULT_OK,
                Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId),
            )
            finish()
        }
    }

    private fun setEnabledRecursive(view: View, enabled: Boolean) {
        view.isEnabled = enabled
        view.alpha = if (enabled) 1f else 0.4f
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                setEnabledRecursive(view.getChildAt(i), enabled)
            }
        }
    }
}

