package com.taqwapath.taqwapath_mobile.adhan

data class AdhanAlarmSpec(
    val id: Int,
    val timeMillis: Long,
    val payload: String,
    val title: String,
    val body: String,
    val soundKey: String,
    val vibrateOnly: Boolean,
    val vibrateWithSound: Boolean,
    val bypassSilent: Boolean,
    val asAlarm: Boolean,
)

