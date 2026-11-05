# Graph Report - super_app_repo  (2026-11-03)

## Corpus Check
- 81 files · ~29,950 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1108 nodes · 1531 edges · 73 communities (64 shown, 9 thin omitted)
- Extraction: 98% EXTRACTED · 2% INFERRED · 0% AMBIGUOUS · INFERRED: 27 edges (avg confidence: 0.91)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `e6d4d7db`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- loading_mini_app_screen.dart
- failed_load_mini_app.dart
- mini_app_host_provider.dart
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
- package:flutter/material.dart
- super_app_manager package
- shell_event.dart
- events_handler.dart
- StatefulWidget
- app_config_provider.dart
- shell_service_mobile.dart
- get_current_location.dart
- .application
- qr_scan_screen.dart
- check_qr_view.dart
- shell_service_interface.dart
- How to Create a New Mini App
- ShellService
- State
- super_app_common (Shared Language)
- _CheckQrViewState
- super_app_mobile package
- camera_mini_app/web/manifest.json
- super_app_mobile/web/manifest.json
- super_app_common - The Shared Language
- shell_capability.dart
- num
- JS Bridge
- Melos
- shell_service.dart
- BuildContext
- super_app_common.dart
- camera_mini_app/MainActivity.kt
- super_app_mobile/MainActivity.kt
- double
- ShellService
- package:super_app_common/super_app_common.dart
- bridge_debugger.dart
- token.dart
- DateFormation
- shared.dart
- super_app_bridge.dart
- capability_registry_test.dart
- web_user_events.dart
- capabilities.dart
- shared/README.md
- super_app_bridge/README.md
- super_app_common/README.md
- super_app_manager/README.md
- host_screen_typedefs.dart
- _MiniAppHostScreenState
- graphify_sync.sh
- package:super_app_manager/super_app_manager.dart
- legacy_bridge_adapter.dart
- StatefulHookConsumerWidget
- action_button.dart
- dev_mini_app.sh
- CapabilityHandler
- capability_registry.dart
- default_handlers.dart
- pick_image_handler.dart
- _MiniAppHostBar

## God Nodes (most connected - your core abstractions)
1. `super_app_manager package` - 15 edges
2. `ShellCapability` - 10 edges
3. `super_app_common (Shared Language)` - 10 edges
4. `super_app_mobile package` - 10 edges
5. `CapabilityHandler` - 8 edges
6. `camera_mini_app package` - 8 edges
7. `ShellService` - 8 edges
8. `AppConfig` - 7 edges
9. `ShellEvent` - 7 edges
10. `MiniAppStatus` - 7 edges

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

## Communities (73 total, 9 thin omitted)

### Community 0 - "loading_mini_app_screen.dart"
Cohesion: 0.04
Nodes (48): CustomPainter, Offset, _SpinnerPainter, _SpinnerPainter, _accent, accentColor, _accentDark, _accentLight (+40 more)

### Community 1 - "failed_load_mini_app.dart"
Cohesion: 0.04
Nodes (46): _accent, accentColor, _accentDark, _accentLight, bottomColor, build, color, createState (+38 more)

### Community 2 - "mini_app_host_provider.dart"
Cohesion: 0.05
Nodes (41): AsyncNotifier, bridge_repository_provider.dart, dart:async, ../domain/repositories/i_mini_app_bridge_repository.dart, ../domain/repositories/mini_app_bridge_repository_impl.dart, package:flutter_riverpod/flutter_riverpod.dart, package:super_app_common/models/app_config.dart, package:super_app_manager/src/models/mini_app_status.dart (+33 more)

### Community 3 - "mini_app_host_screen.dart"
Cohesion: 0.05
Nodes (40): dialogs/failed_load_mini_app.dart, package:flutter_popup/flutter_popup.dart, package:super_app_manager/src/debug/bridge_debugger.dart, package:super_app_manager/src/framework/di_accessor_container.dart, package:super_app_manager/src/presentation/dialogs/loading_mini_app_screen.dart, package:super_app_manager/src/presentation/dialogs/un_authorized_mini_app_screen.dart, package:super_app_manager/src/utils/web_user_events.dart, package:watcher/watcher.dart (+32 more)

### Community 4 - "file_save_screen.dart"
Cohesion: 0.05
Nodes (41): File, IconData get, _accent, accentColor, _accentDark, _accentLight, bottomColor, build (+33 more)

### Community 5 - "shell_context.dart"
Cohesion: 0.17
Nodes (11): ../capabilities/shell_context.dart, ../framework/di_accessor_container.dart, package:flutter/widgets.dart, miniApp, navigatorKey, ShellContext, AppOperations, getConfiguration (+3 more)

