# Walja App Store submission

Recorded December 14, 2026, America/New_York.

Walja 1.0 build 21 was submitted to App Review at 5:59 AM. Apple confirmed "1 Item Submitted" and "Waiting for Review". Submission ID is 40192a7d-5e7c-4245-9bdf-7cdf6f1d02ff.

[Apple review submission](https://appstoreconnect.apple.com/apps/6821987438/distribution/reviewsubmissions/details/40192a7d-5e7c-4245-9bdf-7cdf6f1d02ff)

## Build and verification

- Source branch is release/walja-testflight-20261213. Build source is 920219ed21c3a5a285f8dd1bad59513e9720eadd.
- UI fixes are in 884e2ab762cb2d5ee7124b62483eba608014fdfc. Existing layout and weather improvements were retained.
- Codemagic build 6b1fc7ff5053483c726890fd successfully signed and uploaded App.ipa.
- Apple marked build 21 Validated and Ready to Submit. It is selected for App Store version 1.0.
- GitHub Actions run 49267120156 passed on iPhone and iPad simulators. Both launched Walja and captured its home screen. These are launch smoke checks, not exhaustive device testing.
- JavaScript smoke tests covered local favorites, missing coordinates, map fallback, partner dashboard, privacy dialog, canceling and confirming local-data deletion, and weather response handling.
- Screenshot artifacts remain in that Actions run. An iOS system notification overlays the iPhone image, so the existing store screenshots were retained.

## Privacy and release

User confirmed the diagnostic-data disclosure. It was saved and published in App Store Connect. Other Diagnostic Data is declared for App Functionality and Analytics, linked to identity and not used for tracking. Previously declared Coarse Location and Product Interaction were retained.

Automatic release after App Review is selected. Apple review approval and public availability are still pending. Rechecking Pricing and Availability redirected to Apple sign-in after submission, so current storefront availability was not verified.

Chat, reports and booking requests are local demonstrations. No real payment or reservation is made.

Apple upload succeeded with two forward-looking warnings for April 2027, requiring an iOS 15 minimum target and iOS 27 SDK. The current upload was accepted.

## Next continuation

Resume from the review submission above. Reauthenticate Apple if needed, verify Pricing and Availability, and respond to any review findings. Do not cancel or resubmit the accepted review request without a concrete need. Preserve build 20 and earlier history.
