import 'dart:async';
import 'dart:io';

import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../core/constants/app_constants.dart';
import 'purchase_service.dart';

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

/// AppLovin MAX banners (tab bar and Name detail).
/// Off for Premium users, on unsupported platforms / tests, and until the
/// AppLovin SDK key and banner ad unit id are filled in [AppConfig].
class AdsService extends GetxService {
  AdsService(this._purchases, {bool? enabled, InterstitialPolicy? policy})
    : _enabled =
          enabled ??
          (AppConfig.adsEnabled &&
              AppConfig.appLovinSdkKey.isNotEmpty &&
              AppConfig.appLovinBannerAdUnitId.isNotEmpty &&
              !kIsWeb &&
              (Platform.isAndroid || Platform.isIOS)),
      policy = policy ?? InterstitialPolicy();

  /// Countries where ad consent law (GDPR etc.) applies. Without a consent
  /// form, users there get non-personalised ads only.
  static const Set<String> _consentCountries = {
    'AT', 'BE', 'BG', 'HR', 'CY', 'CZ', 'DK', 'EE', 'FI', 'FR', 'DE', 'GR',
    'HU', 'IE', 'IT', 'LV', 'LT', 'LU', 'MT', 'NL', 'PL', 'PT', 'RO', 'SK',
    'SI', 'ES', 'SE', 'IS', 'LI', 'NO', 'GB', 'CH',
  };

  final PurchaseService _purchases;
  final bool _enabled;
  final InterstitialPolicy policy;
  final Completer<bool> _ready = Completer<bool>();

  bool get showAds => _enabled && !_purchases.isPremium.value;

  /// Completes once the SDK is initialised: true if ads may load.
  Future<bool> get ready => _ready.future;

  /// Drives the "Privacy choices" row in Settings. There is no consent form
  /// with AppLovin yet (EEA/UK/CH users get non-personalised ads instead),
  /// so the row stays hidden.
  final RxBool privacyOptionsRequired = false.obs;

  Future<void> showPrivacyOptions() async {}

  Future<AdsService> init() async {
    if (!_enabled) {
      _ready.complete(false);
      return this;
    }
    bool ok = false;
    try {
      final MaxConfiguration? config = await AppLovinMAX.initialize(
        AppConfig.appLovinSdkKey,
      );
      if (config != null) {
        final String country = (config.countryCode ?? '').toUpperCase();
        if (_consentCountries.contains(country)) {
          AppLovinMAX.setHasUserConsent(false);
        }
        ok = true;
      }
    } catch (error) {
      debugPrint('Ads init failed: $error');
    }
    _ready.complete(ok);
    return this;
  }

  /// Call on every Swipe card swiped. Full-screen ads are off
  /// ([AppConfig.interstitialAdsEnabled]); this only keeps the count.
  void onSwipe() {
    if (!showAds || !AppConfig.interstitialAdsEnabled) return;
    policy.registerSwipe(DateTime.now());
  }
}