### Community 6 - "extentions.dart"
Cohesion: 0.05
Nodes (39): BorderRadiusGeometry get, double get, Duration get, EdgeInsetsGeometry get, package:intl/intl.dart, allPadding, bottomPadding, cRadius (+31 more)

### Community 7 - "un_authorized_mini_app_screen.dart"
Cohesion: 0.05
Nodes (39): Animation, dart:math, _accent, accentColor, _accentDark, _accentLight, _badgeColor, _badgeLabel (+31 more)

### Community 8 - "camera_mini_app/lib/main.dart"
Cohesion: 0.06
Nodes (37): build, child, createState, _DevConfigOverlay, DownloadSuperAppScreen, _handleFileSave, _handleLaunchUri, _handleLocation (+29 more)

### Community 9 - "mini_app_bridge_repository_impl.dart"
Cohesion: 0.12
Nodes (16): ../capabilities/capability_registry.dart, ../debug/bridge_debugger.dart, i_mini_app_bridge_repository.dart, ../../legacy/legacy_bridge_adapter.dart, ../mini_app_entity/mini_app_entity.dart, ../../models/mini_app_status.dart, package:flutter_inappwebview/flutter_inappwebview.dart, IMiniAppBridgeRepository (+8 more)

### Community 10 - "StatelessWidget"
Cohesion: 0.06
Nodes (34): _AnimatedBackground, _FileIcon, _FileInfoCard, _MetaChip, _RenameCard, _SecondaryButton, _AnimatedBackground, _AppInfoCard (+26 more)

### Community 11 - "home_screen.dart"
Cohesion: 0.07
Nodes (26): appData, color, icon, _InfoIconButton, _isDark, _isDarkColor, isScrolled, label (+18 more)

### Community 12 - "shell_service_web.dart"
Cohesion: 0.09
Nodes (21): @JS, dart:js_interop, dart:js_interop_unsafe, JSString, package:web/web.dart, apiKey, _callHandler, canDebugUpdateConfig (+13 more)

### Community 13 - "package:flutter/material.dart"
Cohesion: 0.33
Nodes (6): package:flutter/material.dart, package:super_app_manager/src/components/check_qr_view.dart, build, createState, ScannerViewDialog, _ScannerViewDialogState

### Community 14 - "super_app_manager package"
Cohesion: 0.12
Nodes (19): No Direct Plugin Dependencies in Mini Apps, camera_mini_app package, url_launcher, camera_mini_app, super_app_bridge package, web (package:web), freezed, json_serializable (+11 more)

### Community 15 - "shell_event.dart"
Cohesion: 0.15
Nodes (17): Object?, base64Data, error, FileSaveResultEvent, latitude, LaunchUriEvent, LocationUpdateEvent, longitude (+9 more)

### Community 16 - "events_handler.dart"
Cohesion: 0.10
Nodes (20): EventsHandler, getConfiguration, handlerName, onConfigChanged, onFileSave, onFileSaveResult, onLaunchUriCall, onLaunchUriResult (+12 more)

### Community 17 - "StatefulWidget"
Cohesion: 0.12
Nodes (19): FileSaveScreen, _FileSaveScreenState, _MiniSpinner, _PrimaryButton, _SpinningDownload, GetCurrentLocation, FailedToLoadMiniAppScreen, _FailedToLoadMiniAppScreenState (+11 more)

### Community 18 - "app_config_provider.dart"
Cohesion: 0.08
Nodes (27): @freezed, AppConfigFlutterX, AppConfigNotifier, build, isDark, setExchangeToken, setLocale, themeMode (+19 more)

### Community 19 - "shell_service_mobile.dart"
Cohesion: 0.12
Nodes (16): Future, apiKey, canDebugUpdateConfig, _config, debugUpdateConfig, dispose, emitEvent, _eventController (+8 more)

### Community 20 - "get_current_location.dart"
Cohesion: 0.12
Nodes (15): AnimationController, Completer, dart:developer, package:easy_debouncer/easy_debouncer.dart, package:flutter_animate/flutter_animate.dart, package:geolocator/geolocator.dart, package:iconsax/iconsax.dart, package:lottie/lottie.dart (+7 more)

### Community 21 - ".application"
Cohesion: 0.15
Nodes (12): AppDelegate, Any, Bool, UIApplication, AppDelegate, Any, Bool, UIApplication (+4 more)

### Community 22 - "qr_scan_screen.dart"
Cohesion: 0.12
Nodes (15): Barcode?, ../components/action_button.dart, MobileScannerController?, package:hooks_riverpod/hooks_riverpod.dart, package:mobile_scanner/mobile_scanner.dart, _barcode, build, controller (+7 more)

