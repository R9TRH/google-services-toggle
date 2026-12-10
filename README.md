# Google Services Toggle

**Turn Google Mobile Services off completely, and back on whenever you want.**

Google Services Toggle is a KernelSU module for LineageOS and Android ROMs that have Google apps (GApps) installed. It gives you one place to disable Google's background services and apps for privacy, then restore them unchanged when you need them, with no reboot.

> This project is not affiliated with or endorsed by Google.

---

## Why this exists

Custom ROMs are often built without Google services, but many users install GApps for convenience. Those packages then run in the background whether or not you use them. This module lets you decide when they run.

- **Disable everything Google-related** with a few taps, without uninstalling anything.
- **Restore Google services untouched** at any time. Nothing is deleted or modified, so your apps and data stay exactly as they were.
- **No reboot needed** to turn services back on.

---

## Features

- **Discover first:** The module scans your device for Google packages and shows them in a list. You review the list and choose what to manage.
- **Safe by design:** Essential system components are protected and never touched, including WebView, network stack, permission controller, and package installer.
- **Enable order:** When restoring, Google Services Framework (GSF) and Google Play services (GMS) are enabled first, to avoid dependency issues.
- **Survives reboots:** If Google services are disabled, the module re-applies that state at boot, in case a GApps update or OTA re-enabled them.
- **Clean removal:** Uninstalling the module re-enables everything it touched.
- **WebUI in English and Persian (فارسی)**, with right-to-left layout.
- **Optional companion app:** A minimal app with one toggle and a Quick Settings tile, titled "GApps".

---

## Warning

- Disabling GApps on ROMs that heavily depend on Google services (like OneUI and Pixel ROMs) may result in system features' breaks or in rare cases, bootloop. 

## Requirements

- A rooted device with **KernelSU** (preferred) or Magisk with a WebUI app
- Android OS (obviously) and Android 10+ for the optional companion app.

---

## Installation

1. Download `google_services_toggle_vX.X.zip` from the [Releases](https://github.com/R9TRH/google-services-toggle/releases) page.
2. Open **KernelSU** (or Magisk), go to **Modules**, and choose **Install from storage**.
3. Select the zip and confirm.
4. Reboot your device.

---

## Usage

### 1. Discover (required first step)

Open the module's WebUI and tap **Discover**. The module lists every Google-related package it finds on your device.

- Review the list. **All items are selected by default.**
- **Uncheck anything you rely on.** For example, if Google Dialer or Google Messages is your default phone or SMS app, uncheck it so calls and texts keep working.
- Tap **Save selection**.

Discovery is required before the module can disable anything. This ensures you always know exactly what will be turned off.

### 2. Disable

Tap **Disable Google services**. The selected packages are disabled for your user and stopped immediately.

### 3. Restore

Tap **Enable Google services**. The module enables Google Services Framework and Google Play services first, then the other selected packages. Restoring takes effect immediately, with no reboot. Some apps may need to be reopened before they resume normal behavior.

### Companion app (optional)

The GApps app adds a single switch and a Quick Settings tile for quicker and more convinent usage. It works only when the module is installed. The tile shows as unavailable if the module is missing.

You need to grant root access to the app so it can detect that required module is installed, and to be able to config it directly.

To add the tile, open Quick Settings, tap the edit icon, and drag **GApps** into your panel.

---

## What to expect when Google services are off

Disabling Google services is a significant change. Some features depend on them:

| Feature | Effect |
|---|---|
| Push notifications from many apps | Stop, because most apps use Google's messaging service |
| Play Integrity–dependent apps (some banking apps, games) | May refuse to run |
| Google Play Store | Cannot install or update apps while disabled |
| Google Maps and Google-based location | Stop working |
| Google Account sync (contacts, calendar) | Pauses until restored |

Your apps, data, and settings are not deleted. Everything comes back when you restore. 
**Note that Google Account's Contacts will disappear if you disable google services. have a local copy of your contacts.**

---

## Safety and privacy notes

- The module only uses Android's built-in package manager (`pm disable-user`). It does not delete files, edit system partitions, or change anything outside Google's packages.
- The module never touches the packages in its safe list. Check `module/exclude.txt` to see what is protected.
- Everything runs locally on your device. The module and the app make no network connections.

---

## Troubleshooting

- **"Run Discover and save a selection first."** You need to complete the Discover step before disabling.
- **The app or tile shows "Module required."** The module isn't installed or isn't active. Install it in KernelSU and reboot.
- **A specific app stopped working after disabling.** Re-enable Google services, then uncheck that app's package in Discover, save, and disable again.
- **Logs** are stored at `/data/adb/google_services_toggle/log.txt`.

---

## Reporting bugs

Your reports help a lot. Open an [issue](https://github.com/R9TRH/google-services-toggle/issues) and include:

- Your device model and ROM version
- KernelSU or KernelSU Next version
- What you did, what you expected, and what happened
- The contents of `log.txt`, if relevant

---

## Uninstalling

Remove the module from KernelSU and reboot. Uninstalling re-enables every Google package the module disabled.

---

## Credits

This module is built with help of Claude by Anthropic and ChatGPT Codex by OpenAI.
