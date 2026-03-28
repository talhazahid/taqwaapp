package com.taqwapath.taqwapath_mobile.adhan

import android.content.Context

/**
 * Persists (per-notification-id) delivery state so we can run a fallback check shortly after the
 * scheduled time and avoid duplicate delivery.
 *
 * This is intentionally native-only state: it must be readable from BroadcastReceivers/Services
 * without requiring the Flutter engine to be running.
 */
object AdhanReliabilityStore {
    private const val PREFS_NAME = "taqwa.adhan.reliability"
    private const val KEY_EXPECTED_PREFIX = "expected_time."
    private const val KEY_DELIVERED_PREFIX = "delivered_time."
    private const val KEY_DELIVERED_AT_PREFIX = "delivered_at."
    private val lock = Any()

    fun markScheduled(context: Context, id: Int, scheduledTimeMillis: Long) {
        if (id <= 0 || scheduledTimeMillis <= 0L) return
        synchronized(lock) {
            val prefs = AdhanStorage.prefs(context, PREFS_NAME)
            prefs.edit()
                .putLong("$KEY_EXPECTED_PREFIX$id", scheduledTimeMillis)
                .remove("$KEY_DELIVERED_PREFIX$id")
                .remove("$KEY_DELIVERED_AT_PREFIX$id")
                .apply()
        }
    }

    fun clear(context: Context, id: Int) {
        if (id <= 0) return
        synchronized(lock) {
            val prefs = AdhanStorage.prefs(context, PREFS_NAME)
            prefs.edit()
                .remove("$KEY_EXPECTED_PREFIX$id")
                .remove("$KEY_DELIVERED_PREFIX$id")
                .remove("$KEY_DELIVERED_AT_PREFIX$id")
                .apply()
        }
    }

    fun getExpectedTimeMillis(context: Context, id: Int): Long? {
        if (id <= 0) return null
        synchronized(lock) {
            val prefs = AdhanStorage.prefs(context, PREFS_NAME)
            val value = prefs.getLong("$KEY_EXPECTED_PREFIX$id", -1L)
            return if (value > 0L) value else null
        }
    }

    fun isExpected(context: Context, id: Int, scheduledTimeMillis: Long): Boolean {
        if (id <= 0 || scheduledTimeMillis <= 0L) return false
        val expected = getExpectedTimeMillis(context, id) ?: return false
        return expected == scheduledTimeMillis
    }

    fun isDelivered(context: Context, id: Int, scheduledTimeMillis: Long): Boolean {
        if (id <= 0 || scheduledTimeMillis <= 0L) return false
        synchronized(lock) {
            val prefs = AdhanStorage.prefs(context, PREFS_NAME)
            val deliveredFor = prefs.getLong("$KEY_DELIVERED_PREFIX$id", -1L)
            return deliveredFor == scheduledTimeMillis
        }
    }

    fun markDelivered(context: Context, id: Int, scheduledTimeMillis: Long, deliveredAtMillis: Long) {
        if (id <= 0 || scheduledTimeMillis <= 0L) return
        synchronized(lock) {
            val prefs = AdhanStorage.prefs(context, PREFS_NAME)
            prefs.edit()
                .putLong("$KEY_DELIVERED_PREFIX$id", scheduledTimeMillis)
                .putLong("$KEY_DELIVERED_AT_PREFIX$id", deliveredAtMillis)
                .apply()
        }
    }
}
