# Changelog

## Major Stable Update
- All v2.3.0 Changes
- Fixed critical bug in v2.3.0
- Added HotInstall mode for KernelSU, so users with supported KernelSU managers no longer need to reboot!
- Improved app reading stats from module
- App redesigned, and now indicates a progress indicator while switching status

## v2.3.0 (rolled back)
- Safer on OEM and AOSP-based ROMs. The safe list protects 13 more system, picker, and resource packages.
- App v2.0: Material 3 Expressive redesign, loading indicator while toggling, system dark mode only. The app makes no network connections.
## v2.2.9
- Adds in-manager update support (`updateJson`).
- A cached package-state query with no loaded snapshot returns "unknown", never "absent".

## v2.2.8
- Stable release.

## v2.2.7
- Handles valid empty package-list output.

## v2.2.6
- Every line of Package Manager output is validated. A malformed line rejects the result.

## v2.2.5
- A package is reported absent only from a fully validated full-package read.

## v2.2.4
- Inconclusive package queries return unknown, and the ownership record is kept.

## v2.2.3
- Atomic migration. Ownership is recorded before each disable.

## v2.2.2
- Uninstall keeps the recovery record if a restore fails.

## v2.2.1
- Explicit state format marker. Safe save chain in the WebUI.

## v2.2
- Restore touches only packages the module disabled. Failures and partial states are reported.

## v2.1
- Initial public release.

