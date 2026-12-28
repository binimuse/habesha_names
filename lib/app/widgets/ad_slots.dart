import 'dart:async';

import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/constants/app_constants.dart';
import '../services/ads_service.dart';
import '../services/analytics_service.dart';

bool _adsOn() =>
    Get.isRegistered<AdsService>() && Get.find<AdsService>().showAds;

/// Native-ad spacing for long lists: every 12 items, or 0 (no ad slots at
/// all) when ads are off or the user has Premium.
int nativeAdEvery() => AppConfig.nativeAdsEnabled && _adsOn() ? 12 : 0;

/// AppLovin MAX adaptive banner (above the tab bar; bottom of Name detail).
/// Takes no space until an ad has loaded, and collapses when ads are off or
/// the user has Premium.
class BannerAdSlot extends StatefulWidget {
  const BannerAdSlot({super.key, this.safeArea = true});

  /// Pad for the system nav bar. False when something sits below the banner.
  final bool safeArea;

  @override
  State<BannerAdSlot> createState() => _BannerAdSlotState();
}

class _BannerAdSlotState extends State<BannerAdSlot> {
  bool _ready = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    if (!AppConfig.bannerAdsEnabled || !Get.isRegistered<AdsService>()) return;
    unawaited(_waitForSdk(Get.find<AdsService>()));
  }

  Future<void> _waitForSdk(AdsService ads) async {
    final bool ok = await ads.ready;
    if (mounted && ok) setState(() => _ready = true);
  }

  void _logLoaded() {
    final AnalyticsService? analytics = AnalyticsService.maybe;
    if (analytics != null) unawaited(analytics.adLoaded());
  }

  void _logFailed(MaxError error) {
    debugPrint('Banner failed: ${error.code.value} ${error.message}');
    final AnalyticsService? analytics = AnalyticsService.maybe;
    if (analytics != null) {
      unawaited(
        analytics.adFailed(code: error.code.value, message: error.message),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready || !_adsOn()) return const SizedBox.shrink();
    // The ad view has to be laid out to load, so it is built at full size
    // and clipped to zero height until the first ad arrives.
    return ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: _loaded ? 1 : 0,
        child: SafeArea(
          top: false,
          bottom: widget.safeArea,
          child: MaxAdView(
            adUnitId: AppConfig.appLovinBannerAdUnitId,
            adFormat: AdFormat.banner,
            listener: AdViewAdListener(
              onAdLoadedCallback: (_) {
                _logLoaded();
                if (mounted && !_loaded) setState(() => _loaded = true);
              },
              onAdLoadFailedCallback: (_, MaxError error) => _logFailed(error),
              onAdClickedCallback: (_) {},
              onAdExpandedCallback: (_) {},
              onAdCollapsedCallback: (_) {},
            ),
          ),
        ),
      ),
    );
  }
}

/// Slot for a native ad in long lists. Native ads are off
/// ([AppConfig.nativeAdsEnabled] is false, so [nativeAdEvery] returns 0 and
/// no slots are created); this renders nothing.
class NativeAdSlot extends StatelessWidget {
  const NativeAdSlot({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
