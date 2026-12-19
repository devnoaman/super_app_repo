import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_forms/pdf.dart' show FormPdf, FormTemplate;

import '../components/check_qr_view.dart';
import '../components/file_save_screen.dart';
import '../components/form_preview_screen.dart';
import '../components/get_current_location.dart';
import '../l10n/super_app_manager_strings.dart';
import '../mini_app_entity/mini_app_entity.dart';
import '../models/mini_app_status.dart';
import '../presentation/dialogs/auth_consent_sheet.dart';
import '../presentation/dialogs/external_link_dialog.dart';
import '../presentation/dialogs/failed_load_mini_app.dart';
import '../presentation/dialogs/loading_mini_app_screen.dart';
import '../presentation/dialogs/permission_consent_sheet.dart';
import '../presentation/dialogs/un_authorized_mini_app_screen.dart';
import '../presentation/mini_app_report.dart';
import '../presentation/host_chrome.dart';
import '../utils/app_files.dart';
import '../utils/extentions.dart';

// ─── Details passed to builders ──────────────────────────────────────────────

/// What the app bar of a hosted mini app can show and do.
class MiniAppBarDetails {
  const MiniAppBarDetails({
    required this.miniApp,
    required this.isScrolled,
    required this.showInfo,
    required this.reload,
    required this.close,
    required this.back,
  });

  final MiniAppEntity miniApp;

  /// True while the mini app page is scrolled down.
  final bool isScrolled;
  final VoidCallback showInfo;
  final VoidCallback reload;

  /// Leaves the mini app immediately.
  final VoidCallback close;

  /// System back: pop in-app first, then [close].
  final VoidCallback back;
}

/// A mini app failed to load.
class MiniAppErrorDetails {
  const MiniAppErrorDetails({
    required this.miniApp,
    required this.retry,
    this.message,
  });

  final MiniAppEntity miniApp;

  /// Raw error from the WebView, e.g. "net::ERR_CONNECTION_REFUSED".
  final String? message;
  final VoidCallback retry;
}

/// A mini app was refused (bad API key, unsupported version).
class MiniAppUnauthorizedDetails {
  const MiniAppUnauthorizedDetails({
    required this.miniApp,
    required this.reason,
    required this.close,
  });

  final MiniAppEntity miniApp;
  final UnauthorizedReason reason;
  final VoidCallback close;
}

/// A mini app asked to save a file.
class SaveFileDetails {
  const SaveFileDetails({
    required this.miniApp,
    required this.suggestedFileName,
    required this.bytes,
  });

  /// Null when running standalone (outside the Super App).
  final MiniAppEntity? miniApp;
  final String suggestedFileName;
  final Uint8List bytes;

  /// Saves under [fileName] (default: [suggestedFileName]) in the app's
  /// files folder. Custom UIs call this, then resolve `true`.
  Future<File> save([String? fileName]) =>
      saveToAppFiles(fileName ?? suggestedFileName, bytes);
}

/// A mini app printed a form with `PrintFormAction.preview`.
class FormPreviewDetails {
  const FormPreviewDetails({
    required this.miniApp,
    required this.template,
    required this.fileName,
    required this.pdf,
  });

  /// Null when running standalone (outside the Super App).
  final MiniAppEntity? miniApp;
  final FormTemplate template;
  final String fileName;

  /// The filled form.
  final Uint8List pdf;
}

enum MiniAppReportKind { loadFailed, unauthorized }

/// The user tapped "Send report" on the error or unauthorized screen.
class MiniAppReportDetails {
  const MiniAppReportDetails({
    required this.miniApp,
    required this.kind,
    this.message,
    this.reason,
  });

  final MiniAppEntity miniApp;
  final MiniAppReportKind kind;

  /// Load error, set for [MiniAppReportKind.loadFailed].
  final String? message;

  /// Set for [MiniAppReportKind.unauthorized].
  final UnauthorizedReason? reason;
}

/// The mini app info sheet ("About app").
class MiniAppInfoDetails {
  const MiniAppInfoDetails({
    required this.miniApp,
    required this.userId,
    required this.reload,
  });

  final MiniAppEntity miniApp;

  /// The signed-in user. A custom info sheet must pass it to
  /// [MiniAppInfoSheet], or its permission switches can't read or change
  /// what this user allowed.
  final String userId;
  final VoidCallback reload;
}

/// A mini app asks to sign the user in (`authorize` / `getAccessToken`).
class AuthConsentDetails {
  const AuthConsentDetails({required this.miniApp, required this.scopes});

  final MiniAppEntity miniApp;

  /// Requested scopes, besides the user's id (always shared). Show them
  /// with `context.samStrings.authScopeLabel(scope)`.
  final List<String> scopes;
}

/// A mini app asks to use a catalog permission (`camera`, `scan`, …).
class PermissionConsentDetails {
  const PermissionConsentDetails({
    required this.miniApp,
    required this.permission,
  });

  final MiniAppEntity miniApp;
  final String permission;
}

// ─── Builder types ───────────────────────────────────────────────────────────

