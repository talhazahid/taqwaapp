package com.taqwapath.taqwapath_mobile.adhan

import android.content.Context
import androidx.work.Data
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequest
import androidx.work.OutOfQuotaPolicy
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import java.util.concurrent.TimeUnit

/**
 * Schedules periodic background work to keep the Adhan alarm window topped up.
 */
object AdhanAlarmWorkScheduler {
    private const val PERIODIC_WORK_NAME = "taqwa.adhan.topup.periodic"
    private const val ONE_TIME_WORK_NAME = "taqwa.adhan.topup.once"
    const val INPUT_REASON = "reason"

    fun ensureScheduled(context: Context) {
        val wm = WorkManager.getInstance(context)

        val periodic =
            PeriodicWorkRequest.Builder(
                AdhanAlarmTopUpWorker::class.java,
                12,
                TimeUnit.HOURS,
            ).addTag(PERIODIC_WORK_NAME)
                .build()
        wm.enqueueUniquePeriodicWork(
            PERIODIC_WORK_NAME,
            ExistingPeriodicWorkPolicy.KEEP,
            periodic,
        )

        enqueueImmediate(
            context = context,
            reason = "ensure_scheduled",
            replace = false,
        )
    }

    fun enqueueImmediate(
        context: Context,
        reason: String,
        replace: Boolean,
    ) {
        val wm = WorkManager.getInstance(context)
        val oneTime =
            OneTimeWorkRequest.Builder(AdhanAlarmTopUpWorker::class.java)
                .setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
                .setInputData(
                    Data.Builder()
                        .putString(INPUT_REASON, reason)
                        .build(),
                )
                .addTag(ONE_TIME_WORK_NAME)
                .build()
        wm.enqueueUniqueWork(
            ONE_TIME_WORK_NAME,
            if (replace) ExistingWorkPolicy.REPLACE else ExistingWorkPolicy.KEEP,
            oneTime,
        )
    }
}
