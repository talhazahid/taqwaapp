package com.taqwapath.taqwapath_mobile.widget

import org.json.JSONArray
import org.json.JSONObject
import java.time.Duration
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException
import java.util.Locale

data class PrayerWidgetPayload(
    val times: Map<String, ZonedDateTime>,
    val location: String,
    val timezone: String,
    val fetchedAt: ZonedDateTime?,
    val nextPrayer: NextPrayer,
    val dateLabels: DateLabels,
    val order: List<String>,
) {
    data class NextPrayer(val name: String, val time: ZonedDateTime)

    data class DateLabels(val gregorian: String, val hijri: String)

    companion object {
        private val UTC_ZONE = ZoneId.systemDefault()

        fun from(json: JSONObject): PrayerWidgetPayload? {
            val timesObject = json.optJSONObject("times") ?: return null
            val times = mutableMapOf<String, ZonedDateTime>()
            val keys = timesObject.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                val value = timesObject.optString(key, null)
                if (value != null) {
                    parseDateTime(value)?.let { times[key] = it }
                }
            }
            val nextObject = json.optJSONObject("next")
            val nextName = nextObject?.optString("name", "") ?: ""
            val nextTime = nextObject?.optString("time")?.let { parseDateTime(it) }
            if (nextTime == null) return null

            val dateObject = json.optJSONObject("date")
            val gregorian = dateObject?.optString("gregorian", "") ?: ""
            val hijri = dateObject?.optString("hijri", "") ?: ""

            val orderArray = json.optJSONArray("order")
            val order = orderArray?.let { toList(it) } ?: DEFAULT_ORDER

            val fetched = json.optString("fetchedAt", null)?.let { parseDateTime(it) }

            return PrayerWidgetPayload(
                times = times,
                location = json.optString("location", ""),
                timezone = json.optString("timezone", ""),
                fetchedAt = fetched,
                nextPrayer = NextPrayer(nextName, nextTime),
                dateLabels = DateLabels(gregorian, hijri),
                order = order.ifEmpty { DEFAULT_ORDER },
            )
        }

        private fun parseDateTime(raw: String): ZonedDateTime? {
            return try {
                ZonedDateTime.parse(raw)
            } catch (error: DateTimeParseException) {
                try {
                    LocalDateTime.parse(raw).atZone(UTC_ZONE)
                } catch (_: DateTimeParseException) {
                    null
                }
            }
        }

        private fun toList(array: JSONArray): List<String> {
            val result = mutableListOf<String>()
            for (i in 0 until array.length()) {
                result.add(array.optString(i, ""))
            }
            return result.filter { it.isNotEmpty() }
        }

        private val DEFAULT_ORDER = listOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")
    }
}

object PrayerWidgetFormatter {
    private val timeFormatter =
        DateTimeFormatter.ofPattern("h:mm a", Locale.getDefault())

    fun formatTime(time: ZonedDateTime): String {
        return time.withZoneSameInstant(ZoneId.systemDefault()).format(timeFormatter)
    }

    fun formatCountdown(duration: Duration): String {
        val safeSeconds = duration.seconds.coerceAtLeast(0)
        val hours = safeSeconds / 3600
        val minutes = (safeSeconds % 3600) / 60
        val seconds = safeSeconds % 60
        return String.format(Locale.getDefault(), "%02d:%02d:%02d", hours, minutes, seconds)
    }
}