### Community 23 - "check_qr_view.dart"
Cohesion: 0.12
Nodes (15): HookConsumerWidget, package:flutter_hooks/flutter_hooks.dart, package:permission_handler/permission_handler.dart, package:super_app_manager/src/components/action_button.dart, _barcode, build, controller, createState (+7 more)

### Community 24 - "shell_service_interface.dart"
Cohesion: 0.12
Nodes (20): @Deprecated, canDebugUpdateConfig, config, debugUpdateConfig, dispose, emitEvent, _emitResult, events (+12 more)

### Community 25 - "How to Create a New Mini App"
Cohesion: 0.23
Nodes (15): AppOperations, getPlatformShellService(), In Super App (Web) Run Mode, InAppWebView, dart:js_interop JS Bridge, How to Create a New Mini App, MobileShellService, Android/iOS Native Permission Configuration (+7 more)

### Community 26 - "ShellService"
Cohesion: 0.18
Nodes (13): AppOperations, AppOperations.navigatorKey, Conditional Imports Platform Detection, getPlatformShellService(), LocationUpdateEvent, MobileShellService, Adding New Features Workflow, PictureTakenEvent (+5 more)

### Community 27 - "State"
Cohesion: 0.29
Nodes (13): _MiniSpinner, _MiniSpinnerState, _PrimaryButtonState, _SpinningDownloadState, _GetCurrentLocationState, _MiniSpinnerState, _PrimaryButtonState, _PulseDotState (+5 more)

### Community 28 - "super_app_common (Shared Language)"
Cohesion: 0.24
Nodes (12): camera_mini_app (Example Mini App), freezed, json_serializable, MiniAppEntity, MiniAppHostScreen, Riverpod, super_app_bridge (Communication Abstraction), super_app_common (Shared Language) (+4 more)

### Community 29 - "_CheckQrViewState"
Cohesion: 0.60
Nodes (5): CheckQrView, ConsumerState, _CheckQrViewState, _CheckQrViewState, WidgetsBindingObserver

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
Cohesion: 0.07
Nodes (28): Exception, Function, message, originalException, ShellApiException, toString, cancelled, code (+20 more)

### Community 35 - "num"
Cohesion: 0.33
Nodes (6): num, BorderExtension, NumDurationExtensions, Paddinator, PriceFormatter, SpacingHelper

### Community 36 - "JS Bridge"
Cohesion: 0.40
Nodes (5): InAppWebView, JS Bridge, js (legacy JS interop), flutter_inappwebview, flutter_inappwebview

### Community 37 - "Melos"
Cohesion: 0.40
Nodes (5): Melos, Super App Monorepo, melos, super_app_repo workspace root, Melos Workspace

### Community 38 - "shell_service.dart"
Cohesion: 0.33
Nodes (5): package:super_app_bridge/src/shell_operations.dart, package:super_app_bridge/src/shell_service_interface.dart, package:super_app_bridge/src/shell_service_mobile.dart, getPlatformShellService, getShellService

### Community 39 - "BuildContext"
Cohesion: 0.50
Nodes (4): BuildContext, SizingFromContext, TextDirectionality, ThemeHelper

### Community 40 - "super_app_common.dart"
Cohesion: 0.33
Nodes (5): ./capabilities/capabilities.dart, ./capabilities/shell_capability.dart, ./events_handler.dart, ./models/app_config.dart, ./models/shell_event.dart

### Community 43 - "double"
Cohesion: 0.67
Nodes (3): double, PriceFormation, SymetricalPadding

### Community 44 - "ShellService"
Cohesion: 0.60
Nodes (5): Event, ShellOperations, ShellService, MobileShellService, WebShellService

### Community 45 - "package:super_app_common/super_app_common.dart"
Cohesion: 0.10
Nodes (25): ../capability_handler.dart, ../../components/check_qr_view.dart, ../../components/file_save_screen.dart, ../../components/get_current_location.dart, package:google_maps_flutter/google_maps_flutter.dart, package:path_provider/path_provider.dart, package:share_plus/share_plus.dart, package:super_app_common/super_app_common.dart (+17 more)

### Community 46 - "bridge_debugger.dart"
Cohesion: 0.09
Nodes (21): InAppWebViewController?, addDebugJavaScriptHandler, _androidDebuggingEnabled, _appNames, attach, BridgeDebugControllerX, BridgeDebugger, enabled (+13 more)

### Community 53 - "capability_registry_test.dart"
Cohesion: 0.08
Nodes (22): dart:typed_data, package:flutter_test/flutter_test.dart, package:super_app_manager/src/capabilities/capability_handler.dart, package:super_app_manager/src/capabilities/capability_registry.dart, package:super_app_manager/src/capabilities/shell_context.dart, openUri, pickImage, pickLocation (+14 more)

