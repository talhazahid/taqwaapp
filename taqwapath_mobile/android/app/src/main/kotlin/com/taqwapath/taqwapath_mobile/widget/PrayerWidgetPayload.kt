package com.taqwapath.taqwapath_mobile.widget

import org.json.JSONArray
import org.json.JSONObject
import java.time.DayOfWeek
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
        fun from(json: JSONObject): PrayerWidgetPayload? {
            val timezone = json.optString("timezone", "")
            val zoneId = resolveZoneId(timezone)

            val timesObject = json.optJSONObject("times") ?: return null
            val times = mutableMapOf<String, ZonedDateTime>()
            val keys = timesObject.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                val value = timesObject.optString(key, "")
                if (value.isNotEmpty()) {
                    parseDateTime(value, zoneId)?.let { times[key] = it }
                }
            }
            val orderArray = json.optJSONArray("order")
            val order = orderArray?.let { toList(it) } ?: DEFAULT_ORDER

            val next = computeNextPrayer(times, order, ZonedDateTime.now(zoneId)) ?: return null

            val dateObject = json.optJSONObject("date")
            val gregorian = dateObject?.optString("gregorian", "") ?: ""
            val hijri = dateObject?.optString("hijri", "") ?: ""

            val fetchedRaw = json.optString("fetchedAt", "")
            val fetched = if (fetchedRaw.isNotEmpty()) parseDateTime(fetchedRaw, zoneId) else null

            return PrayerWidgetPayload(
                times = times,
                location = json.optString("location", ""),
                timezone = timezone,
                fetchedAt = fetched,
                nextPrayer = next,
                dateLabels = DateLabels(gregorian, hijri),
                order = order.ifEmpty { DEFAULT_ORDER },
            )
        }

        fun fromCached(json: JSONObject): PrayerWidgetPayload? {
            val timezone = json.optString("timezone", "")
            val zoneId = resolveZoneId(timezone)

            val timesObject = json.optJSONObject("times") ?: return null
            val times = mutableMapOf<String, ZonedDateTime>()
            val keys = timesObject.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                val value = timesObject.optString(key, "")
                if (value.isNotEmpty()) {
                    parseDateTime(value, zoneId)?.let { times[key] = it }
                }
            }

            val order = DEFAULT_ORDER
            val next = computeNextPrayer(times, order, ZonedDateTime.now(zoneId)) ?: return null
            val fetchedRaw = json.optString("fetchedAt", "")
            val fetched = if (fetchedRaw.isNotEmpty()) parseDateTime(fetchedRaw, zoneId) else null

            return PrayerWidgetPayload(
                times = times,
                location = json.optString("locationLabel", ""),
                timezone = timezone,
                fetchedAt = fetched,
                nextPrayer = next,
                dateLabels = DateLabels("", ""),
                order = order,
            )
        }

        fun computeNextPrayer(
            times: Map<String, ZonedDateTime>,
            order: List<String>,
            now: ZonedDateTime = ZonedDateTime.now(),
        ): NextPrayer? {
            val resolvedOrder = order.ifEmpty { DEFAULT_ORDER }

            // Be resilient to stale data:
            // - If today's prayer time has already passed, consider the same prayer time "tomorrow".
            // - Pick the earliest resulting time after "now".
            var best: NextPrayer? = null
            for (name in resolvedOrder) {
                val base = times[name] ?: continue
                var candidate = base
                if (!candidate.isAfter(now)) {
                    // If the payload is stale by multiple days (e.g. device offline), keep adding
                    // days until we land in the future. This avoids negative widget countdowns.
                    val secondsBehind = Duration.between(candidate, now).seconds
                    val daysToAdd = secondsBehind / 86_400 + 1
                    candidate = candidate.plusDays(daysToAdd)
                }

                if (best == null || candidate.isBefore(best.time)) {
                    best = NextPrayer(name, candidate)
                }
            }

            return best ?: NextPrayer("Fajr", now.plusHours(6))
        }

        private fun resolveZoneId(timezone: String): ZoneId {
            val trimmed = timezone.trim()
            if (trimmed.isEmpty()) return ZoneId.systemDefault()
            return try {
                ZoneId.of(trimmed)
            } catch (_: Exception) {
                ZoneId.systemDefault()
            }
        }

        private fun parseDateTime(raw: String, zoneId: ZoneId): ZonedDateTime? {
            return try {
                ZonedDateTime.parse(raw)
            } catch (_: DateTimeParseException) {
                try {
                    LocalDateTime.parse(raw).atZone(zoneId)
                } catch (_: DateTimeParseException) {
                    null
                }
            } catch (_: Exception) {
                null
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

    fun formatPrayerName(name: String, time: ZonedDateTime?): String {
        if (name == "Dhuhr" && time?.dayOfWeek == DayOfWeek.FRIDAY) {
            return "Jumu'ah"
        }
        return name
    }

    fun formatCountdown(duration: Duration): String {
        val safeSeconds = duration.seconds.coerceAtLeast(0)
        val hours = safeSeconds / 3600
        val minutes = (safeSeconds % 3600) / 60
        val seconds = safeSeconds % 60
        return String.format(Locale.getDefault(), "%02d:%02d:%02d", hours, minutes, seconds)
    }
}
