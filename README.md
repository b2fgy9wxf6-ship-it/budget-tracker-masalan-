# Masalan Family Budget Tracker

An offline-first Flutter family budget tracker using Papua New Guinea Kina (K).

## Features
- Blue Material 3 interface
- PIN gate; PIN hash stored using the platform secure-storage facility
- On-device SQLite records for income, expenses, savings and debt repayments
- Available balance calculation (income minus expenses and savings deposits)
- Outstanding debt balance with a K100-per-fortnight repayment action
- No network access required for normal app use

## Important debt behaviour
The app does not initiate bank transfers or silently deduct money. Set the outstanding debt balance, then tap **Record K100 fortnightly repayment** when the payment has actually been made. The app records up to K100 (or the remaining balance if lower) and reduces the debt balance.

## Build using GitHub Actions
1. Create or open the repository `b2fgy9wxf6-ship-it/budget-tracker-masalan-`.
2. Upload the contents of this project to the repository root and commit them to `main` (or `master`).
3. Open **Actions** in GitHub and enable workflows if prompted.
4. Run **Build Android APK**. Download the `masalan-family-budget-tracker-android-apk` artifact from the completed run.
5. Run **Build iOS app (unsigned)** on a macOS runner. It produces an unsigned `Runner.app` artifact for later signing.

The workflows generate the native Android/iOS platform scaffolding with `flutter create` during the build. This keeps the repository compact while allowing both targets to be built from the same Dart source.

## iPhone distribution note
The iOS workflow deliberately uses `--no-codesign`. The resulting app is **not directly installable** on an iPhone. Installation requires signing and provisioning. A free Apple account can be used for limited personal-device development signing through Xcode, generally with short-lived provisioning; TestFlight, Ad Hoc distribution and App Store distribution require Apple Developer Program membership. A signed IPA workflow can be added when a signing method and Apple credentials are available. Never commit signing certificates, private keys, or passwords to the repository; store them as protected GitHub Actions secrets.

## Local development
Install Flutter stable, then run:

```bash
flutter create --platforms=android,ios .
flutter pub get
flutter run
```

## Privacy and backup
All budget entries are stored in the app's local SQLite database. There is currently no cloud sync or in-app export/restore feature. Uninstalling the app or clearing its data may delete records. Add a tested encrypted backup/export feature before relying on the app as the only copy of important financial records.
