# GApps Toggle (Android app)

A minimal front end for the **Google Services Toggle** KernelSU module.
The app shows one Google G logo, one toggle, and a Quick Settings tile titled "GApps".
Discovery, package selection, and everything else are managed in the module's WebUI.

## Requirements
- Rooted device with KernelSU or KernelSU Next. Approve the `su` prompt on first use.
- The `google_services_toggle` module installed and working. Without it, the app and tile are disabled.
- Android 10 (API 29) or newer.

## Build
1. Open this folder in Android Studio (Ladybug or newer).
2. Sync Gradle. Change `applicationId` in `app/build.gradle.kts` if you publish it.
3. Build > Build APK(s), or Run on a device.

## Behavior
- Switch ON = Google services enabled. Switch OFF = disabled.
- Quick Settings tile: active when enabled, inactive when disabled, unavailable when the module is missing.
- Disabling needs a saved selection in the module WebUI first. If none exists, the app shows the module's message.
