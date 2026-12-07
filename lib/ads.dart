import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

// ---------------------------------------------------------------
// AdMob ad unit IDs.
// These are Google's official TEST IDs: they show sample ads and
// are safe while you build. BEFORE PUBLISHING, replace them with
// your own IDs from https://admob.google.com (Apps > Ad units).
// Never tap your own real ads: AdMob can ban your account.
// ---------------------------------------------------------------
const String bannerAdUnitId = 'ca-app-pub-3940256099942544/6300978111';
const String interstitialAdUnitId = 'ca-app-pub-3940256099942544/1033173712';

/// Minimum time between two full-screen ads. Showing them too often
/// annoys users (bad reviews) and can break AdMob policy.
const Duration interstitialCooldown = Duration(seconds: 60);

class Ads {
  Ads._();
  static final Ads instance = Ads._();

  final ValueNotifier<bool> ready = ValueNotifier(false);
  bool _started = false;
  InterstitialAd? _interstitial;
  DateTime _lastShown = DateTime.fromMillisecondsSinceEpoch(0);

  /// Call once at app start. Shows Google's consent form only in
  /// regions that need it (EU/UK), then starts ads.
  void init() {
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () {
        ConsentForm.loadAndShowConsentFormIfRequired((FormError? error) {
          _start();
        });
      },
      (FormError error) => _start(),
    );
  }

  /// True for users (EU/UK and similar) who must be able to change their
  /// ad consent later. The home screen then shows "Privacy settings".
  final ValueNotifier<bool> privacyOptionsRequired = ValueNotifier(false);

  /// Re-opens Google's consent form so the user can change their choice.
  void showPrivacyOptions() => ConsentForm.showPrivacyOptionsForm((_) {});

  Future<void> _start() async {
    if (_started) return;
    _started = true;
    privacyOptionsRequired.value = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
        PrivacyOptionsRequirementStatus.required;
    if (!await ConsentInformation.instance.canRequestAds()) return;
    await MobileAds.instance.initialize();
    ready.value = true;
    _loadInterstitial();
  }

  void _loadInterstitial() {
    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitial = ad,
        onAdFailedToLoad: (error) => _interstitial = null,
      ),
    );
  }

  /// Shows a full-screen ad (if one is ready and the cooldown has
  /// passed), then runs [after]. [after] always runs.
  void showInterstitialThen(VoidCallback after) {
    final ad = _interstitial;
    if (ad == null || DateTime.now().difference(_lastShown) < interstitialCooldown) {
      after();
      return;
    }
    _interstitial = null;
    _lastShown = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadInterstitial();
        after();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _loadInterstitial();
        after();
      },
    );
    ad.show();
  }
}

/// A banner ad. Put it in a Scaffold's bottomNavigationBar.
class BannerAdBox extends StatefulWidget {
  const BannerAdBox({super.key});

  @override
  State<BannerAdBox> createState() => _BannerAdBoxState();
}

class _BannerAdBoxState extends State<BannerAdBox> {
  BannerAd? _ad;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    Ads.instance.ready.addListener(_maybeLoad);
    _maybeLoad();
  }

  void _maybeLoad() {
    if (!Ads.instance.ready.value || _ad != null || _loading) return;
    _loading = true;
    BannerAd(
      adUnitId: bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() => _ad = ad as BannerAd);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          _loading = false;
        },
      ),
    ).load();
  }

  @override
  void dispose() {
    Ads.instance.ready.removeListener(_maybeLoad);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null) return const SizedBox.shrink();
    return SizedBox(
      width: ad.size.width.toDouble(),
      height: ad.size.height.toDouble(),
      child: AdWidget(ad: ad),
    );
  }
}
