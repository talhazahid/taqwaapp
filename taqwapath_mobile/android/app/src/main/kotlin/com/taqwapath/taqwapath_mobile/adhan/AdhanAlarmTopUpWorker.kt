package com.taqwapath.taqwapath_mobile.adhan

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs

/**
 * Periodically tops up Adhan alarms from the cached prayer calendar so alerts keep working
 * even if the app isn't opened for a long time.
 */
class AdhanAlarmTopUpWorker(
    appContext: Context,
    params: WorkerParameters,
) : Worker(appContext, params) {
    private val reason: String =
        params.inputData.getString(AdhanAlarmWorkScheduler.INPUT_REASON) ?: "unspecified"

    override fun doWork(): Result {
        val context = applicationContext
        val nowMillis = System.currentTimeMillis()

        try {
            if (!AdhanStorage.isUserUnlocked(context)) {
                Log.i(TAG, "Top-up deferred until user unlocks reason=$reason")
                return Result.retry()
            }

            // Clear stale records so the store doesn't grow forever.
            prunePastSchedules(context, nowMillis)

            val flutterPrefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)

            val notificationsEnabled = flutterPrefs.getBoolean(KEY_NOTIFICATIONS_ENABLED, true)
            if (!notificationsEnabled) {
                cancelAllStored(context)
                return Result.success()
            }

            val enabledMap = loadPrayerEnabledMap(flutterPrefs)
            cancelDisabledFromStore(context, enabledMap)

            if (enabledMap.values.none { it }) {
                return Result.success()
            }

            val soundKey = flutterPrefs.getString(KEY_SOUND_KEY, DEFAULT_SOUND_KEY) ?: DEFAULT_SOUND_KEY
            val bypassSilent = flutterPrefs.getBoolean(KEY_BYPASS_SILENT, false)
            val asAlarm = flutterPrefs.getBoolean(KEY_AS_ALARM, true)
            val vibrateWithSoundMap = loadVibrateWithSoundMap(flutterPrefs)

            val zone = ZoneId.systemDefault()
            val today = LocalDate.now(zone)
            val horizon = today.plusDays((SCHEDULE_DAYS_AHEAD - 1).toLong())
            val settings = loadSettings(flutterPrefs)
            val currentPrimary = buildPrimarySignature(settings)
            val currentFallback = buildFallbackSignature(settings)
            val cacheByYear = HashMap<Int, YearlyCache>(2)
            for (year in setOf(today.year, horizon.year)) {
                val cache =
                    loadMatchingYearlyCacheForYear(
                        prefs = flutterPrefs,
                        year = year,
                        currentPrimary = currentPrimary,
                        currentFallback = currentFallback,
                    )
                if (cache != null) {
                    cacheByYear[year] = cache
                }
            }
            if (cacheByYear.isEmpty()) {
                Log.w(TAG, "Top-up missing yearly cache reason=$reason")
                return Result.retry()
            }
            val timeLabelFormatter = DateTimeFormatter.ofPattern("h:mm a", Locale.getDefault())
            val isoLocalFormatter =
                DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US)
            var scheduledCount = 0

            for (offset in 0 until SCHEDULE_DAYS_AHEAD) {
                val date = today.plusDays(offset.toLong())
                val cache = cacheByYear[date.year] ?: continue
                val monthEntries = cache.months.optJSONArray(date.monthValue.toString()) ?: continue
                val dayEntry = findDayEntry(monthEntries, date.dayOfMonth) ?: continue
                val timings = dayEntry.optJSONObject("timings") ?: continue

                for (prayer in PRAYERS) {
                    if (enabledMap[prayer] != true) continue
                    val id = occurrenceId(prayer, date) ?: continue

                    val hourMinute = parseHourMinute(timings.optString(prayer, "")) ?: continue
                    val zoned = ZonedDateTime.of(
                        date,
                        LocalTime.of(hourMinute.first, hourMinute.second),
                        zone,
                    )
                    val timeMillis = zoned.toInstant().toEpochMilli()
                    if (timeMillis <= nowMillis) continue

                    val displayName =
                        if (prayer == "Dhuhr" && date.dayOfWeek == DayOfWeek.FRIDAY) {
                            "Jumu'ah"
                        } else {
                            prayer
                        }
                    val timeLabel = zoned.format(timeLabelFormatter)
                    val isoLocal = zoned.toLocalDateTime().format(isoLocalFormatter)

                    val payload = "adhan|$prayer|$timeLabel|${cache.locationLabel}|$isoLocal"
                    val spec = AdhanAlarmSpec(
                        id = id,
                        timeMillis = timeMillis,
                        payload = payload,
                        title = "Salah Reminder",
                        body = "It is time for $displayName",
                        soundKey = soundKey,
                        vibrateOnly = false,
                        vibrateWithSound = vibrateWithSoundMap[prayer] == true,
                        bypassSilent = bypassSilent,
                        asAlarm = asAlarm,
                    )
                    AdhanAlarmScheduler.schedule(context, spec)
                    scheduledCount += 1
                }
            }

            Log.i(
                TAG,
                "Top-up completed reason=$reason scheduled=$scheduledCount horizonDays=$SCHEDULE_DAYS_AHEAD",
            )
            return Result.success()
        } catch (t: Throwable) {
            // Best-effort: retry later. If the OS is restricting background, alarms already scheduled still fire.
            Log.w(TAG, "Top-up failed reason=$reason", t)
            return Result.retry()
        }
    }

    private fun prunePastSchedules(context: Context, nowMillis: Long) {
        val cutoff = nowMillis - 60_000L
        val specs = AdhanAlarmStore.loadAll(context)
        for (spec in specs) {
            if (spec.timeMillis < cutoff) {
                // Cancelling is safe even after the alarm fired; it also clears native stores.
                AdhanAlarmScheduler.cancel(context, spec.id)
            }
        }
    }

    private fun cancelAllStored(context: Context) {
        val specs = AdhanAlarmStore.loadAll(context)
        for (spec in specs) {
            AdhanAlarmScheduler.cancel(context, spec.id)
        }
    }

    private fun cancelDisabledFromStore(
        context: Context,
        enabledMap: Map<String, Boolean>,
    ) {
        val disabledIndexes = HashSet<Int>()
        for (entry in enabledMap.entries) {
            if (entry.value) continue
            val index = PRAYER_INDEX[entry.key] ?: continue
            disabledIndexes.add(index)
        }
        if (disabledIndexes.isEmpty()) return

        val specs = AdhanAlarmStore.loadAll(context)
        for (spec in specs) {
            val index = spec.id % 10
            if (disabledIndexes.contains(index)) {
                AdhanAlarmScheduler.cancel(context, spec.id)
            }
        }
    }

    private fun loadPrayerEnabledMap(prefs: SharedPreferences): Map<String, Boolean> {
        val result = HashMap<String, Boolean>(PRAYERS.size)
        for (prayer in PRAYERS) {
            result[prayer] = prefs.getBoolean("flutter.taqwa.notify.$prayer", true)
        }
        return result
    }

    private fun loadVibrateWithSoundMap(prefs: SharedPreferences): Map<String, Boolean> {
        val result = HashMap<String, Boolean>(PRAYERS.size)
        for (prayer in PRAYERS) {
            result[prayer] = prefs.getBoolean("flutter.taqwa.notify.vibrate.$prayer", false)
        }
        return result
    }

    private data class CacheSettings(
        val city: String,
        val country: String,
        val method: Int,
        val school: Int,
        val methodSettings: String?,
        val latitude: Double?,
        val longitude: Double?,
    )

    private data class YearlyCache(
        val year: Int,
        val locationLabel: String,
        val signature: String,
        val fallbackSignature: String,
        val months: JSONObject,
    )

    private fun loadMatchingYearlyCacheForYear(
        prefs: SharedPreferences,
        year: Int,
        currentPrimary: String,
        currentFallback: String,
    ): YearlyCache? {
        // Prefer V2 (multi-entry) cache.
        val rawV2 = prefs.getString(KEY_YEARLY_V2, null)
        val fromV2 = rawV2?.let { parseYearlyV2(it, year, currentPrimary, currentFallback) }
        if (fromV2 != null) return fromV2

        // Legacy cache is a single entry.
        val rawV1 = prefs.getString(KEY_YEARLY_V1, null) ?: return null
        return parseYearlyEntry(rawV1, year, currentPrimary, currentFallback)
    }

    private fun parseYearlyV2(
        raw: String,
        year: Int,
        currentPrimary: String,
        currentFallback: String,
    ): YearlyCache? {
        val parsed = try {
            JSONTokener(raw).nextValue()
        } catch (_: Throwable) {
            return null
        }

        val entries: JSONArray =
            when (parsed) {
                is JSONArray -> parsed
                is JSONObject -> parsed.optJSONArray("entries") ?: JSONArray()
                else -> JSONArray()
            }
        for (i in 0 until entries.length()) {
            val entry = entries.optJSONObject(i) ?: continue
            val candidate = parseYearlyEntry(entry, year, currentPrimary, currentFallback)
            if (candidate != null) return candidate
        }
        return null
    }

    private fun parseYearlyEntry(
        raw: String,
        year: Int,
        currentPrimary: String,
        currentFallback: String,
    ): YearlyCache? {
        val entry = try {
            JSONObject(raw)
        } catch (_: Throwable) {
            return null
        }
        return parseYearlyEntry(entry, year, currentPrimary, currentFallback)
    }

    private fun parseYearlyEntry(
        entry: JSONObject,
        year: Int,
        currentPrimary: String,
        currentFallback: String,
    ): YearlyCache? {
        val entryYear = entry.optInt("year", -1)
        if (entryYear != year) return null
        val signature = entry.optString("signature", "")
        val fallbackSignature = entry.optString("fallbackSignature", "")
        if (!signaturesMatch(signature, fallbackSignature, currentPrimary, currentFallback)) {
            return null
        }
        val months = entry.optJSONObject("months") ?: return null
        val locationLabel = entry.optString("locationLabel", "")
        return YearlyCache(
            year = entryYear,
            locationLabel = locationLabel,
            signature = signature,
            fallbackSignature = fallbackSignature,
            months = months,
        )
    }

    private fun signaturesMatch(
        cachedPrimary: String,
        cachedFallback: String,
        currentPrimary: String,
        currentFallback: String,
    ): Boolean {
        return cachedPrimary == currentPrimary ||
            cachedPrimary == currentFallback ||
            cachedFallback == currentPrimary ||
            cachedFallback == currentFallback
    }

    private fun loadSettings(prefs: SharedPreferences): CacheSettings {
        val city = prefs.getString(KEY_CITY, DEFAULT_CITY) ?: DEFAULT_CITY
        val country = prefs.getString(KEY_COUNTRY, DEFAULT_COUNTRY) ?: DEFAULT_COUNTRY
        val method = prefs.getLong(KEY_METHOD, DEFAULT_METHOD.toLong()).toInt()
        val school = prefs.getLong(KEY_SCHOOL, DEFAULT_SCHOOL.toLong()).toInt()
        val methodSettings = prefs.getString(KEY_METHOD_SETTINGS, null)

        val rawLat = readFlutterDouble(prefs, KEY_LAT)
        val rawLng = readFlutterDouble(prefs, KEY_LNG)
        val coords =
            if (rawLat != null && rawLng != null && !isBogusCoords(rawLat, rawLng)) {
                Pair(rawLat, rawLng)
            } else {
                null
            }

        return CacheSettings(
            city = city,
            country = country,
            method = method,
            school = school,
            methodSettings = methodSettings,
            latitude = coords?.first,
            longitude = coords?.second,
        )
    }

    private fun isBogusCoords(latitude: Double, longitude: Double): Boolean {
        return abs(latitude - BOGUS_LAT) < 0.0001 && abs(longitude - BOGUS_LNG) < 0.0001
    }

    private fun readFlutterDouble(prefs: SharedPreferences, key: String): Double? {
        val raw = prefs.getString(key, null) ?: return null
        // shared_preferences stores doubles as String with a prefix.
        val value =
            if (raw.startsWith(DOUBLE_PREFIX)) {
                raw.substring(DOUBLE_PREFIX.length)
            } else {
                raw
            }
        return value.toDoubleOrNull()
    }

    private fun buildPrimarySignature(settings: CacheSettings): String {
        val lat = settings.latitude
        val lng = settings.longitude
        return if (lat != null && lng != null) {
            buildCoordsSignature(lat, lng, settings.method, settings.school, settings.methodSettings)
        } else {
            buildCitySignature(settings.city, settings.country, settings.method, settings.school, settings.methodSettings)
        }
    }

    private fun buildFallbackSignature(settings: CacheSettings): String {
        return buildCitySignature(
            settings.city,
            settings.country,
            settings.method,
            settings.school,
            settings.methodSettings,
        )
    }

    private fun buildCitySignature(
        city: String,
        country: String,
        method: Int,
        school: Int,
        methodSettings: String?,
    ): String {
        val cityKey = city.trim().lowercase(Locale.ROOT)
        val countryKey = country.trim().lowercase(Locale.ROOT)
        val suffix = methodSettingsSignatureSuffix(method, methodSettings)
        return "city:$cityKey|country:$countryKey|method:$method|school:$school$suffix"
    }

    private fun buildCoordsSignature(
        latitude: Double,
        longitude: Double,
        method: Int,
        school: Int,
        methodSettings: String?,
    ): String {
        val latKey = String.format(Locale.US, "%.4f", latitude)
        val lngKey = String.format(Locale.US, "%.4f", longitude)
        val suffix = methodSettingsSignatureSuffix(method, methodSettings)
        return "coords:$latKey,$lngKey|method:$method|school:$school$suffix"
    }

    private fun normalizeMethodSettings(raw: String?): String? {
        if (raw == null) return null
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        val parts = trimmed.split(",")
        return parts.joinToString(",") { part ->
            val v = part.trim()
            if (v.isEmpty()) "null" else v
        }
    }

    private fun methodSettingsSignatureSuffix(method: Int, methodSettings: String?): String {
        if (method != CUSTOM_METHOD_ID) return ""
        val normalized = normalizeMethodSettings(methodSettings) ?: return ""
        return "|methodSettings:$normalized"
    }

    private fun findDayEntry(entries: JSONArray, day: Int): JSONObject? {
        val target = day.toString().padStart(2, '0')
        for (i in 0 until entries.length()) {
            val entry = entries.optJSONObject(i) ?: continue
            val entryDay = entry.optString("day", "").padStart(2, '0')
            if (entryDay == target) return entry
        }
        return null
    }

    private fun parseHourMinute(raw: String): Pair<Int, Int>? {
        val clean = raw.trim().split(" ").firstOrNull() ?: return null
        if (!clean.contains(":")) return null
        val parts = clean.split(":")
        val hour = parts.getOrNull(0)?.toIntOrNull() ?: return null
        val minute = parts.getOrNull(1)?.toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return Pair(hour, minute)
    }

    private fun occurrenceId(prayer: String, date: LocalDate): Int? {
        val index = PRAYER_INDEX[prayer] ?: return null
        val dateKey = date.year * 10000 + date.monthValue * 100 + date.dayOfMonth
        return (dateKey * 10) + index
    }

    companion object {
        private const val TAG = "TaqwaAdhan"
        private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"

        private const val KEY_NOTIFICATIONS_ENABLED = "flutter.taqwa.notifications.enabled"

        private const val KEY_SOUND_KEY = "flutter.taqwa.adhan.sound"
        private const val DEFAULT_SOUND_KEY = "adhan_1"

        private const val KEY_BYPASS_SILENT = "flutter.taqwa.notifications.adhan.bypass_silent"
        private const val KEY_AS_ALARM = "flutter.taqwa.notifications.adhan.as_alarm"

        private const val KEY_CITY = "flutter.taqwa.city"
        private const val KEY_COUNTRY = "flutter.taqwa.country"
        private const val KEY_METHOD = "flutter.taqwa.method"
        private const val KEY_SCHOOL = "flutter.taqwa.school"
        private const val KEY_METHOD_SETTINGS = "flutter.taqwa.method.settings"
        private const val KEY_LAT = "flutter.taqwa.latitude"
        private const val KEY_LNG = "flutter.taqwa.longitude"

        private const val KEY_YEARLY_V2 = "flutter.taqwa.cached.prayer.yearly.v2"
        private const val KEY_YEARLY_V1 = "flutter.taqwa.cached.prayer.yearly"

        // shared_preferences stores doubles as String with this prefix.
        private const val DOUBLE_PREFIX = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBEb3VibGUu"

        private const val DEFAULT_CITY = "Karachi"
        private const val DEFAULT_COUNTRY = "Pakistan"
        private const val DEFAULT_METHOD = 3
        private const val DEFAULT_SCHOOL = 1
        private const val CUSTOM_METHOD_ID = 99

        private const val BOGUS_LAT = 8.8888888
        private const val BOGUS_LNG = 7.7777777

        // Keep this low enough to stay under Android's `max_alarms_per_uid` (commonly 500).
        // We schedule 5 prayers/day and multiple short fallback checks after each main alarm.
        private const val SCHEDULE_DAYS_AHEAD = 45

        private val PRAYERS = listOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")

        private val PRAYER_INDEX =
            mapOf(
                "Fajr" to 1,
                "Dhuhr" to 2,
                "Asr" to 3,
                "Maghrib" to 4,
                "Isha" to 5,
            )
    }
}
