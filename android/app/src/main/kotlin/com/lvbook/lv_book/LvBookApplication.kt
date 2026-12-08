package com.lvbook.lv_book

import android.app.Application
import com.google.firebase.analytics.FirebaseAnalytics

/**
 * Turns Google Analytics collection off as early as the app can (before the
 * Flutter engine and Dart start). A device updated from 2.6.1 may still have
 * collection persisted as on; in the EEA / UK / CH it must not collect before
 * UMP consent. Dart turns it back on only when the usage-statistics switch is
 * on and UMP allows analytics (lib/features/analytics/analytics_collection.dart),
 * so users outside those regions are back on right after the consent check.
 *
 * Only collection is switched; analytics_storage consent is never set to
 * denied here (that would make Firebase reset its data and upload a
 * cookieless first_open, quiet-noti QA B1).
 */
class LvBookApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        try {
            FirebaseAnalytics.getInstance(this).setAnalyticsCollectionEnabled(false)
        } catch (e: Throwable) {
            // No Firebase in this build (no google-services.json): nothing to do.
        }
    }
}
