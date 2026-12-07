import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/constants/app_constants.dart';
import '../routes/app_pages.dart';
import 'purchase_service.dart';

/// Ad unit ids. Debug/profile builds always use Google's TEST ids; release
/// builds use the real AdMob ids below (falling back to test ids if empty).
abstract final class AdUnits {
  static bool get _ios => !kIsWeb && Platform.isIOS;

  /// Real AdMob banner unit (Android).
  static const String _androidBannerProd =
      'ca-app-pub-6653483120240574/5640840803';

  static String get banner {
    if (kReleaseMode && !_ios && _androidBannerProd.isNotEmpty) {
      return _androidBannerProd;
    }
    return _ios
        ? 'ca-app-pub-3940256099942544/2934735716'
        : 'ca-app-pub-3940256099942544/6300978111';
  }

  static String get interstitial => _ios
      ? 'ca-app-pub-3940256099942544/4411468910'
      : 'ca-app-pub-3940256099942544/1033173712';

  static String get native => _ios
      ? 'ca-app-pub-3940256099942544/3986624511'
      : 'ca-app-pub-3940256099942544/2247696110';
}

/// Interstitial frequency: after every [every] swipes, at most once per
/// [minGap]. If the gap hasn't passed yet, it waits for a later swipe.
class InterstitialPolicy {
  InterstitialPolicy({
    this.every = 25,
    this.minGap = const Duration(minutes: 3),
  });

  final int every;
  final Duration minGap;

  int _swipes = 0;
  DateTime? _lastShown;

  int get swipesSinceLast => _swipes;

  /// Counts a swipe; true when an interstitial should be shown now.
  bool registerSwipe(DateTime now) {
    _swipes++;
    if (_swipes < every) return false;
    final DateTime? last = _lastShown;
    return last == null || now.difference(last) >= minGap;
  }

  void markShown(DateTime now) {
    _swipes = 0;
    _lastShown = now;
  }
}

/// Native ad slots in long lists: one after every [every] items.
abstract final class AdInterleave {
  static int itemCount(int items, {int every = 12}) =>
      items + (every <= 0 ? 0 : items ~/ every);

  /// True if list position [i] is an ad.
  static bool isAd(int i, {int every = 12}) =>
      every > 0 && (i + 1) % (every + 1) == 0;

  /// Item index for a non-ad position.
  static int itemIndex(int i, {int every = 12}) =>
      every <= 0 ? i : i - (i + 1) ~/ (every + 1);
}

/// Banner (Name detail), native (lists) and interstitial (Swipe).
/// Disabled for Premium users and on unsupported platforms / tests.
class AdsService extends GetxService {
  AdsService(this._purchases, {bool? enabled, InterstitialPolicy? policy})
    : _enabled =
          enabled ??
          (AppConfig.adsEnabled &&
              !kIsWeb &&
              (Platform.isAndroid || Platform.isIOS)),
      policy = policy ?? InterstitialPolicy();

  /// Routes where an interstitial must never appear.
  static const Set<String> _quietRoutes = {Routes.match, Routes.matches};

  final PurchaseService _purchases;
  final bool _enabled;
  final InterstitialPolicy policy;
  InterstitialAd? _interstitial;
  final Completer<bool> _ready = Completer<bool>();

  bool get showAds => _enabled && !_purchases.isPremium.value;

  /// Completes once consent + SDK init are done: true if ads may load.
  Future<bool> get ready => _ready.future;

  /// True where the user must be able to change their ad consent (GDPR).
  /// Drives the "Privacy choices" row in Settings.
  final RxBool privacyOptionsRequired = false.obs;

  Future<void> _refreshPrivacyOptions() async {
    try {
      privacyOptionsRequired.value =
          await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (error) {
      debugPrint('Privacy options status: $error');
    }
  }

  /// Re-opens the consent form so the user can change their choice.
  Future<void> showPrivacyOptions() async {
    final Completer<void> done = Completer<void>();
    await ConsentForm.showPrivacyOptionsForm((FormError? e) {
      if (e != null) debugPrint('Privacy options: ${e.message}');
      if (!done.isCompleted) done.complete();
    });
    await done.future;
    await _refreshPrivacyOptions();
  }

  Future<AdsService> init() async {
    if (!_enabled) {
      _ready.complete(false);
      return this;
    }
    bool ok = false;
    try {
      await _gatherConsent();
      await _refreshPrivacyOptions();
      ok = await ConsentInformation.instance.canRequestAds();
      if (ok) {
        await MobileAds.instance.initialize();
        _loadInterstitial();
      }
    } catch (error) {
      debugPrint('Ads init failed: $error');
    }
    _ready.complete(ok);
    return this;
  }

  /// UMP consent (shown only where required, e.g. EEA/UK, and only once a
  /// message is set up in AdMob > Privacy & messaging). Never throws.
  Future<void> _gatherConsent() {
    final Completer<void> done = Completer<void>();
    void finish([String? error]) {
      if (error != null) debugPrint('Consent: $error');
      if (!done.isCompleted) done.complete();
    }

    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired(
        (FormError? e) => finish(e?.message),
      ),
      (FormError e) => finish(e.message),
    );
    return done.future.timeout(const Duration(seconds: 10), onTimeout: () {});
  }

  /// Call on every Swipe card swiped.
  void onSwipe() {
    if (!showAds || !AppConfig.interstitialAdsEnabled) return;
    final DateTime now = DateTime.now();
    if (!policy.registerSwipe(now)) return;
    if (_quietRoutes.contains(Get.currentRoute)) return;
    final InterstitialAd? ad = _interstitial;
    if (ad == null) return;
    _interstitial = null;
    policy.markShown(now);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        _loadInterstitial();
      },
    );
    ad.show();
  }

  void _loadInterstitial() {
    if (!showAds || !AppConfig.interstitialAdsEnabled) return;
    InterstitialAd.load(
      adUnitId: AdUnits.interstitial,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitial = ad,
        onAdFailedToLoad: (error) => debugPrint('Interstitial: $error'),
      ),
    );
  }

  @override
  void onClose() {
    _interstitial?.dispose();
    super.onClose();
  }
}