### Community 54 - "web_user_events.dart"
Cohesion: 0.33
Nodes (5): dart:collection, all, WebUserEvents, static final, UserScript

### Community 55 - "capabilities.dart"
Cohesion: 0.08
Nodes (25): all, bytes, Capabilities, fileName, fromJson, _ignore, ImagePickSource, latitude (+17 more)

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

### Community 60 - "host_screen_typedefs.dart"
Cohesion: 0.29
Nodes (6): AppBarBuilder, ErrorScreenBuilder, HostScreenType, LoadingScreenBuilder, OnPageScrolledCallback, UnauthorizedScreenBuilder

### Community 61 - "_MiniAppHostScreenState"
Cohesion: 0.50
Nodes (4): build, MiniAppHostScreen, _MiniAppHostScreenState, miniAppHostProvider

### Community 63 - "package:super_app_manager/super_app_manager.dart"
Cohesion: 0.08
Nodes (29): appConfigProvider, getAvailableMiniApps, IHomeRepository, _devMiniApp, getAvailableMiniApps, HomeRepositoryImpl, _AppConfigControls, build (+21 more)

### Community 64 - "legacy_bridge_adapter.dart"
Cohesion: 0.14
Nodes (13): _bytes, capability, ctx, _dataIfOk, handlerName, _jsonArg, _LegacyRoute, _okOrError (+5 more)

### Community 65 - "StatefulHookConsumerWidget"
Cohesion: 0.67
Nodes (3): CheckQrView, CheckQrView, StatefulHookConsumerWidget

### Community 66 - "action_button.dart"
Cohesion: 0.18
Nodes (11): Color, IconData, package:super_app_manager/src/utils/extentions.dart, ActionsButton, backgroundColor, build, ActionsButton, backgroundColor (+3 more)

### Community 68 - "CapabilityHandler"
Cohesion: 0.17
Nodes (12): GeoPoint, PickImageRequest, SaveFileRequest, ShareRequest, CapabilityHandler, LaunchUriHandler, PickImageHandler, PickLocationHandler (+4 more)

### Community 69 - "capability_registry.dart"
Cohesion: 0.18
Nodes (10): handlers/default_handlers.dart, Map, CapabilityRegistry, dispatch, _handlers, instance, register, supports (+2 more)

### Community 70 - "default_handlers.dart"
Cohesion: 0.25
Nodes (7): launch_uri_handler.dart, defaultCapabilityHandlers, pick_image_handler.dart, pick_location_handler.dart, save_file_handler.dart, scan_qr_handler.dart, share_handler.dart

### Community 71 - "pick_image_handler.dart"
Cohesion: 0.29
Nodes (6): dart:convert, ImagePicker, package:image_picker/image_picker.dart, capability, handle, _picker

## Ambiguous Edges - Review These
- `super_app_bridge package` → `super_app_manager package`  [AMBIGUOUS]
  packages/super_app_bridge/pubspec.yaml · relation: conceptually_related_to
- `super_app_common package` → `super_app_mobile package`  [AMBIGUOUS]
  apps/super_app_mobile/pubspec.yaml · relation: references

## Knowledge Gaps
- **578 isolated node(s):** `navigatorKey`, `service`, `shellService`, `child`, `_imageData` (+573 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **9 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **What is the exact relationship between `super_app_bridge package` and `super_app_manager package`?**
  _Edge tagged AMBIGUOUS (relation: conceptually_related_to) - confidence is low._
- **What is the exact relationship between `super_app_common package` and `super_app_mobile package`?**
  _Edge tagged AMBIGUOUS (relation: references) - confidence is low._
- **Why does `LaunchUriHandler` connect `CapabilityHandler` to `package:super_app_common/super_app_common.dart`?**
  _High betweenness centrality (0.022) - this node is a cross-community bridge._
- **Why does `ShellException` connect `shell_capability.dart` to `capability_registry_test.dart`?**
  _High betweenness centrality (0.021) - this node is a cross-community bridge._
- **Why does `ShellCapability` connect `package:super_app_common/super_app_common.dart` to `legacy_bridge_adapter.dart`, `shell_capability.dart`, `capability_registry_test.dart`, `pick_image_handler.dart`?**
  _High betweenness centrality (0.020) - this node is a cross-community bridge._
- **What connects `navigatorKey`, `service`, `shellService` to the rest of the system?**
  _578 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `loading_mini_app_screen.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.04081632653061224 - nodes in this community are weakly interconnected._