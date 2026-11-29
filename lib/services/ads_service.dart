import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// AdMob identifiers.
///
/// The app ID is also declared in `AndroidManifest.xml`
/// (`com.google.android.gms.ads.APPLICATION_ID`); keep the two in sync.
class AdUnits {
  AdUnits._();

  /// AdMob app ID (ZipFast).
  static const appId = 'ca-app-pub-4400173019354346~7131341860';

  /// The real banner ad unit. Only used in release builds.
  static const bannerRelease = 'ca-app-pub-4400173019354346/9123080380';

  /// Google's official test banner unit for ADAPTIVE banners (the fixed-size one is
  /// `…/6300978735`). AdMob policy forbids clicking your own live ads (risk of an
  /// account ban), so debug builds always show test ads.
  static const bannerTest = 'ca-app-pub-3940256099942544/9214589741';

  /// `--dart-define=ZIPFAST_TEST_ADS=true` makes any build use test ads. The
  /// GitHub prerelease workflow sets it: those APKs are release builds, but
  /// testers must not generate live impressions or clicks.
  static const forceTestAds = bool.fromEnvironment('ZIPFAST_TEST_ADS');

  /// `--dart-define=ZIPFAST_DIAGNOSTICS=true` shows the "Ad status" row in Settings in a release
  /// build (the prerelease APK), so a missing ad can be explained without adb.
  static const diagnostics = bool.fromEnvironment('ZIPFAST_DIAGNOSTICS');

  static String banner({required bool debug}) =>
      (debug || forceTestAds) ? bannerTest : bannerRelease;
}

/// Starts the Google Mobile Ads SDK the way Google requires:
///
///  1. ask for consent first (User Messaging Platform: GDPR / EEA, UK, US states),
///  2. only then initialize the SDK and allow ad requests.
///
/// Banner widgets watch [ready] and show nothing until it is true, so users who
/// decline consent (or whose region needs none until decided) never trigger ad
/// requests. Off Android everything is a no-op.
class AdsService {
  AdsService._();

  /// A fresh instance for tests (the app uses [instance]).
  @visibleForTesting
  AdsService.forTesting();
  static final AdsService instance = AdsService._();

  /// Whether ads are supported here (Android). Tests can replace it.
  static bool Function() isSupported = () => !kIsWeb && Platform.isAndroid;

  /// True once consent allows ad requests and the SDK has been initialized.
  final ValueNotifier<bool> ready = ValueNotifier(false);

  /// True when the app must offer an "Ad privacy settings" entry (UMP rule).
  final ValueNotifier<bool> privacyOptionsRequired = ValueNotifier(false);

  /// Human-readable state of the ads pipeline, for the "Ad status" row shown in test
  /// builds (and the log), so "no ads" can be diagnosed without adb.
  final ValueNotifier<String> status = ValueNotifier('Ads: not started');

  void report(String message) {
    status.value = message;
    debugPrint('ZipFast ads: $message');
  }

  bool _started = false;

  /// Pauses before each retry when the consent request itself failed (no network at launch).
  /// Overridable so tests do not wait.
  @visibleForTesting
  static List<Duration> retryDelays = const [
    Duration(seconds: 20),
    Duration(seconds: 60),
    Duration(seconds: 120),
  ];

  /// Replaces one consent + init attempt in tests. Returns true if the consent request failed.
  @visibleForTesting
  Future<bool> Function()? attemptOverride;

  Future<void> initialize() async {
    if (_started) return;
    if (!isSupported()) {
      report('Ads: not supported on this platform');
      return;
    }
    _started = true;
    // A transient network error while asking for consent used to leave ads off for the whole
    // session. Retry the request (only when it FAILED: a declined consent is not retried, so
    // the form is never shown again behind the user's back).
    for (var attempt = 0; attempt <= retryDelays.length; attempt++) {
      if (attempt > 0) {
        final delay = retryDelays[attempt - 1];
        report('Ads: consent request failed, retrying in ${delay.inSeconds}s');
        await Future<void>.delayed(delay);
      }
      final failed = await (attemptOverride ?? _attempt)();
      if (ready.value || !failed) return;
    }
  }

  /// One consent + SDK-init attempt. Returns true if the consent request itself failed.
  Future<bool> _attempt() async {
    report('Ads: asking for consent…');
    var requestFailed = false;
    try {
      final done = Completer<void>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () async {
          await ConsentForm.loadAndShowConsentFormIfRequired((_) {
            if (!done.isCompleted) done.complete();
          });
        },
        (error) {
          requestFailed = true;
          report('Ads: consent info update failed (${error.errorCode}): ${error.message}');
          if (!done.isCompleted) done.complete(); // offline etc.: fall back to stored consent
        },
      );
      // A consent form that never reports back must not block ads forever.
      await done.future.timeout(const Duration(seconds: 15), onTimeout: () {
        requestFailed = true;
        report('Ads: consent step timed out, continuing');
      });
      await _refresh();
    } catch (e) {
      // Ads are optional; never let them break the app.
      report('Ads: initialization failed: $e');
      requestFailed = true;
    }
    return requestFailed;
  }

  /// Opens the consent form again so the user can change their choice.
  Future<void> showPrivacyOptions() async {
    if (!isSupported()) return;
    final done = Completer<void>();
    await ConsentForm.showPrivacyOptionsForm((_) {
      if (!done.isCompleted) done.complete();
    });
    await done.future;
    await _refresh();
  }

  Future<void> _refresh() async {
    privacyOptionsRequired.value =
        await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
            PrivacyOptionsRequirementStatus.required;
    final canRequest = await ConsentInformation.instance.canRequestAds();
    if (!ready.value && canRequest) {
      final init = await MobileAds.instance.initialize();
      final adapters = init.adapterStatuses.entries.map((e) => '${e.key}=${e.value.state.name}').join(', ');
      ready.value = true;
      report('Ads: SDK initialized ($adapters)');
    } else if (!canRequest) {
      report('Ads: consent does not allow ad requests (privacy options required: ${privacyOptionsRequired.value})');
    }
  }
}
