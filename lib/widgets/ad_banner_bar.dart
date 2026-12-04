import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/admob_service.dart';
import '../theme/app_theme.dart';

/// 화면 하단에 고정 노출되는 Google AdMob 적응형 배너 광고 바.
/// - Android/iOS 실기기에서는 AdMob `BannerAd`를 로드·노출합니다.
/// - Web/테스트 환경 또는 광고 미로드 시에는 컴팩트한 데모 배너(또는 빈 공간)로 안전 폴백합니다.
class AdBannerBar extends StatefulWidget {
  const AdBannerBar({
    super.key,
    required this.placement,
  });

  final String placement;

  @override
  State<AdBannerBar> createState() => _AdBannerBarState();
}

class _AdBannerBarState extends State<AdBannerBar> {
  BannerAd? _bannerAd;
  AdSize? _adSize;
  bool _isLoaded = false;
  bool _loadFailed = false;
  bool _loadingStarted = false;
  int _lastWidth = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AdMobService.isNativeSupported) return;
    final width = MediaQuery.sizeOf(context).width.truncate();
    if (width <= 0) return;
    if (!_loadingStarted || (width != _lastWidth && !_isLoaded)) {
      _lastWidth = width;
      _loadingStarted = true;
      _loadBanner(width);
    }
  }

  Future<void> _loadBanner(int width) async {
    await AdMobService.init();
    if (!mounted) return;

    AdSize? adaptiveSize;
    try {
      adaptiveSize =
          await AdSize.getLargeAnchoredAdaptiveBannerAdSize(
        width,
      );
    } catch (e) {
      debugPrint('[AdMob] Adaptive banner size notice: $e');
    }
    final targetSize = adaptiveSize ?? AdSize.banner;
    if (!mounted) return;

    _bannerAd?.dispose();
    _bannerAd = null;

    final ad = BannerAd(
      adUnitId: AdMobService.bannerUnitId,
      size: targetSize,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (loadedAd) {
          if (!mounted) {
            loadedAd.dispose();
            return;
          }
          setState(() {
            _bannerAd = loadedAd as BannerAd;
            _adSize = targetSize;
            _isLoaded = true;
            _loadFailed = false;
          });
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

  @override
  Widget build(BuildContext context) {
    if (AdMobService.isNativeSupported) {
      if (_isLoaded && _bannerAd != null) {
        final height = (_adSize?.height ?? 50).toDouble();
        final width = (_adSize?.width ?? 320).toDouble();
        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border(
              top: BorderSide(color: AppColors.border, width: 0.8),
            ),
          ),
          alignment: Alignment.center,
          child: SizedBox(
            width: width,
            height: height,
            child: AdWidget(ad: _bannerAd!),
          ),
        );
      }
      if (!_loadFailed && !AdMobService.fallbackToDemoOnNoFill) {
        return const SizedBox(height: 50);
      }
    }

    if (!AdMobService.fallbackToDemoOnNoFill) {
      return const SizedBox.shrink();
    }

    return Container(
      key: ValueKey('demo_banner_${widget.placement}'),
      height: 50,
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: AppColors.border, width: 0.8),
        ),
      ),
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
