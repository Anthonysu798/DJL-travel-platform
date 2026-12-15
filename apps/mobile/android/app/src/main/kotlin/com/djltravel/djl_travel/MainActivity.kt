package com.djltravel.djl_travel

import io.flutter.embedding.android.FlutterFragmentActivity

/**
 * The traveler app's one activity. A FlutterFragmentActivity: the Stripe
 * Android SDK (flutter_stripe card field and 3-D Secure) needs the support
 * fragment manager.
 *
 * System Back at a root tab (Explore, My Trips, Account) moves the app's task
 * to the background and never finishes the activity (PM decision 122, the
 * Android 12+ convention): reopening from the launcher returns to the same
 * tab, Explore ticket, results and session, with no black relaunch. Back
 * reaches the root along one of two paths, and both end here:
 *
 * - The system's own Back (nothing in the app holds Back, so the system
 *   plays its back-to-home preview, PM decision 116): the system asks the
 *   activity to finish when it does not move the task back itself, which
 *   becomes moving the task to the background.
 * - Flutter's Back with nothing left to close (SystemNavigator.pop): the
 *   FlutterFragment hands it to the activity's OnBackPressedDispatcher, whose
 *   default Back moves a root task to the background (Android 12+) or asks
 *   the activity to finish, which becomes moving the task to the background.
 *   (FlutterFragmentActivity has no popSystemNavigator to override.)
 *
 * Back inside the app (a sheet, a detail, Explore's results) never reaches
 * either path and is unchanged. Restoring state after the system kills the
 * process is a recorded gap.
 */
class MainActivity : FlutterFragmentActivity() {
  override fun finishAfterTransition() {
    if (isTaskRoot && !isFinishing) {
      moveTaskToBack(true)
      return
    }
    super.finishAfterTransition()
  }
}
