import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/admob_service.dart';
import '../services/analytics_service.dart';
import '../theme/app_theme.dart';

/// Google AdMob 표준 배너 광고 위젯 (높이 고정).
/// - Android/iOS 실기기에서는 AdMob `BannerAd(AdSize.banner)`를 로드·노출합니다.
/// - Web/테스트 환경 또는 광고 미로드 시에는 컴팩트한 데모 배너(또는 빈 공간)로 안전 폴백합니다.
class AdBannerBar extends StatefulWidget {
  const AdBannerBar({
    super.key,
    required this.placement,
    this.inline = false,
  });

  final String placement;

  /// 본문 스크롤 카드 흐름 안에 넣을 때는 `true`로 둥근 카드 스타일 적용
  final bool inline;

  @override
  State<AdBannerBar> createState() => _AdBannerBarState();
}

class _AdBannerBarState extends State<AdBannerBar> {
  static const double _barHeight = 56.0;

  BannerAd? _bannerAd;
  bool _isLoaded = false;
  bool _loadFailed = false;
  bool _loadingStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AdMobService.isNativeSupported || _loadingStarted) return;
    _loadingStarted = true;
    _loadBanner();
  }

  Future<void> _loadBanner() async {
    await AdMobService.init();
    if (!mounted) return;

    _bannerAd?.dispose();
    _bannerAd = null;

    final ad = BannerAd(
      adUnitId: AdMobService.bannerUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (loadedAd) {
          if (!mounted) {
            loadedAd.dispose();
            return;
          }
          setState(() {
            _bannerAd = loadedAd as BannerAd;
            _isLoaded = true;
            _loadFailed = false;
          });
        },
        onAdImpression: (_) {
          unawaited(
            AnalyticsService.logBannerAdImpression(
              placement: widget.placement,
            ),
          );
        },
        onAdFailedToLoad: (failedAd, error) {
          debugPrint(
            '[AdMob] Banner(${widget.placement}) load notice: ${error.message}',
          );
          failedAd.dispose();
          if (!mounted) return;
          setState(() {
            _bannerAd = null;
            _isLoaded = false;
            _loadFailed = true;
          });
        },
      ),
    );
    await ad.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  BoxDecoration _boxDecoration() {
    if (widget.inline) {
      return BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      );
    }
    return BoxDecoration(
      color: AppColors.surface,
      border: Border(
        top: BorderSide(color: AppColors.border, width: 0.8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (AdMobService.isNativeSupported) {
      if (_isLoaded && _bannerAd != null) {
        return Container(
          height: _barHeight,
          width: double.infinity,
          decoration: _boxDecoration(),
          alignment: Alignment.center,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.inline ? 12 : 0),
            child: SizedBox(
              width: AdSize.banner.width.toDouble(),
              height: AdSize.banner.height.toDouble(),
              child: AdWidget(ad: _bannerAd!),
            ),
          ),
        );
      }
      if (!_loadFailed && !AdMobService.fallbackToDemoOnNoFill) {
        return const SizedBox(height: _barHeight);
      }
    }

    if (!AdMobService.fallbackToDemoOnNoFill) {
      return const SizedBox.shrink();
    }

    return Container(
      key: ValueKey('demo_banner_${widget.placement}'),
      height: _barHeight,
      width: double.infinity,
      decoration: _boxDecoration(),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.orange.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: AppColors.orange.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              'AD',
              style: TextStyle(
                color: AppColors.orange,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'PlayCash 파트너 배너 광고 영역',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
