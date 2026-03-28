package com.taqwapath.taqwapath_mobile.adhan

import android.content.Context
import org.json.JSONObject

/**
 * Persists scheduled Adhan alarms so they can be restored after a reboot / app update
 * without requiring Flutter to be running.
 */
object AdhanAlarmStore {
    private const val PREFS_NAME = "taqwa.adhan.alarms"
    private const val KEY_IDS = "ids"
    private const val KEY_SPEC_PREFIX = "spec."
    private val lock = Any()

    fun upsert(context: Context, spec: AdhanAlarmSpec) {
        if (spec.id <= 0 || spec.timeMillis <= 0L) return
        synchronized(lock) {
            val prefs = AdhanStorage.prefs(context, PREFS_NAME)
            val ids = (prefs.getStringSet(KEY_IDS, emptySet()) ?: emptySet()).toMutableSet()
            ids.add(spec.id.toString())
            prefs.edit()
                .putStringSet(KEY_IDS, ids)
                .putString("$KEY_SPEC_PREFIX${spec.id}", encode(spec))
                .apply()
        }
    }

    fun remove(context: Context, id: Int) {
        if (id <= 0) return
        synchronized(lock) {
            val prefs = AdhanStorage.prefs(context, PREFS_NAME)
            val ids = (prefs.getStringSet(KEY_IDS, emptySet()) ?: emptySet()).toMutableSet()
            ids.remove(id.toString())
            prefs.edit()
                .putStringSet(KEY_IDS, ids)
                .remove("$KEY_SPEC_PREFIX$id")
                .apply()
        }
    }

    fun loadAll(context: Context): List<AdhanAlarmSpec> {
        synchronized(lock) {
            val prefs = AdhanStorage.prefs(context, PREFS_NAME)
            val ids = prefs.getStringSet(KEY_IDS, emptySet()) ?: emptySet()
            val result = ArrayList<AdhanAlarmSpec>(ids.size)
            for (rawId in ids) {
                val id = rawId.toIntOrNull() ?: continue
                val json = prefs.getString("$KEY_SPEC_PREFIX$id", null) ?: continue
                val spec = decode(json) ?: continue
                result.add(spec)
            }
            return result
        }
    }

    fun prunePast(context: Context, nowMillis: Long) {
        val cutoff = nowMillis - 60_000L
        synchronized(lock) {
            val specs = loadAll(context)
            for (spec in specs) {
                if (spec.timeMillis < cutoff) {
                    remove(context, spec.id)
                }
            }
        }
    }

    private fun encode(spec: AdhanAlarmSpec): String {
        val obj = JSONObject()
        obj.put("id", spec.id)
        obj.put("timeMillis", spec.timeMillis)
        obj.put("payload", spec.payload)
        obj.put("title", spec.title)
        obj.put("body", spec.body)
        obj.put("soundKey", spec.soundKey)
        obj.put("vibrateOnly", spec.vibrateOnly)
        obj.put("vibrateWithSound", spec.vibrateWithSound)
        obj.put("bypassSilent", spec.bypassSilent)
        obj.put("asAlarm", spec.asAlarm)
        return obj.toString()
    }

    private fun decode(json: String): AdhanAlarmSpec? {
        return try {
            val obj = JSONObject(json)
            AdhanAlarmSpec(
                id = obj.optInt("id", -1),
                timeMillis = obj.optLong("timeMillis", -1L),
                payload = obj.optString("payload", ""),
                title = obj.optString("title", ""),
                body = obj.optString("body", ""),
                soundKey = obj.optString("soundKey", "adhan_1"),
                vibrateOnly = obj.optBoolean("vibrateOnly", false),
                vibrateWithSound = obj.optBoolean("vibrateWithSound", false),
                bypassSilent = obj.optBoolean("bypassSilent", false),
                asAlarm = obj.optBoolean("asAlarm", true),
            ).let { spec ->
                if (spec.id <= 0 || spec.timeMillis <= 0L) null else spec
            }
        } catch (_: Exception) {
            null
        }
    }
}
