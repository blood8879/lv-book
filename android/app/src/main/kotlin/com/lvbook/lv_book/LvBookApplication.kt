package com.lvbook.lv_book

import android.app.Application
import com.google.firebase.analytics.FirebaseAnalytics

/**
 * Turns Google Analytics collection off as early as the app can (before the
 * Flutter engine and Dart start) when UMP's stored state from the last session
 * requires it; the same rule as Dart's holdCollectionAtStart
 * (lib/features/analytics/analytics_collection.dart):
 * - nothing stored yet (first install, or an update from 2.6.1, which may
 *   still have collection persisted as on): off;
 * - GDPR applies (IABTCF_gdprApplies = 1) without analytics consent
 *   (UMP_consentModeValues analytics digit 1, else TCF Purpose 1): off;
 * - otherwise (GDPR does not apply, or consent given): Firebase keeps its
 *   persisted state, so its automatic session events are not lost.
 * Dart turns collection on only when the usage-statistics switch is on and
 * UMP allows analytics.
 *
 * Only collection is switched; analytics_storage consent is never set to
 * denied here (that would make Firebase reset its data and upload a
 * cookieless first_open, quiet-noti QA B1).
 */
class LvBookApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        try {
            if (holdCollectionAtStart()) {
                FirebaseAnalytics.getInstance(this).setAnalyticsCollectionEnabled(false)
            }
        } catch (e: Throwable) {
            // No Firebase in this build (no google-services.json): nothing to do.
        }
    }

    private fun holdCollectionAtStart(): Boolean {
        val all = getSharedPreferences("${packageName}_preferences", MODE_PRIVATE).all
        val gdprApplies = all["IABTCF_gdprApplies"]?.toString()
        if (gdprApplies.isNullOrEmpty()) return true
        if (gdprApplies != "1") return false
        val mode = all["UMP_consentModeValues"]?.toString()
        if (mode != null && mode.length == 4) {
            if (mode[3] == '1') return false
            if (mode[3] == '2') return true
        }
        val purposes = all["IABTCF_PurposeConsents"]?.toString() ?: ""
        return !purposes.startsWith("1")
    }
}
