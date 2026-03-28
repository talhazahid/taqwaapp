package com.taqwapath.taqwapath_mobile.adhan

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.UserManager

object AdhanStorage {
    fun prefs(
        context: Context,
        name: String,
    ): SharedPreferences {
        val targetContext = deviceProtectedContext(context)
        maybeMigrateSharedPreferences(context, targetContext, name)
        return targetContext.getSharedPreferences(name, Context.MODE_PRIVATE)
    }

    fun isUserUnlocked(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return true
        return try {
            val userManager = context.getSystemService(UserManager::class.java)
            userManager?.isUserUnlocked ?: true
        } catch (_: Throwable) {
            true
        }
    }

    private fun deviceProtectedContext(context: Context): Context {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return context
        return try {
            context.createDeviceProtectedStorageContext() ?: context
        } catch (_: Throwable) {
            context
        }
    }

    private fun maybeMigrateSharedPreferences(
        sourceContext: Context,
        targetContext: Context,
        name: String,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        if (sourceContext === targetContext) return
        if (!isUserUnlocked(sourceContext)) return
        try {
            targetContext.moveSharedPreferencesFrom(sourceContext, name)
        } catch (_: Throwable) {
            // Best-effort migration from credential-protected storage.
        }
    }
}