typedef MiniAppBarBuilder =
    PreferredSizeWidget? Function(
      BuildContext context,
      MiniAppBarDetails details,
    );
typedef MiniAppLoadingBuilder =
    Widget Function(BuildContext context, MiniAppEntity miniApp);
typedef MiniAppErrorBuilder =
    Widget Function(BuildContext context, MiniAppErrorDetails details);
typedef MiniAppUnauthorizedBuilder =
    Widget Function(BuildContext context, MiniAppUnauthorizedDetails details);

/// Prompts own their presentation (dialog, sheet, page) and resolve with the
/// result: `true` to continue, `null` when the user cancels.
typedef ExternalLinkPrompt =
    Future<bool> Function(BuildContext context, MiniAppEntity miniApp, Uri uri);
typedef SaveFilePrompt =
    Future<bool> Function(BuildContext context, SaveFileDetails details);
typedef ScanQrPrompt = Future<String?> Function(BuildContext context);
typedef PickLocationPrompt = Future<GeoPoint?> Function(BuildContext context);

/// Shows a printed form. Completes when the user leaves the preview.
typedef FormPreviewPrompt =
    Future<void> Function(BuildContext context, FormPreviewDetails details);

/// Resolve `true` to allow; the choice is remembered per user and mini app.
typedef AuthConsentPrompt =
    Future<bool> Function(BuildContext context, AuthConsentDetails details);
typedef PermissionConsentPrompt =
    Future<bool> Function(
      BuildContext context,
      PermissionConsentDetails details,
    );
typedef MiniAppInfoPrompt =
    Future<void> Function(BuildContext context, MiniAppInfoDetails details);

/// Delivers a report to your backend. Resolve `true` once it was sent.
typedef MiniAppReportSender =
    Future<bool> Function(BuildContext context, MiniAppReportDetails details);

/// Replaces any screen, dialog or sheet `super_app_manager` shows. Leave a
/// builder null to keep the built-in UI.
///
/// Provide it once above your navigator, e.g. in `MaterialApp.builder`:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) => SuperAppManagerUiScope(
///     ui: SuperAppManagerUi(
///       loading: (context, app) => MyLoading(app),
///       externalLink: (context, app, uri) => showMyConfirm(context, uri),
///     ),
///     child: child!,
///   ),
/// )
/// ```
@immutable
class SuperAppManagerUi {
  const SuperAppManagerUi({
    this.appBar,
    this.loading,
    this.verifying,
    this.error,
    this.unauthorized,
    this.externalLink,
    this.saveFile,
    this.scanQr,
    this.pickLocation,
    this.authConsent,
    this.permissionConsent,
    this.miniAppInfo,
    this.sendReport,
    this.formPreview,
  });

  /// Return null for no app bar. Only used for [HostScreenType.embedded].
  final MiniAppBarBuilder? appBar;
  final MiniAppLoadingBuilder? loading;
  final MiniAppLoadingBuilder? verifying;
  final MiniAppErrorBuilder? error;
  final MiniAppUnauthorizedBuilder? unauthorized;

  final ExternalLinkPrompt? externalLink;
  final SaveFilePrompt? saveFile;
  final ScanQrPrompt? scanQr;
  final PickLocationPrompt? pickLocation;
  final AuthConsentPrompt? authConsent;
  final PermissionConsentPrompt? permissionConsent;
  final MiniAppInfoPrompt? miniAppInfo;

  /// Delivers "Send report" on the built-in error and unauthorized screens.
  /// Null uses a share sheet of the diagnostic text.
  final MiniAppReportSender? sendReport;

  /// Shows a printed form. Null uses [FormPreviewScreen].
  final FormPreviewPrompt? formPreview;

  /// Pass `listen: false` outside of `build` (callbacks, handlers).
  static SuperAppManagerUi of(BuildContext context, {bool listen = true}) {
    final scope = listen
        ? context.dependOnInheritedWidgetOfExactType<SuperAppManagerUiScope>()
        : context.getInheritedWidgetOfExactType<SuperAppManagerUiScope>();
    return scope?.ui ?? const SuperAppManagerUi();
  }

  SuperAppManagerUi copyWith({
    MiniAppBarBuilder? appBar,
    MiniAppLoadingBuilder? loading,
    MiniAppLoadingBuilder? verifying,
    MiniAppErrorBuilder? error,
    MiniAppUnauthorizedBuilder? unauthorized,
    ExternalLinkPrompt? externalLink,
    SaveFilePrompt? saveFile,
    ScanQrPrompt? scanQr,
    PickLocationPrompt? pickLocation,
    AuthConsentPrompt? authConsent,
    PermissionConsentPrompt? permissionConsent,
    MiniAppInfoPrompt? miniAppInfo,
    MiniAppReportSender? sendReport,
    FormPreviewPrompt? formPreview,
  }) => SuperAppManagerUi(
    appBar: appBar ?? this.appBar,
    loading: loading ?? this.loading,
    verifying: verifying ?? this.verifying,
    error: error ?? this.error,
    unauthorized: unauthorized ?? this.unauthorized,
    externalLink: externalLink ?? this.externalLink,
    saveFile: saveFile ?? this.saveFile,
    scanQr: scanQr ?? this.scanQr,
    pickLocation: pickLocation ?? this.pickLocation,
    authConsent: authConsent ?? this.authConsent,
    permissionConsent: permissionConsent ?? this.permissionConsent,
    miniAppInfo: miniAppInfo ?? this.miniAppInfo,
    sendReport: sendReport ?? this.sendReport,
    formPreview: formPreview ?? this.formPreview,
  );

