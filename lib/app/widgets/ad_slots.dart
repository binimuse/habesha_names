import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/constants/app_constants.dart';
import '../core/extensions/context_x.dart';
import '../services/ads_service.dart';
import '../services/analytics_service.dart';
import '../theme/app_dimens.dart';
import '../translations/locale_keys.dart';

bool _adsOn() =>
    Get.isRegistered<AdsService>() && Get.find<AdsService>().showAds;

/// Native-ad spacing for long lists: every 12 items, or 0 (no ad slots at
/// all) when ads are off or the user has Premium.
int nativeAdEvery() => AppConfig.nativeAdsEnabled && _adsOn() ? 12 : 0;

/// Adaptive banner (above the tab bar; bottom of Name detail). Collapses
/// when ads are off, the user has Premium, or no ad loaded.
class BannerAdSlot extends StatefulWidget {
  const BannerAdSlot({super.key, this.safeArea = true});

  /// Pad for the system nav bar. False when something sits below the banner.
  final bool safeArea;

  @override
  State<BannerAdSlot> createState() => _BannerAdSlotState();
}

class _BannerAdSlotState extends State<BannerAdSlot> {
  BannerAd? _ad;
  bool _loaded = false;

  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requested || !AppConfig.bannerAdsEnabled) return;
    if (!Get.isRegistered<AdsService>()) return;
    _requested = true;
    final int width = MediaQuery.sizeOf(context).width.truncate();
    unawaited(_load(Get.find<AdsService>(), width));
  }

  Future<void> _load(AdsService ads, int width) async {
    if (!await ads.ready || !mounted || !ads.showAds) return;
    final AnchoredAdaptiveBannerAdSize? s =
        await AdSize.getLargeAnchoredAdaptiveBannerAdSize(width);
    if (!mounted || s == null) return;
    final BannerAd banner = _ad = BannerAd(
      adUnitId: AdUnits.banner,
      size: s,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          final AnalyticsService? analytics = AnalyticsService.maybe;
          if (analytics != null) unawaited(analytics.adLoaded());
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, LoadAdError error) {
          debugPrint('Banner failed: ${error.code} ${error.message}');
          final AnalyticsService? analytics = AnalyticsService.maybe;
          if (analytics != null) {
            unawaited(
              analytics.adFailed(code: error.code, message: error.message),
            );
          }
          ad.dispose();
          if (identical(_ad, ad)) _ad = null;
        },
      ),
    );
    await banner.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final BannerAd? ad = _ad;
    if (!_loaded || ad == null || !_adsOn()) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      bottom: widget.safeArea,
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}

/// Native ad card for lists (template rendering, no platform code needed).
class NativeAdSlot extends StatefulWidget {
  const NativeAdSlot({super.key});

  @override
  State<NativeAdSlot> createState() => _NativeAdSlotState();
}

class _NativeAdSlotState extends State<NativeAdSlot> {
  NativeAd? _ad;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ad != null || !_adsOn()) return;
    _ad = NativeAd(
      adUnitId: AdUnits.native,
      request: const AdRequest(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.small,
        mainBackgroundColor: context.colors.surface,
        cornerRadius: AppRadius.card,
      ),
      listener: NativeAdListener(
        onAdLoaded: (_) => setState(() => _loaded = true),
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    )..load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final NativeAd? ad = _ad;
    if (!_loaded || ad == null || !_adsOn()) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          LocaleKeys.adLabel.tr,
          style: Theme.of(
            context,
          ).textTheme.labelSmall!.copyWith(color: context.palette.inkMuted),
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 90, maxHeight: 120),
            child: AdWidget(ad: ad),
          ),
        ),
      ],
    );
  }
}
