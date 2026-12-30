import 'package:material_ui/material_ui.dart';
import 'package:super_app_manager/super_app_manager.dart' show ShellColor;

/// The host's own colours in the payment sheet and over the gateway's page.
/// Left out, they are the shell's blue.
@immutable
class PaymentColors {
  const PaymentColors({
    this.button = ShellColor.confirm,
    this.onButton = Colors.white,
    Color? accent,
  }) : accent = accent ?? button;

  /// Fills the button that pays.
  final Color button;

  /// Its words and spinner. Must be readable on [button].
  final Color onButton;

  /// Icons and lines on the sheet itself, for a [button] too pale to be one.
  /// [button] when left out.
  final Color accent;
}
