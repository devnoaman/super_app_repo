import 'super_app_manager_strings.dart';

class SuperAppManagerStringsEn extends SuperAppManagerStrings {
  const SuperAppManagerStringsEn();

  @override
  String get cancel => 'Cancel';
  @override
  String get ok => 'OK';
  @override
  String get back => 'Back';
  @override
  String get close => 'Close';
  @override
  String get retry => 'Retry';
  @override
  String get retrying => 'Retrying...';
  @override
  String get sendReport => 'Send report';
  @override
  String get reportSentTitle => 'Report sent';
  @override
  String get reportSentMessage =>
      "Your report was sent successfully.\nWe'll look into the issue as soon as possible.";
  @override
  String get reportFailed => "Couldn't send the report. Please try again.";

  @override
  String get reload => 'Reload';
  @override
  String get aboutApp => 'About app';
  @override
  String get aboutSection => 'About';
  @override
  String get requiredPermissions => 'Required permissions';
  @override
  String get gotIt => 'Got it';
  @override
  String get version => 'Version';
  @override
  String get minRequiredVersion => 'Min. required';
  @override
  String get verifying => 'Verifying...';
  @override
  String loadError(String error) => 'Error: $error';

  @override
  String externalLinkTitle(String appName) => 'Leaving $appName';
  @override
  String get externalLinkMessage =>
      'This link takes you outside this mini app. Open it in your browser?';
  @override
  String get proceed => 'Proceed';
  @override
  String couldNotOpenLink(String target) => 'Could not open $target';

  @override
  String authConsentTitle(String appName) => '$appName wants to sign you in';
  @override
  String get authConsentMessage =>
      'It will be able to see the following. You can revoke this in '
      'settings.';
  @override
  String get authScopeIdentity => 'Your account ID';
  @override
  String authScopeLabel(String scope) => switch (scope) {
    'profile' => 'Your name and photo',
    'email' => 'Your email address',
    'phone' => 'Your phone number',
    _ => scope,
  };
  @override
  String get allow => 'Allow';

  @override
  String get failedNetworkTitle => "Couldn't connect to the network";
  @override
  String get failedTimeoutTitle => 'Connection timed out';
  @override
  String get failedServerTitle => 'Server error';
  @override
  String get failedNotFoundTitle => 'App not found';
  @override
  String get failedUnknownTitle => 'Failed to load the app';
  @override
  String get failedNetworkMessage =>
      "Couldn't reach the app.\nCheck your internet connection and try again.";
  @override
  String get failedTimeoutMessage =>
      'Loading took longer than expected.\nPlease try again.';
  @override
  String get failedServerMessage =>
      "The server ran into a problem.\nWe're working on fixing it.";
  @override
  String get failedNotFoundMessage =>
      "This app couldn't be found.\nIt may have been moved or removed.";
  @override
  String get failedUnknownMessage =>
      'An unexpected error occurred while loading the app.\nPlease try again.';
  @override
  String get failedNetworkHint =>
      'Check your internet connection or try a different network.';
  @override
  String get failedTimeoutHint =>
      'The network may be slow. Try again or wait a moment.';
  @override
  String get failedServerHint =>
      'The problem is on the server side. Please send a report so we can follow up.';
  @override
  String get failedNotFoundHint =>
      "Contact support to check the app's address.";
  @override
  String get failedUnknownHint =>
      'Try again, or send a report if the problem continues.';
  @override
  String get errorBadge => 'Error';
  @override
  String get diagnosticsTitle => 'Diagnostics';
  @override
  String get diagnosticWorking => 'Working';
  @override
  String get diagnosticFailed => 'Failed';
  @override
  String get errorCode => 'Error code';
  @override
  String get diagInternet => 'Internet connection';
  @override
  String get diagServerReachable => 'Server reachable';
  @override
  String get diagNetworkSettings => 'Network settings';
  @override
  String get diagServerResponse => 'Server response';
  @override
  String get diagLocalResources => 'Local resources';
  @override
  String get diagServerStatus => 'Server status';
  @override
  String get diagDataIntegrity => 'Data integrity';
  @override
  String get diagAppAddress => 'App address';
  @override
  String get diagAccess => 'Access permission';
  @override
  String get diagErrorCause => 'Error cause';

  @override
  String get unauthorizedApiKeyTitle => 'Invalid key';
  @override
  String get unauthorizedVersionTitle => 'Access denied';
  @override
  String get unauthorizedApiKeyMessage =>
      "This app can't run right now\nbecause its key couldn't be verified.";
  @override
  String get unauthorizedVersionMessage =>
      "This app can't run right now\nbecause its version couldn't be verified.";
  @override
  String get unauthorizedApiKeyBadge => 'Key error';
  @override
  String get unauthorizedVersionBadge => 'Blocked';
  @override
  String get errorDetails => 'Error details';
  @override
  String get invalidApiKeyMessage =>
      'The API key is invalid or expired.\nPlease contact the service provider.';
  @override
  String get invalidApiKeyHint =>
      'Make sure the connection key is valid and try again.';
  @override
  String get versionDetails => 'Version details';
  @override
  String get currentVersion => 'Current version';
  @override
  String get requiredVersion => 'Required version';
  @override
  String get updateAppHint => 'Please update the app to access this service.';

  @override
  String get loadingStepIdentity => 'Verifying identity';
  @override
  String get loadingStepResources => 'Loading resources';
  @override
  String get loadingStepEnvironment => 'Preparing environment';
  @override
  String get loadingStepServer => 'Connecting to server';
  @override
  String get loading => 'Loading';
  @override
  String get loadingBadge => 'Loading';
  @override
  String get loadingProgress => 'Loading progress';

  @override
  String get saveFile => 'Save file';
  @override
  String get saveFileSubtitle =>
      'Review the file details and choose where to save it';
  @override
  String get incomingFile => 'Incoming';
  @override
  String get fileName => 'File name';
  @override
  String get fileNameHint => 'Enter a file name';
  @override
  String get fileNameTip => 'You can rename the file before saving';
  @override
  String get saving => 'Saving...';
  @override
  String get saved => 'Saved';
  @override
  String get saveFailed => 'Something went wrong';

  @override
  String get qrPointCamera => 'Point the camera at the QR code';
  @override
  String get qrTroubleReading => 'Having trouble scanning?';
  @override
  String get qrHowToUse => 'How to use the scanner';
  @override
  List<String> get qrTips => const [
    'Fit the whole code inside the frame.',
    'Hold the phone steady, 15–30 cm from the code.',
    'Turn on the flash in low light.',
    'Avoid glare and reflections on the code.',
  ];
  @override
  String get cameraError => 'Camera error';
  @override
  String get qrScanner => 'QR scanner';
  @override
  String get simulateScan => 'Simulate scan';

  @override
  String get selectThisLocation => 'Select this location';
  @override
  String get setLocation => 'Set location';
}
