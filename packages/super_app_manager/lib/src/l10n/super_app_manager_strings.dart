import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'super_app_manager_strings_ar.dart';
import 'super_app_manager_strings_en.dart';

/// Every user-facing string shown by `super_app_manager` (host screen,
/// loading / error screens, save sheet, scanner, location picker, dialogs).
///
/// Built in: [SuperAppManagerStringsEn] and [SuperAppManagerStringsAr].
/// To add a language, extend one of them (so missing strings fall back to
/// it) and register it with [SuperAppManagerLocalizations]:
///
/// ```dart
/// class TurkishStrings extends SuperAppManagerStringsEn {
///   const TurkishStrings();
///   @override String get cancel => 'İptal';
///   @override String get proceed => 'Devam et';
/// }
///
/// MaterialApp(
///   localizationsDelegates: [
///     const SuperAppManagerLocalizations(locales: {'tr': TurkishStrings()}),
///     ...GlobalMaterialLocalizations.delegates,
///   ],
///   supportedLocales: const [Locale('ar'), Locale('en'), Locale('tr')],
/// )
/// ```
///
/// The same mechanism overrides single built-in strings, e.g.
/// `locales: {'ar': MyArabicStrings()}` where `MyArabicStrings extends
/// SuperAppManagerStringsAr`.
abstract class SuperAppManagerStrings {
  const SuperAppManagerStrings();

  /// Strings for the closest locale of [context]. Works without the delegate
  /// being registered (built-in languages only).
  static SuperAppManagerStrings of(BuildContext context) =>
      Localizations.of<SuperAppManagerStrings>(
        context,
        SuperAppManagerStrings,
      ) ??
      SuperAppManagerLocalizations.resolve(
        Localizations.maybeLocaleOf(context),
      );

  // Common
  String get cancel;
  String get ok;
  String get back;
  String get close;
  String get retry;
  String get retrying;
  String get sendReport;
  String get reportSentTitle;
  String get reportSentMessage;
  String get reportFailed;

  // Host screen & info sheet
  String get reload;
  String get aboutApp;
  String get aboutSection;
  String get requiredPermissions;
  String get thisAppCan => 'This app can';
  String permissionLabel(String permission) => permission;
  String permissionDetail(String permission) => '';
  String get gotIt;
  String get version;

  /// Shown when the mini app has an installed offline pack.
  String get worksOffline => 'Works offline';

  /// No internet, and this phone has no saved copy to open.
  String get offlinePackMissing =>
      'This mini app is not saved on this phone yet. Open it once while you are online.';
  String get minRequiredVersion;
  String get verifying;
  String loadError(String error);
  String get addToHomeScreen;
  String get addToHomeScreenIosHint;
  String get addToHomeScreenPinned;
  String get addToHomeScreenUnsupported;

  // External links
  String externalLinkTitle(String appName);
  String get externalLinkMessage;
  String get proceed;
  String get open => proceed;
  String couldNotOpenLink(String target);

  // Sign-in consent
  String authConsentTitle(String appName);
  String get authConsentMessage;
  String get dontAllow => cancel;

  /// Always shared: which account is signing in.
  String get authScopeIdentity;

  /// Label for a scope from the catalog's `auth_scopes`; unknown scopes are
  /// shown as-is, so hosts with custom scopes should override this.
  String authScopeLabel(String scope);
  String get allow;

  String permissionConsentTitle(String appName);
  String get permissionConsentMessage;

  // Load failure screen
  String get failedNetworkTitle;
  String get failedTimeoutTitle;
  String get failedServerTitle;
  String get failedNotFoundTitle;
  String get failedUnknownTitle;
  String get failedNetworkMessage;
  String get failedTimeoutMessage;
  String get failedServerMessage;
  String get failedNotFoundMessage;
  String get failedUnknownMessage;
  String get failedNetworkHint;
  String get failedTimeoutHint;
  String get failedServerHint;
  String get failedNotFoundHint;
  String get failedUnknownHint;
  String get errorBadge;
  String get diagnosticsTitle;
  String get diagnosticWorking;
  String get diagnosticFailed;
  String get errorCode;
  String get diagInternet;
  String get diagServerReachable;
  String get diagNetworkSettings;
  String get diagServerResponse;
  String get diagLocalResources;
  String get diagServerStatus;
  String get diagDataIntegrity;
  String get diagAppAddress;
  String get diagAccess;
  String get diagErrorCause;

  // Unauthorized screen
  String get unauthorizedApiKeyTitle;
  String get unauthorizedVersionTitle;
  String get unauthorizedApiKeyMessage;
  String get unauthorizedVersionMessage;
  String get unauthorizedInsecureTitle;
  String get unauthorizedInsecureMessage;
  String get unauthorizedApiKeyBadge;
  String get unauthorizedVersionBadge;
  String get errorDetails;
  String get invalidApiKeyMessage;
  String get invalidApiKeyHint;
  String get versionDetails;
  String get currentVersion;
  String get requiredVersion;
  String get updateAppHint;
  String versionNeeds(String current, String required) =>
      'This app is $current. It needs $required.';

  // Loading screen
  String get loadingStepIdentity;
  String get loadingStepResources;
  String get loadingStepEnvironment;
  String get loadingStepServer;
  String get loading;
  String get loadingBadge;
  String get loadingProgress;

  // Save file sheet
  String get saveFile;
  String get saveFileSubtitle;
  String get incomingFile;
  String get fileName;
  String get fileNameHint;
  String get fileNameTip;
  String get saving;
  String get saved;
  String get saveFailed;

  // QR scanner
  String get qrPointCamera;
  String get qrTroubleReading;
  String get qrHowToUse;
  List<String> get qrTips;
  String get cameraError;
  String get qrScanner;
  String get simulateScan;

  // Location picker
  String get selectThisLocation;
  String get setLocation;
}

/// Provides [SuperAppManagerStrings] to the widget tree.
///
/// [locales] adds or replaces languages, keyed by language code (`'tr'`) or
/// full tag (`'pt_BR'`, matched first). Unknown locales use [fallback].
class SuperAppManagerLocalizations
    extends LocalizationsDelegate<SuperAppManagerStrings> {
  const SuperAppManagerLocalizations({
    this.locales = const {},
    this.fallback = 'en',
  });

  final Map<String, SuperAppManagerStrings> locales;
  final String fallback;

  static const Map<String, SuperAppManagerStrings> builtIn = {
    'en': SuperAppManagerStringsEn(),
    'ar': SuperAppManagerStringsAr(),
  };

  static SuperAppManagerStrings resolve(
    Locale? locale, {
    Map<String, SuperAppManagerStrings> locales = const {},
    String fallback = 'en',
  }) {
    final all = {...builtIn, ...locales};
    if (locale != null) {
      final full = all[locale.toString()] ?? all[locale.toLanguageTag()];
      if (full != null) return full;
      final byLanguage = all[locale.languageCode];
      if (byLanguage != null) return byLanguage;
    }
    return all[fallback] ?? builtIn['en']!;
  }

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<SuperAppManagerStrings> load(Locale locale) =>
      SynchronousFuture(resolve(locale, locales: locales, fallback: fallback));

  @override
  bool shouldReload(SuperAppManagerLocalizations old) =>
      !mapEquals(old.locales, locales) || old.fallback != fallback;
}

extension SuperAppManagerStringsContext on BuildContext {
  SuperAppManagerStrings get samStrings => SuperAppManagerStrings.of(this);
}