  // ─── Resolved UI (custom builder or built-in) ──────────────────────────────

  Widget buildLoading(
    BuildContext context,
    MiniAppEntity miniApp, {
    double progress = 0,
    bool starting = false,
  }) =>
      loading?.call(context, miniApp) ??
      LoadingMiniAppScreen(
        miniApp: miniApp,
        progress: progress,
        starting: starting,
      );

  Widget buildVerifying(BuildContext context, MiniAppEntity miniApp) =>
      verifying?.call(context, miniApp) ??
      Center(child: Text(context.samStrings.verifying));

  Widget buildError(BuildContext context, MiniAppErrorDetails details) =>
      error?.call(context, details) ??
      FailedToLoadMiniAppScreen(
        miniApp: details.miniApp,
        reason: MiniAppFailureReason.unknown,
        errorCode: details.message,
        onRetry: details.retry,
        onReport: _reporter(
          context,
          MiniAppReportDetails(
            miniApp: details.miniApp,
            kind: MiniAppReportKind.loadFailed,
            message: details.message,
          ),
        ),
      );

  Widget buildUnauthorized(
    BuildContext context,
    MiniAppUnauthorizedDetails details,
  ) =>
      unauthorized?.call(context, details) ??
      UnAuthorizedMiniAppScreen(
        miniApp: details.miniApp,
        reason: details.reason,
        onReport: _reporter(
          context,
          MiniAppReportDetails(
            miniApp: details.miniApp,
            kind: MiniAppReportKind.unauthorized,
            reason: details.reason,
          ),
        ),
      );

  Future<bool> Function() _reporter(
    BuildContext context,
    MiniAppReportDetails details,
  ) {
    final send = sendReport ?? shareMiniAppReport;
    return () => send(context, details);
  }

  Future<bool> promptPermissionConsent(
    BuildContext context,
    PermissionConsentDetails details,
  ) =>
      permissionConsent?.call(context, details) ??
      showPermissionConsentSheet(
        context,
        miniApp: details.miniApp,
        permission: details.permission,
      );

  Future<bool> confirmExternalLink(
    BuildContext context,
    MiniAppEntity miniApp,
    Uri uri,
  ) =>
      externalLink?.call(context, miniApp, uri) ??
      showExternalLinkDialog(context, miniApp: miniApp, uri: uri);

  Future<bool> promptSaveFile(
    BuildContext context,
    SaveFileDetails details,
  ) async {
    if (saveFile != null) return saveFile!(context, details);
    final file = await saveToTempFiles(
      details.suggestedFileName,
      details.bytes,
    );
    if (!context.mounted) return false;
    final saved = await showHostSheet<bool>(
      context: context,
      builder: (_) => FileSaveScreen(
        suggestedFileName: details.suggestedFileName,
        data: file,
        accentColor: details.miniApp?.primaryColor,
        ctx: context,
      ),
    );
    return saved == true;
  }

  Future<String?> promptScanQr(BuildContext context) =>
      scanQr?.call(context) ??
      showModalBottomSheet<String?>(
        context: context,
        isScrollControlled: true,
        isDismissible: true,
        constraints: BoxConstraints(
          minHeight: context.height * .9,
          maxHeight: context.height * .9,
        ),
        builder: (_) => CheckQrView(),
      );

  Future<bool> promptAuthConsent(
    BuildContext context,
    AuthConsentDetails details,
  ) =>
      authConsent?.call(context, details) ??
      showAuthConsentSheet(
        context,
        miniApp: details.miniApp,
        scopes: details.scopes,
      );

  Future<void> promptFormPreview(
    BuildContext context,
    FormPreviewDetails details,
  ) async {
    if (formPreview != null) return formPreview!(context, details);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => FormPreviewScreen(
          title: details.template.name,
          fileName: details.fileName,
          pdf: details.pdf,
          pageFormat: FormPdf.pageFormat(details.template.page),
        ),
      ),
    );
  }

  Future<GeoPoint?> promptPickLocation(BuildContext context) async {
    if (pickLocation != null) return pickLocation!(context);
    final picked = await Navigator.of(context).push<LatLng?>(
      MaterialPageRoute(builder: (_) => GetCurrentLocation()),
    );
    return picked == null ? null : GeoPoint(picked.latitude, picked.longitude);
  }
}

/// Makes a [SuperAppManagerUi] available to everything below it.
class SuperAppManagerUiScope extends InheritedWidget {
  const SuperAppManagerUiScope({
    super.key,
    required this.ui,
    required super.child,
  });

  final SuperAppManagerUi ui;

  @override
  bool updateShouldNotify(SuperAppManagerUiScope oldWidget) =>
      ui != oldWidget.ui;
}
