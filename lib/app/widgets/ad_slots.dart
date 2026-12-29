import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:startapp_sdk/startapp.dart';

import '../core/constants/app_constants.dart';
import '../services/ads_service.dart';
import '../services/analytics_service.dart';

bool _adsOn() =>
    Get.isRegistered<AdsService>() && Get.find<AdsService>().showAds;

/// Native-ad spacing for long lists: every 12 items, or 0 (no ad slots at
/// all) when ads are off or the user has Premium.
int nativeAdEvery() => AppConfig.nativeAdsEnabled && _adsOn() ? 12 : 0;

/// Start.io banner (above the tab bar; bottom of Name detail).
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
  StartAppBannerAd? _banner;

  @override
  void initState() {
    super.initState();
    if (!AppConfig.bannerAdsEnabled || !Get.isRegistered<AdsService>()) return;
    unawaited(_load(Get.find<AdsService>()));
  }

  Future<void> _load(AdsService ads) async {
    if (!await ads.ready || !mounted || !ads.showAds) return;
    try {
      final StartAppBannerAd banner = await StartAppSdk().loadBannerAd(
        StartAppBannerType.BANNER,
      );
      if (!mounted) {
        banner.dispose();
        return;
      }
      _logLoaded();
      setState(() => _banner = banner);
    } on StartAppException catch (error) {
      _logFailed('${error.message}');
    } catch (error) {
      _logFailed('$error');
    }
  }

  void _logLoaded() {
    final AnalyticsService? analytics = AnalyticsService.maybe;
    if (analytics != null) unawaited(analytics.adLoaded());
  }

  void _logFailed(String message) {
    debugPrint('Banner failed: $message');
    final AnalyticsService? analytics = AnalyticsService.maybe;
    if (analytics != null) {
      unawaited(analytics.adFailed(code: -1, message: message));
    }
  }

  @override
  Widget build(BuildContext context) {
    final StartAppBannerAd? banner = _banner;
    if (banner == null || !_adsOn()) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      bottom: widget.safeArea,
      child: Center(child: StartAppBanner(banner)),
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
