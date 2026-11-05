# Graph Report - super_app_repo  (2026-11-04)

## Corpus Check
- 126 files · ~61,410 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 2252 nodes · 2978 edges · 130 communities (112 shown, 18 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 27 edges (avg confidence: 0.91)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `e6d4d7db`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- loading_mini_app_screen.dart
- failed_load_mini_app.dart
- drafts.dart
- mini_app_host_screen.dart
- file_save_screen.dart
- shell_context.dart
- extentions.dart
- un_authorized_mini_app_screen.dart
- camera_mini_app/lib/main.dart
- mini_app_bridge_repository_impl.dart
- StatelessWidget
- home_screen.dart
- shell_service_web.dart
- sqlite_draft_storage.dart
- super_app_manager package
- shell_event.dart
- events_handler.dart
- State
- MiniAppEntity
- shell_service_mobile.dart
- get_current_location.dart
- .application
- outbox.dart
- check_qr_view.dart
- shell_service_interface.dart
- How to Create a New Mini App
- ShellService
- Mini App AI Context
- super_app_common (Shared Language)
- super_app_keep_alive.dart
- super_app_mobile package
- camera_mini_app/web/manifest.json
- super_app_mobile/web/manifest.json
- super_app_common - The Shared Language
- shell_capability.dart
- num
- JS Bridge
- Melos
- mini_app_bundle_server.dart
- BuildContext
- super_app_outbox.dart
- camera_mini_app/MainActivity.kt
- super_app_mobile/MainActivity.kt
- double
- package:flutter_test/flutter_test.dart
- package:super_app_common/super_app_common.dart
- bridge_debugger.dart
- super_app_auth.dart
- outbox_handlers.dart
- shared.dart
- super_app_bridge.dart
- capability_registry_test.dart
- web_user_events.dart
- capabilities.dart
- shared/README.md
- super_app_bridge/README.md
- super_app_common/README.md
- super_app_manager/README.md
- offline_bundle_store.dart
- sqlite_outbox_storage.dart
- graphify_sync.sh
- package:super_app_manager/super_app_manager.dart
- legacy_bridge_adapter.dart
- qr_scan_screen.dart
- super_app_manager_strings.dart
- dev_mini_app.sh
- super_app_mobile/lib/main.dart
- capability_registry.dart
- default_handlers.dart
- super_app_manager.dart
- shell_operations.dart
- mini_app_deep_link_test.dart
- super_app_manager_strings_en.dart
- CustomPainter
- super_app_manager_strings_ar.dart
- super_app_manager_ui.dart
- strings_test.dart
- package:flutter/material.dart
- draft_storage.dart
- mini_app_status.dart
- ui_scope_test.dart
- package:super_app_manager/src/l10n/super_app_manager_strings.dart
- shell_scroll_reporter.dart
- offline_bundle_test.dart
- SuperAppManagerUi
- SuperAppManagerUiScope
- bridge_origin_policy.dart
- outbox_test.dart
- _CheckQrViewState
- dart:async
- drafts_handlers.dart
- super_app_drafts.dart
- super_app_connectivity.dart
- appConfigProvider
- auth_consent_sheet.dart
- ShellException
- host_screen_typedefs.dart
- deep_link_handler.dart
- MiniAppHostScreen
- dart:io
- external_link_dialog.dart
- static const
- package:iconsax/iconsax.dart
- app_config_provider.dart
- shell_service.dart
- super_app_host.dart
- dart:convert
- mini_app_host_controller.dart
- ShellService
- pack_mini_app.sh
- auth.dart
- auth_consent_store.dart
- auth_test.dart
- build
- _FeedbackDraftCard
- drafts_test.dart
- MiniApp
- ProfileScreen
- package:flutter_inappwebview/flutter_inappwebview.dart
- AppConfig
- _SignInCard
- home_provider.dart
- demo_auth_provider.dart
- SuperAppManagerStrings
- debugReset
- _SuperAppState
- SuperAppManagerStringsAr
- InAppWebViewController?

## God Nodes (most connected - your core abstractions)
1. `CapabilityHandler` - 19 edges
2. `super_app_manager package` - 15 edges
3. `ShellCapability` - 13 edges
4. `ShellEvent` - 11 edges
5. `Mini App AI Context` - 11 edges
6. `ShellService` - 10 edges
7. `super_app_common (Shared Language)` - 10 edges
8. `super_app_mobile package` - 10 edges
9. `camera_mini_app package` - 8 edges
10. `ShellService` - 8 edges

## Surprising Connections (you probably didn't know these)
- `AppOperations` --semantically_similar_to--> `AppOperations`  [INFERRED] [semantically similar]
  .github/copilot-instructions.md → ReadMe.md
- `getPlatformShellService()` --semantically_similar_to--> `getPlatformShellService()`  [INFERRED] [semantically similar]
  .github/copilot-instructions.md → ReadMe.md
- `JS Bridge` --semantically_similar_to--> `dart:js_interop JS Bridge`  [INFERRED] [semantically similar]
  .github/copilot-instructions.md → ReadMe.md
- `ShellService` --semantically_similar_to--> `ShellService`  [INFERRED] [semantically similar]
  .github/copilot-instructions.md → ReadMe.md
- `super_app_bridge (Communication Abstraction)` --semantically_similar_to--> `super_app_bridge - The Communication Layer`  [INFERRED] [semantically similar]
  .github/copilot-instructions.md → ReadMe.md

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **New Feature Addition Flow** — _github_copilot_instructions_new_feature_workflow, _github_copilot_instructions_super_app_common, _github_copilot_instructions_shellservice, _github_copilot_instructions_webshellservice, _github_copilot_instructions_mobileshellservice, _github_copilot_instructions_appoperations [EXTRACTED 1.00]
- **Platform Shell Service Resolution** — _github_copilot_instructions_getplatformshellservice, _github_copilot_instructions_webshellservice, _github_copilot_instructions_mobileshellservice, _github_copilot_instructions_js_bridge, _github_copilot_instructions_appoperations [EXTRACTED 1.00]
- **Three-Tier Package Architecture** — _github_copilot_instructions_super_app_common, _github_copilot_instructions_super_app_bridge, _github_copilot_instructions_super_app_manager, _github_copilot_instructions_three_tier_package_system [EXTRACTED 1.00]

## Communities (130 total, 18 thin omitted)

### Community 0 - "loading_mini_app_screen.dart"
Cohesion: 0.04
Nodes (44): Offset, _accent, accentColor, _accentDark, _accentLight, _activeStep, bottomColor, build (+36 more)

### Community 1 - "failed_load_mini_app.dart"
Cohesion: 0.04
Nodes (47): _accent, accentColor, _accentDark, _accentLight, bottomColor, build, color, createState (+39 more)

### Community 2 - "drafts.dart"
Cohesion: 0.12
Nodes (18): DateTime, Duration, data, _date, Draft, DraftInfo, expiresAt, fromJson (+10 more)

### Community 3 - "mini_app_host_screen.dart"
Cohesion: 0.03
Nodes (74): mini_app_host_controller.dart, package:flutter_popup/flutter_popup.dart, package:super_app_common/events_handler.dart, package:super_app_manager/src/auth/super_app_auth.dart, package:super_app_manager/src/debug/bridge_debugger.dart, package:super_app_manager/src/offline/super_app_offline.dart, package:super_app_manager/src/outbox/super_app_outbox.dart, package:super_app_manager/src/utils/web_user_events.dart (+66 more)

### Community 4 - "file_save_screen.dart"
Cohesion: 0.05
Nodes (41): File, _accent, accentColor, _accentDark, _accentLight, bottomColor, build, color (+33 more)

### Community 5 - "shell_context.dart"
Cohesion: 0.12
Nodes (15): AppConfig get, ../capabilities/shell_context.dart, ../keep_alive/super_app_keep_alive.dart, package:flutter/widgets.dart, config, miniApp, navigatorKey, ShellContext (+7 more)

### Community 6 - "extentions.dart"
Cohesion: 0.05
Nodes (39): BorderRadiusGeometry get, double get, Duration get, EdgeInsetsGeometry get, package:intl/intl.dart, allPadding, bottomPadding, cRadius (+31 more)

### Community 7 - "un_authorized_mini_app_screen.dart"
Cohesion: 0.05
Nodes (41): Animation, IconData get, package:super_app_manager/src/models/mini_app_status.dart, _accent, accentColor, _accentDark, _accentLight, _badgeColor (+33 more)

### Community 8 - "camera_mini_app/lib/main.dart"
Cohesion: 0.05
Nodes (40): child, createState, _debounce, _DevConfigOverlay, dispose, DownloadSuperAppScreen, _draftId, _drafts (+32 more)

### Community 9 - "mini_app_bridge_repository_impl.dart"
Cohesion: 0.12
Nodes (15): ../capabilities/capability_registry.dart, ../debug/bridge_debugger.dart, i_mini_app_bridge_repository.dart, ../../legacy/legacy_bridge_adapter.dart, ../mini_app_entity/mini_app_entity.dart, ../models/mini_app_status.dart, IMiniAppBridgeRepository, initialize (+7 more)

### Community 10 - "StatelessWidget"
Cohesion: 0.06
Nodes (35): SettingsScreen, _AnimatedBackground, _FileIcon, _FileInfoCard, _MetaChip, _RenameCard, _SecondaryButton, _AnimatedBackground (+27 more)

### Community 11 - "home_screen.dart"
Cohesion: 0.07
Nodes (28): appData, color, icon, _InfoIconButton, initialRoute, _isDark, _isDarkColor, isScrolled (+20 more)

### Community 12 - "shell_service_web.dart"
Cohesion: 0.06
Nodes (34): @JS, dart:js_interop, dart:js_interop_unsafe, JSNumber, JSObject, JSString, package:web/web.dart, apiKey (+26 more)

### Community 13 - "sqlite_draft_storage.dart"
Cohesion: 0.12
Nodes (15): clear, count, _database, _db, delete, _factory, _info, list (+7 more)

### Community 14 - "super_app_manager package"
Cohesion: 0.12
Nodes (19): No Direct Plugin Dependencies in Mini Apps, camera_mini_app package, url_launcher, camera_mini_app, super_app_bridge package, web (package:web), freezed, json_serializable (+11 more)

### Community 15 - "shell_event.dart"
Cohesion: 0.07
Nodes (33): ./capabilities/auth.dart, ./capabilities/capabilities.dart, ./capabilities/drafts.dart, ./capabilities/outbox.dart, ./capabilities/shell_capability.dart, ./events_handler.dart, ./models/app_config.dart, ./models/shell_event.dart (+25 more)

### Community 16 - "events_handler.dart"
Cohesion: 0.07
Nodes (28): EventsHandler, getConfiguration, handlerName, hostMarker, onConfigChanged, onFileSave, onFileSaveResult, onLaunchUriCall (+20 more)

### Community 17 - "State"
Cohesion: 0.10
Nodes (34): _MiniSpinner, FileSaveScreen, _FileSaveScreenState, _MiniSpinner, _MiniSpinnerState, _PrimaryButton, _PrimaryButtonState, _SpinningDownload (+26 more)

### Community 18 - "MiniAppEntity"
Cohesion: 0.18
Nodes (13): @freezed, dart:ui, JsonConverter, MiniAppEntity, ColorConverter, fromJson, MiniAppEntity, toJson (+5 more)

### Community 19 - "shell_service_mobile.dart"
Cohesion: 0.11
Nodes (18): canDebugUpdateConfig, _config, debugUpdateConfig, detectShellRuntime, dispose, emitEvent, _eventController, events (+10 more)

### Community 20 - "get_current_location.dart"
Cohesion: 0.12
Nodes (15): AnimationController, Completer, dart:developer, package:easy_debouncer/easy_debouncer.dart, package:flutter_animate/flutter_animate.dart, package:geolocator/geolocator.dart, package:google_maps_flutter/google_maps_flutter.dart, package:lottie/lottie.dart (+7 more)

### Community 21 - ".application"
Cohesion: 0.15
Nodes (12): AppDelegate, Any, Bool, UIApplication, AppDelegate, Any, Bool, UIApplication (+4 more)

### Community 22 - "outbox.dart"
Cohesion: 0.05
Nodes (41): int?, attempts, body, createdAt, _date, fromJson, headers, id (+33 more)

### Community 23 - "check_qr_view.dart"
Cohesion: 0.12
Nodes (15): HookWidget, package:mobile_scanner/mobile_scanner.dart, package:permission_handler/permission_handler.dart, package:super_app_manager/src/components/action_button.dart, _barcode, build, controller, createState (+7 more)

### Community 24 - "shell_service_interface.dart"
Cohesion: 0.08
Nodes (30): @Deprecated, canDebugUpdateConfig, config, debugUpdateConfig, dispose, emitEvent, _emitResult, events (+22 more)

### Community 25 - "How to Create a New Mini App"
Cohesion: 0.23
Nodes (15): AppOperations, getPlatformShellService(), In Super App (Web) Run Mode, InAppWebView, dart:js_interop JS Bridge, How to Create a New Mini App, MobileShellService, Android/iOS Native Permission Configuration (+7 more)

### Community 26 - "ShellService"
Cohesion: 0.18
Nodes (13): AppOperations, AppOperations.navigatorKey, Conditional Imports Platform Detection, getPlatformShellService(), LocationUpdateEvent, MobileShellService, Adding New Features Workflow, PictureTakenEvent (+5 more)

### Community 27 - "Mini App AI Context"
Cohesion: 0.11
Nodes (17): 10. File map, 1. Mental model, 2. Ways to run a mini app, 2A. Live URL hosting, 2B. Offline bundle, 2C. Dev URL (integration), 2D. Standalone native, 3. The catalog entry (`MiniAppEntity`) (+9 more)

### Community 28 - "super_app_common (Shared Language)"
Cohesion: 0.24
Nodes (12): camera_mini_app (Example Mini App), freezed, json_serializable, MiniAppEntity, MiniAppHostScreen, Riverpod, super_app_bridge (Communication Abstraction), super_app_common (Shared Language) (+4 more)

### Community 29 - "super_app_keep_alive.dart"
Cohesion: 0.07
Nodes (29): InAppWebViewKeepAlive?, ../offline/mini_app_bundle_server.dart, attach, bundleServer, clear, clearAll, didHaveMemoryPressure, _dispose (+21 more)

### Community 30 - "super_app_mobile package"
Cohesion: 0.18
Nodes (11): api_client (git), api_client (git), image_picker, sub_app_core (git), super_app_mobile package, wakelock_plus, super_gudea, freezed (+3 more)

### Community 31 - "camera_mini_app/web/manifest.json"
Cohesion: 0.18
Nodes (10): background_color, description, display, icons, name, orientation, prefer_related_applications, short_name (+2 more)

### Community 32 - "super_app_mobile/web/manifest.json"
Cohesion: 0.18
Nodes (10): background_color, description, display, icons, name, orientation, prefer_related_applications, short_name (+2 more)

### Community 33 - "super_app_common - The Shared Language"
Cohesion: 0.29
Nodes (7): AppConfig, AppConfig, LocationUpdateEvent, MiniAppEntity, PictureTakenEvent, ShellEvent, super_app_common - The Shared Language

### Community 34 - "shell_capability.dart"
Cohesion: 0.09
Nodes (22): Function, cancelled, code, _decodeRequest, _decodeResult, _encodeRequest, _encodeResult, failed (+14 more)

### Community 35 - "num"
Cohesion: 0.33
Nodes (6): num, BorderExtension, NumDurationExtensions, Paddinator, PriceFormatter, SpacingHelper

### Community 36 - "JS Bridge"
Cohesion: 0.40
Nodes (5): InAppWebView, JS Bridge, js (legacy JS interop), flutter_inappwebview, flutter_inappwebview

### Community 37 - "Melos"
Cohesion: 0.40
Nodes (5): Melos, Super App Monorepo, melos, super_app_repo workspace root, Melos Workspace

### Community 38 - "mini_app_bundle_server.dart"
Cohesion: 0.08
Nodes (24): bundle, BundleResponse, contentType, customSchemeFetchScript, data, fetch0, files, handles (+16 more)

### Community 39 - "BuildContext"
Cohesion: 0.40
Nodes (5): BuildContext, SuperAppManagerStringsContext, SizingFromContext, TextDirectionality, ThemeHelper

### Community 40 - "super_app_outbox.dart"
Cohesion: 0.05
Nodes (37): allowUrl, _changes, enqueue, flush, item, keepFinishedFor, limits, _listening (+29 more)

### Community 43 - "double"
Cohesion: 0.67
Nodes (3): double, PriceFormation, SymetricalPadding

### Community 44 - "package:flutter_test/flutter_test.dart"
Cohesion: 0.15
Nodes (12): NavigatorState, package:flutter_test/flutter_test.dart, package:super_app_bridge/super_app_bridge.dart, package:super_app_manager/src/keep_alive/super_app_keep_alive.dart, offsets, _page, reportScrollOffset, main (+4 more)

### Community 45 - "package:super_app_common/super_app_common.dart"
Cohesion: 0.12
Nodes (20): ../capability_handler.dart, package:super_app_common/super_app_common.dart, package:url_launcher/url_launcher.dart, SaveFileRequest, ShellCapability, capability, handle, handleJson (+12 more)

### Community 46 - "bridge_debugger.dart"
Cohesion: 0.10
Nodes (19): addDebugJavaScriptHandler, _androidDebuggingEnabled, _appNames, attach, BridgeDebugger, enabled, enableWebContentsDebugging, _log (+11 more)

### Community 47 - "super_app_auth.dart"
Cohesion: 0.08
Nodes (23): DemoAuthProvider, auth_consent_store.dart, accessToken, authorize, cachedToken, cacheToken, clearTokens, consent (+15 more)

### Community 48 - "outbox_handlers.dart"
Cohesion: 0.25
Nodes (7): class, ../../outbox/super_app_outbox.dart, capability, handle, _miniAppId, RemoveOutboxItemHandler, _userId

### Community 53 - "capability_registry_test.dart"
Cohesion: 0.14
Nodes (13): package:super_app_manager/src/capabilities/capability_handler.dart, package:super_app_manager/src/capabilities/capability_registry.dart, package:super_app_manager/src/capabilities/shell_context.dart, capability, decodeResponse, envelope, _FakeHandler, handle (+5 more)

### Community 54 - "web_user_events.dart"
Cohesion: 0.12
Nodes (15): dart:collection, let, all, dx, hostMarker, lastX, onDelta, permissionsStandIn (+7 more)

### Community 55 - "capabilities.dart"
Cohesion: 0.05
Nodes (39): auth.dart, drafts.dart, outbox.dart, all, authorize, bytes, Capabilities, clearDrafts (+31 more)

### Community 56 - "shared/README.md"
Cohesion: 0.40
Nodes (4): Additional information, Features, Getting started, Usage

### Community 57 - "super_app_bridge/README.md"
Cohesion: 0.40
Nodes (4): Additional information, Features, Getting started, Usage

### Community 58 - "super_app_common/README.md"
Cohesion: 0.40
Nodes (4): Additional information, Features, Getting started, Usage

### Community 59 - "super_app_manager/README.md"
Cohesion: 0.40
Nodes (4): Additional information, Features, Getting started, Usage

### Community 60 - "offline_bundle_store.dart"
Cohesion: 0.06
Nodes (30): Client?, Digest, package:archive/archive_io.dart, add, _appDir, _client, close, _defaultRoot (+22 more)

### Community 61 - "sqlite_outbox_storage.dart"
Cohesion: 0.13
Nodes (14): DatabaseFactory?, outbox_storage.dart, clear, countPending, _database, _db, delete, _entry (+6 more)

### Community 63 - "package:super_app_manager/super_app_manager.dart"
Cohesion: 0.22
Nodes (8): getAvailableMiniApps, IHomeRepository, _devBundle, _devMiniApp, getAvailableMiniApps, HomeRepositoryImpl, package:super_app_manager/super_app_manager.dart, package:super_app_mobile/features/home/domain/entities/mini_app.dart

### Community 64 - "legacy_bridge_adapter.dart"
Cohesion: 0.14
Nodes (13): _bytes, capability, ctx, _dataIfOk, handlerName, _jsonArg, _LegacyRoute, _okOrError (+5 more)

### Community 65 - "qr_scan_screen.dart"
Cohesion: 0.11
Nodes (17): Barcode?, ../components/action_button.dart, ../components/qr_tips_dialog.dart, MobileScannerController?, package:flutter_hooks/flutter_hooks.dart, CheckQrView, _barcode, build (+9 more)

### Community 66 - "super_app_manager_strings.dart"
Cohesion: 0.02
Nodes (109): aboutApp, aboutSection, allow, authConsentMessage, authConsentTitle, authScopeIdentity, authScopeLabel, back (+101 more)

### Community 68 - "super_app_mobile/lib/main.dart"
Cohesion: 0.12
Nodes (15): createState, _deepLinks, deepLinkScheme, dispose, initState, main, _messengerKey, _navigatorKey (+7 more)

### Community 69 - "capability_registry.dart"
Cohesion: 0.18
Nodes (10): handlers/default_handlers.dart, Map, CapabilityRegistry, dispatch, _handlers, instance, register, supports (+2 more)

### Community 70 - "default_handlers.dart"
Cohesion: 0.18
Nodes (10): auth_handlers.dart, drafts_handlers.dart, launch_uri_handler.dart, outbox_handlers.dart, defaultCapabilityHandlers, pick_image_handler.dart, pick_location_handler.dart, save_file_handler.dart (+2 more)

### Community 71 - "super_app_manager.dart"
Cohesion: 0.06
Nodes (31): package:super_app_common/capabilities/auth.dart, package:super_app_common/capabilities/shell_capability.dart, ./src/auth/auth_consent_store.dart, ./src/auth/super_app_auth.dart, ./src/capabilities/capability_handler.dart, ./src/capabilities/capability_registry.dart, ./src/capabilities/handlers/default_handlers.dart, ./src/capabilities/shell_context.dart (+23 more)

### Community 72 - "shell_operations.dart"
Cohesion: 0.07
Nodes (26): authorize, clear, clearAllDrafts, delete, drafts, DraftStore, enqueueRequest, flushOutbox (+18 more)

### Community 73 - "mini_app_deep_link_test.dart"
Cohesion: 0.40
Nodes (4): package:super_app_manager/src/deep_links/mini_app_deep_link.dart, package:super_app_manager/src/host/super_app_host.dart, main, _parse

### Community 74 - "super_app_manager_strings_en.dart"
Cohesion: 0.02
Nodes (96): aboutApp, aboutSection, allow, authConsentMessage, authConsentTitle, authScopeIdentity, authScopeLabel, back (+88 more)

### Community 75 - "CustomPainter"
Cohesion: 0.50
Nodes (4): CustomPainter, _SpinnerPainter, _SpinnerPainter, _ArcPainter

### Community 76 - "super_app_manager_strings_ar.dart"
Cohesion: 0.02
Nodes (97): aboutApp, aboutSection, allow, authConsentMessage, authConsentTitle, authScopeIdentity, authScopeLabel, back (+89 more)

### Community 77 - "super_app_manager_ui.dart"
Cohesion: 0.03
Nodes (66): ../components/check_qr_view.dart, ../components/file_save_screen.dart, ../components/get_current_location.dart, appBar, authConsent, AuthConsentDetails, AuthConsentPrompt, buildError (+58 more)

### Community 78 - "strings_test.dart"
Cohesion: 0.20
Nodes (9): SuperAppManagerStringsEn, cancel, externalLinkTitle, main, proceed, resolve, stringsIn, _Turkish (+1 more)

### Community 79 - "package:flutter/material.dart"
Cohesion: 0.14
Nodes (15): Color, IconData, package:flutter/material.dart, package:super_app_manager/src/components/check_qr_view.dart, package:super_app_manager/src/utils/extentions.dart, ActionsButton, backgroundColor, build (+7 more)

### Community 80 - "draft_storage.dart"
Cohesion: 0.08
Nodes (25): int get, hashCode, _marker, maxRouteLength, MiniAppDeepLink, miniAppId, normalizeRoute, operator (+17 more)

### Community 81 - "mini_app_status.dart"
Cohesion: 0.31
Nodes (9): Error, Loading, message, MiniAppStatus, reason, Unauthorized, UnauthorizedReason, Verified (+1 more)

### Community 82 - "ui_scope_test.dart"
Cohesion: 0.15
Nodes (12): Center, package:super_app_manager/src/components/qr_tips_dialog.dart, package:super_app_manager/src/presentation/dialogs/failed_load_mini_app.dart, package:super_app_manager/src/presentation/dialogs/un_authorized_mini_app_screen.dart, _app, captured, child, main (+4 more)

### Community 83 - "package:super_app_manager/src/l10n/super_app_manager_strings.dart"
Cohesion: 0.29
Nodes (6): GlobalKey, package:super_app_manager/src/l10n/super_app_manager_strings.dart, NavigationService, navigatorKey, openQrScanner, QrScannerCallback

### Community 84 - "shell_scroll_reporter.dart"
Cohesion: 0.13
Nodes (14): NavigatorObserver, didPop, didPush, didReplace, _firstVerticalScrollable, _report, _reportRoute, _shell (+6 more)

### Community 85 - "offline_bundle_test.dart"
Cohesion: 0.11
Nodes (17): Directory, package:archive/archive.dart, package:crypto/crypto.dart, package:super_app_manager/src/utils/external_link_policy.dart, OfflineBundleStore, ext, main, policy (+9 more)

### Community 88 - "bridge_origin_policy.dart"
Cohesion: 0.18
Nodes (10): allows, attach, BridgeOriginPolicy, of, originOf, origins, patterns, _policies (+2 more)

### Community 89 - "outbox_test.dart"
Cohesion: 0.15
Nodes (12): package:http/http.dart, package:http/testing.dart, _app, decodeResponse, enqueue, events, list, main (+4 more)

### Community 90 - "_CheckQrViewState"
Cohesion: 0.50
Nodes (5): CheckQrView, _CheckQrViewState, _MemoryPressureObserver, _CheckQrViewState, WidgetsBindingObserver

### Community 91 - "dart:async"
Cohesion: 0.15
Nodes (12): dart:async, package:flutter/foundation.dart, package:super_app_manager/src/mini_app_entity/mini_app_entity.dart, package:super_app_manager/src/offline/mini_app_bundle_server.dart, package:super_app_manager/src/offline/offline_bundle_store.dart, package:super_app_manager/src/offline/super_app_connectivity.dart, install, preload (+4 more)

### Community 92 - "drafts_handlers.dart"
Cohesion: 0.11
Nodes (25): DraftLimits get, ../../drafts/draft_storage.dart, ../../drafts/super_app_drafts.dart, DraftStorage get, List, GeoPoint, DraftRef, CapabilityHandler (+17 more)

### Community 93 - "super_app_drafts.dart"
Cohesion: 0.17
Nodes (11): draft_storage.dart, DraftLimits, limits, maxDraftBytes, maxDraftsPerMiniApp, maxKeyLength, storage, SuperAppDrafts (+3 more)

### Community 94 - "super_app_connectivity.dart"
Cohesion: 0.17
Nodes (11): package:connectivity_plus/connectivity_plus.dart, check, debugSetOnline, _listen, _listening, _online, _override, SuperAppConnectivity (+3 more)

### Community 95 - "appConfigProvider"
Cohesion: 0.21
Nodes (12): appConfigProvider, DeepLinkHandler, open, _AppConfigControls, build, HomeScreen, MiniAppHost, miniAppsProvider (+4 more)

### Community 96 - "auth_consent_sheet.dart"
Cohesion: 0.22
Nodes (8): allowed, _AuthConsentSheet, build, false, miniApp, scopes, showAuthConsentSheet, return allowed ??

### Community 97 - "ShellException"
Cohesion: 0.25
Nodes (7): Exception, message, originalException, ShellApiException, toString, ShellException, OfflineBundleException

### Community 98 - "host_screen_typedefs.dart"
Cohesion: 0.25
Nodes (7): AppBarBuilder, ErrorScreenBuilder, HostScreenType, LoadingScreenBuilder, OnPageScrolledCallback, UnauthorizedScreenBuilder, typedef

### Community 99 - "deep_link_handler.dart"
Cohesion: 0.17
Nodes (11): dispose, _links, messengerKey, navigatorKey, ref, start, package:app_links/app_links.dart, package:super_app_mobile/features/home/presentation/home_screen.dart (+3 more)

### Community 101 - "dart:io"
Cohesion: 0.20
Nodes (9): dart:io, dart:typed_data, package:path_provider/path_provider.dart, package:share_plus/share_plus.dart, capability, handle, dir, docs (+1 more)

### Community 102 - "external_link_dialog.dart"
Cohesion: 0.22
Nodes (8): build, _ExternalLinkDialog, false, miniApp, result, showExternalLinkDialog, uri, return result ??

### Community 103 - "static const"
Cohesion: 0.29
Nodes (6): ExternalLinkPolicy, _inPageSchemes, isExternal, localOrigin, miniAppUri, static const

### Community 104 - "package:iconsax/iconsax.dart"
Cohesion: 0.33
Nodes (5): ../l10n/super_app_manager_strings.dart, package:iconsax/iconsax.dart, showQrTipsDialog, strings, theme

### Community 105 - "app_config_provider.dart"
Cohesion: 0.20
Nodes (9): build, isDark, setExchangeToken, setLocale, setUser, themeMode, toggleTheme, bool get (+1 more)

### Community 106 - "shell_service.dart"
Cohesion: 0.25
Nodes (7): package:super_app_bridge/src/shell_operations.dart, package:super_app_bridge/src/shell_scroll_reporter.dart, package:super_app_bridge/src/shell_service_interface.dart, package:super_app_bridge/src/shell_service_mobile.dart, detectShellRuntime, getPlatformShellService, getShellService

### Community 107 - "super_app_host.dart"
Cohesion: 0.29
Nodes (6): deepLinkHosts, deepLinkScheme, id, SuperAppHost, static Set, static String?

### Community 108 - "dart:convert"
Cohesion: 0.22
Nodes (8): dart:convert, ImagePicker, package:image_picker/image_picker.dart, PickImageRequest, capability, handle, _picker, PickImageHandler

### Community 109 - "mini_app_host_controller.dart"
Cohesion: 0.11
Nodes (18): ../domain/repositories/i_mini_app_bridge_repository.dart, ../domain/repositories/mini_app_bridge_repository_impl.dart, package:super_app_common/models/app_config.dart, _bridge, canGoBack, copyWith, dispose, _disposed (+10 more)

### Community 110 - "ShellService"
Cohesion: 0.36
Nodes (8): Event, Fake, ShellOperations, ShellService, MobileShellService, WebShellService, _FakeShell, _FakeShell

### Community 112 - "auth.dart"
Cohesion: 0.11
Nodes (20): ../../auth/super_app_auth.dart, AccessToken, AuthCode, authorizationHeader, AuthRequest, code, expiresAt, fromJson (+12 more)

### Community 113 - "auth_consent_store.dart"
Cohesion: 0.13
Nodes (15): Future, package:path/path.dart, package:sqflite/sqflite.dart, AuthConsentStore, _database, _db, _factory, grant (+7 more)

### Community 114 - "auth_test.dart"
Cohesion: 0.13
Nodes (14): accessToken, allow, _app, authorize, codes, grant, _granted, grants (+6 more)

### Community 117 - "drafts_test.dart"
Cohesion: 0.20
Nodes (9): package:sqflite_common_ffi/sqflite_ffi.dart, _app, decodeResponse, _draft, main, response, _storageContract, user (+1 more)

### Community 120 - "package:flutter_inappwebview/flutter_inappwebview.dart"
Cohesion: 0.33
Nodes (5): package:flutter_inappwebview/flutter_inappwebview.dart, package:super_app_manager/src/utils/bridge_origin_policy.dart, _call, main, policy

### Community 121 - "AppConfig"
Cohesion: 0.33
Nodes (6): AppConfigFlutterX, AppConfigNotifier, Notifier, package:freezed_annotation/freezed_annotation.dart, AppConfig, fromJson

### Community 123 - "home_provider.dart"
Cohesion: 0.38
Nodes (6): build, homeRepositoryProvider, MiniAppsNotifier, AsyncNotifier, package:flutter_riverpod/flutter_riverpod.dart, package:super_app_mobile/features/home/domain/repositories/i_home_repository.dart

### Community 124 - "demo_auth_provider.dart"
Cohesion: 0.33
Nodes (5): accessToken, authorize, _opaque, _random, dart:math

### Community 125 - "SuperAppManagerStrings"
Cohesion: 1.00
Nodes (3): LocalizationsDelegate, SuperAppManagerLocalizations, SuperAppManagerStrings

### Community 127 - "_SuperAppState"
Cohesion: 0.50
Nodes (4): SuperApp, _SuperAppState, ConsumerState, ConsumerStatefulWidget

## Ambiguous Edges - Review These
- `super_app_bridge package` → `super_app_manager package`  [AMBIGUOUS]
  packages/super_app_bridge/pubspec.yaml · relation: conceptually_related_to
- `super_app_common package` → `super_app_mobile package`  [AMBIGUOUS]
  apps/super_app_mobile/pubspec.yaml · relation: references

## Knowledge Gaps
- **1468 isolated node(s):** `navigatorKey`, `service`, `shellService`, `_scroll`, `_events` (+1463 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **18 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **What is the exact relationship between `super_app_bridge package` and `super_app_manager package`?**
  _Edge tagged AMBIGUOUS (relation: conceptually_related_to) - confidence is low._
- **What is the exact relationship between `super_app_common package` and `super_app_mobile package`?**
  _Edge tagged AMBIGUOUS (relation: references) - confidence is low._
- **Why does `ShellService` connect `ShellService` to `camera_mini_app/lib/main.dart`, `shell_service_interface.dart`, `shell_operations.dart`, `shell_scroll_reporter.dart`?**
  _High betweenness centrality (0.018) - this node is a cross-community bridge._
- **Why does `_FakeShell` connect `ShellService` to `package:flutter_test/flutter_test.dart`?**
  _High betweenness centrality (0.007) - this node is a cross-community bridge._
- **What connects `navigatorKey`, `service`, `shellService` to the rest of the system?**
  _1468 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `loading_mini_app_screen.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.044444444444444446 - nodes in this community are weakly interconnected._
- **Should `failed_load_mini_app.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.041666666666666664 - nodes in this community are weakly interconnected._