import '../capability_handler.dart';
import 'alarm_handlers.dart';
import 'auth_handlers.dart';
import 'call_session_handler.dart';
import 'drafts_handlers.dart';
import 'launch_uri_handler.dart';
import 'notification_sound_handlers.dart';
import 'outbox_handlers.dart';
import 'pick_image_handler.dart';
import 'pick_location_handler.dart';
import 'print_form_handler.dart';
import 'save_file_handler.dart';
import 'scan_qr_handler.dart';
import 'share_handler.dart';

/// The handlers every shell provides out of the box.
List<CapabilityHandler<dynamic, dynamic>> defaultCapabilityHandlers() => [
  PickImageHandler(),
  const ScanQrHandler(),
  const PickLocationHandler(),
  const SaveFileHandler(),
  const ShareHandler(),
  const LaunchUriHandler(),
  SaveDraftHandler(),
  GetDraftHandler(),
  ListDraftsHandler(),
  DeleteDraftHandler(),
  ClearDraftsHandler(),
  EnqueueRequestHandler(),
  ListOutboxHandler(),
  RemoveOutboxItemHandler(),
  FlushOutboxHandler(),
  AuthorizeHandler(),
  GetAccessTokenHandler(),
  ScheduleAlarmHandler(),
  CancelAlarmHandler(),
  ListAlarmsHandler(),
  const SetCallActiveHandler(),
  const ReportIncomingCallHandler(),
  const ReportOutgoingCallHandler(),
  const EndCallHandler(),
  const UpdateCallHandler(),
  const TakePendingCallHandler(),
  const PrintFormHandler(),
  const GetNotificationSoundHandler(),
  const SetNotificationSoundHandler(),
];
