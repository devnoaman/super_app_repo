import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';
import 'package:super_app_manager/super_app_manager.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Failure reason enum
// ─────────────────────────────────────────────────────────────────────────────

enum MiniAppFailureReason {
  network,
  timeout,
  serverError,
  notFound,
  unknown,
}

class FailedToLoadMiniAppScreen extends StatefulWidget {
  const FailedToLoadMiniAppScreen({
    super.key,
    required this.miniApp,
    required this.reason,
    this.onRetry,
    this.errorCode,
    this.onReport,
  });

  final MiniAppEntity miniApp;
  final MiniAppFailureReason reason;

  /// Called when user taps retry. If null the retry button is hidden.
  final VoidCallback? onRetry;

  /// Sends a report and resolves `true` on success. If null the report
  /// button is hidden.
  final Future<bool> Function()? onReport;

  /// Optional raw error code to display (e.g. "ERR_CONNECTION_REFUSED").
  final String? errorCode;

  @override
  State<FailedToLoadMiniAppScreen> createState() =>
      _FailedToLoadMiniAppScreenState();
}

class _FailedToLoadMiniAppScreenState extends State<FailedToLoadMiniAppScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entryController;
  late final AnimationController _pulseController;
  late final AnimationController _rotateController;
  late final AnimationController _shakeController;

  late final Animation<double> _fadeIn;
  late final Animation<Offset> _slideUp;
  late final Animation<double> _scaleIn;
  late final Animation<double> _pulse;
  late final Animation<double> _shake;

  bool _retrying = false;

  @override
  void initState() {
    super.initState();

    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _rotateController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _fadeIn = CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOut,
    );
    _slideUp =
        Tween<Offset>(
          begin: const Offset(0, 0.15),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: _entryController, curve: Curves.easeOut),
        );
    _scaleIn = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.0, 0.7, curve: Curves.elasticOut),
      ),
    );
    _pulse = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _shake = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticOut),
    );

    _entryController.forward();
    // Trigger initial shake after entry
    Future.delayed(const Duration(milliseconds: 1000), () {
      if (mounted) _shakeController.forward();
    });
  }

  @override
  void dispose() {
    _entryController.dispose();
    _pulseController.dispose();
    _rotateController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  // ── Accent color ──────────────────────────────────────────────────────────

  Color get _accent => widget.miniApp.primaryColor;
  Color get _accentDark =>
      HSLColor.fromColor(_accent).withLightness(0.28).toColor();
  Color get _accentLight => HSLColor.fromColor(
    _accent,
  ).withLightness(0.55).withSaturation(0.9).toColor();

  // ── Reason-driven getters ─────────────────────────────────────────────────

  IconData get _icon => switch (widget.reason) {
    MiniAppFailureReason.network => Iconsax.wifi_square,
    MiniAppFailureReason.timeout => Iconsax.clock,
    MiniAppFailureReason.serverError => Iconsax.cpu,
    MiniAppFailureReason.notFound => Iconsax.search_status,
    MiniAppFailureReason.unknown => Iconsax.warning_2,
  };

  String get _headline => switch (widget.reason) {
    MiniAppFailureReason.network => context.samStrings.failedNetworkTitle,
    MiniAppFailureReason.timeout => context.samStrings.failedTimeoutTitle,
    MiniAppFailureReason.serverError => context.samStrings.failedServerTitle,
    MiniAppFailureReason.notFound => context.samStrings.failedNotFoundTitle,
    MiniAppFailureReason.unknown => context.samStrings.failedUnknownTitle,
  };

  String get _subtitle => switch (widget.reason) {
    MiniAppFailureReason.network => context.samStrings.failedNetworkMessage,
    MiniAppFailureReason.timeout => context.samStrings.failedTimeoutMessage,
    MiniAppFailureReason.serverError => context.samStrings.failedServerMessage,
    MiniAppFailureReason.notFound => context.samStrings.failedNotFoundMessage,
    MiniAppFailureReason.unknown => context.samStrings.failedUnknownMessage,
  };

  Color get _errorColor => switch (widget.reason) {
    MiniAppFailureReason.network => Color(0xFF3B8BD4),
    MiniAppFailureReason.timeout => Colors.orange,
    MiniAppFailureReason.serverError => Colors.red,
    MiniAppFailureReason.notFound => Colors.purple,
    MiniAppFailureReason.unknown => Colors.red,
  };

  List<_DiagnosticItem> get _diagnostics => switch (widget.reason) {
    MiniAppFailureReason.network => [
      _DiagnosticItem(label: context.samStrings.diagInternet, status: false),
      _DiagnosticItem(
        label: context.samStrings.diagServerReachable,
        status: false,
      ),
      _DiagnosticItem(
        label: context.samStrings.diagNetworkSettings,
        status: true,
      ),
    ],
    MiniAppFailureReason.timeout => [
      _DiagnosticItem(label: context.samStrings.diagInternet, status: true),
      _DiagnosticItem(
        label: context.samStrings.diagServerResponse,
        status: false,
      ),
      _DiagnosticItem(
        label: context.samStrings.diagLocalResources,
        status: true,
      ),
    ],
    MiniAppFailureReason.serverError => [
      _DiagnosticItem(label: context.samStrings.diagInternet, status: true),
      _DiagnosticItem(
        label: context.samStrings.diagServerStatus,
        status: false,
      ),
      _DiagnosticItem(
        label: context.samStrings.diagDataIntegrity,
        status: false,
      ),
    ],
    MiniAppFailureReason.notFound => [
      _DiagnosticItem(label: context.samStrings.diagInternet, status: true),
      _DiagnosticItem(label: context.samStrings.diagAppAddress, status: false),
      _DiagnosticItem(label: context.samStrings.diagAccess, status: true),
    ],
    MiniAppFailureReason.unknown => [
      _DiagnosticItem(label: context.samStrings.diagInternet, status: true),
      _DiagnosticItem(label: context.samStrings.diagServerStatus, status: true),
      _DiagnosticItem(label: context.samStrings.diagErrorCause, status: false),
    ],
  };

  // ── Retry handler ─────────────────────────────────────────────────────────

  bool _reporting = false;

  Future<void> _onRetry() async {
    if (_retrying || widget.onRetry == null) return;
    setState(() => _retrying = true);
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    widget.onRetry!();
    setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bgTop = isDark
        ? Color.lerp(_accentDark, Colors.black, 0.6)!
        : Color.lerp(_accentLight, Colors.white, 0.55)!;
    final bgBottom = isDark ? const Color(0xFF0D0D0D) : const Color(0xFFF0F2F5);

    return Scaffold(
      backgroundColor: bgBottom,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          // ── Animated background ──────────────────────────────────────
          _AnimatedBackground(
            topColor: bgTop,
            bottomColor: bgBottom,
            accentColor: _accent,
            rotateController: _rotateController,
          ),

          // ── Content ──────────────────────────────────────────────────
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: FadeTransition(
                    opacity: _fadeIn,
                    child: SlideTransition(
                      position: _slideUp,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                        child: Column(
                          children: [
                            // ── Error icon ───────────────────────
                            ScaleTransition(
                              scale: _scaleIn,
                              child: AnimatedBuilder(
                                animation: Listenable.merge([
                                  _pulseController,
                                  _shakeController,
                                ]),
                                builder: (context, _) {
                                  // Horizontal shake offset
                                  final shakeX = _shakeController.isAnimating
                                      ? math.sin(_shake.value * math.pi * 6) *
                                            10
                                      : 0.0;
                                  return Transform.translate(
                                    offset: Offset(shakeX, 0),
                                    child: _ErrorIcon(
                                      accentColor: _accent,
                                      errorColor: _errorColor,
                                      pulseScale: _pulse.value,
                                      size: math.min(size.width * 0.32, 130),
                                      icon: _icon,
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 28),

                            // ── Headline ─────────────────────────
                            Text(
                              _headline,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _subtitle,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: isDark ? Colors.white60 : Colors.black54,
                                height: 1.6,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 28),

                            // ── App identity card ────────────────
                            _AppInfoCard(
                              miniApp: widget.miniApp,
                              accent: _accent,
                              errorColor: _errorColor,
                              isDark: isDark,
                            ),
                            const SizedBox(height: 16),

                            // ── Diagnostics card ─────────────────
                            _DiagnosticsCard(
                              accent: _accent,
                              errorColor: _errorColor,
                              isDark: isDark,
                              diagnostics: _diagnostics,
                              errorCode: widget.errorCode,
                              reason: widget.reason,
                            ),
                            const SizedBox(height: 32),

                            // ── Retry CTA ────────────────────────
                            if (widget.onRetry != null) ...[
                              _PrimaryButton(
                                label: context.samStrings.retry,
                                icon: Iconsax.refresh,
                                color: _accent,
                                isLoading: _retrying,
                                onTap: _onRetry,
                              ),
                              const SizedBox(height: 12),
                            ],

                            // ── Back CTA ─────────────────────────
                            _SecondaryButton(
                              label: context.samStrings.back,
                              icon: Iconsax.arrow_left_1,
                              color: _accent,
                              isDark: isDark,
                              onTap: () => Navigator.of(context).pop(),
                            ),

                            // ── Report CTA ────────────────────────
                            if (widget.onReport != null) ...[
                              const SizedBox(height: 12),
                              _SecondaryButton(
                                label: context.samStrings.sendReport,
                                icon: Iconsax.send_1,
                                color: _errorColor,
                                isDark: isDark,
                                onTap: _onReport,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onReport() async {
    if (_reporting) return;
    _reporting = true;
    bool sent;
    try {
      sent = await widget.onReport!();
    } catch (_) {
      sent = false;
    } finally {
      _reporting = false;
    }
    if (!mounted) return;
    if (sent) {
      showDialog<void>(
        context: context,
        builder: (ctx) => _ReportDialog(accent: _accent),
      );
    } else {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.samStrings.reportFailed)),
      );
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Animated Mesh Background
// ─────────────────────────────────────────────────────────────────────────────

class _AnimatedBackground extends StatelessWidget {
  const _AnimatedBackground({
    required this.topColor,
    required this.bottomColor,
    required this.accentColor,
    required this.rotateController,
  });
  final Color topColor;
  final Color bottomColor;
  final Color accentColor;
  final AnimationController rotateController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: rotateController,
      builder: (context, _) {
        final angle = rotateController.value * 2 * math.pi;
        return Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [topColor, bottomColor],
                ),
              ),
            ),
            Positioned(
              top: -80,
              right: -60,
              child: Transform.rotate(
                angle: angle,
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        accentColor.withOpacity(0.18),
                        accentColor.withOpacity(0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 40,
              left: -40,
              child: Transform.rotate(
                angle: -angle * 0.7,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        accentColor.withOpacity(0.12),
                        accentColor.withOpacity(0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Error Icon with shake + glow
// ─────────────────────────────────────────────────────────────────────────────

class _ErrorIcon extends StatelessWidget {
  const _ErrorIcon({
    required this.accentColor,
    required this.errorColor,
    required this.pulseScale,
    required this.size,
    required this.icon,
  });
  final Color accentColor;
  final Color errorColor;
  final double pulseScale;
  final double size;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size + 40,
      height: size + 40,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Outer glow ring
          Transform.scale(
            scale: pulseScale,
            child: Container(
              width: size + 36,
              height: size + 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: errorColor.withOpacity(0.07 * pulseScale),
                border: Border.all(
                  color: errorColor.withOpacity(0.15),
                  width: 1,
                ),
              ),
            ),
          ),
          // Middle glow ring
          Transform.scale(
            scale: pulseScale,
            child: Container(
              width: size + 18,
              height: size + 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: errorColor.withOpacity(0.10 * pulseScale),
              ),
            ),
          ),
          // Icon container
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  errorColor.withOpacity(0.22),
                  errorColor.withOpacity(0.06),
                ],
              ),
              border: Border.all(
                color: errorColor.withOpacity(0.35),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: errorColor.withOpacity(0.28),
                  blurRadius: 24,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Icon(
              icon,
              size: size * 0.46,
              color: errorColor,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// App Identity Card
// ─────────────────────────────────────────────────────────────────────────────

class _AppInfoCard extends StatelessWidget {
  const _AppInfoCard({
    required this.miniApp,
    required this.accent,
    required this.errorColor,
    required this.isDark,
  });
  final MiniAppEntity miniApp;
  final Color accent;
  final Color errorColor;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark
        ? Colors.white.withOpacity(0.06)
        : Colors.white.withOpacity(0.75);
    final borderColor = isDark
        ? Colors.white.withOpacity(0.1)
        : Colors.black.withOpacity(0.06);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.3 : 0.07),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          // App logo
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: accent.withOpacity(0.15),
              border: Border.all(color: accent.withOpacity(0.25)),
            ),
            child: (miniApp.logoUrl != null) && miniApp.logoUrl!.isNotEmpty
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Image.network(
                      miniApp.logoUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Icon(
                        Iconsax.element_4,
                        color: accent,
                        size: 28,
                      ),
                    ),
                  )
                : Icon(Iconsax.element_4, color: accent, size: 28),
          ),
          const SizedBox(width: 14),
          // App details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  miniApp.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                if (miniApp.description != null)
                  Text(
                    miniApp.description ?? '',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white54 : Colors.black45,
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Error badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: errorColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: errorColor.withOpacity(0.3)),
            ),
            child: Text(
              context.samStrings.errorBadge,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: errorColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Diagnostics Card
// ─────────────────────────────────────────────────────────────────────────────

class _DiagnosticItem {
  const _DiagnosticItem({required this.label, required this.status});
  final String label;
  final bool status; // true = OK, false = Failed
}

class _DiagnosticsCard extends StatelessWidget {
  const _DiagnosticsCard({
    required this.accent,
    required this.errorColor,
    required this.isDark,
    required this.diagnostics,
    required this.reason,
    this.errorCode,
  });
  final Color accent;
  final Color errorColor;
  final bool isDark;
  final List<_DiagnosticItem> diagnostics;
  final MiniAppFailureReason reason;
  final String? errorCode;

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark
        ? Colors.white.withOpacity(0.06)
        : Colors.white.withOpacity(0.75);
    final borderColor = isDark
        ? Colors.white.withOpacity(0.1)
        : Colors.black.withOpacity(0.06);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.3 : 0.07),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Icon(Iconsax.cpu, size: 16, color: accent),
              const SizedBox(width: 6),
              Text(
                context.samStrings.diagnosticsTitle,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: isDark ? Colors.white70 : Colors.black54,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Diagnostic rows
          ...diagnostics.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: item.status
                          ? Colors.green.withOpacity(0.12)
                          : errorColor.withOpacity(0.12),
                    ),
                    child: Icon(
                      item.status ? Iconsax.tick_circle : Iconsax.close_circle,
                      size: 15,
                      color: item.status ? Colors.green : errorColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ),
                  Text(
                    item.status
                        ? context.samStrings.diagnosticWorking
                        : context.samStrings.diagnosticFailed,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: item.status ? Colors.green : errorColor,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 6),

          // Divider
          Divider(
            color: isDark
                ? Colors.white.withOpacity(0.08)
                : Colors.black.withOpacity(0.06),
            height: 20,
          ),

          // Error code row (if provided)
          if (errorCode != null) ...[
            _InfoRow(
              icon: Iconsax.code,
              label: context.samStrings.errorCode,
              value: errorCode!,
              accent: accent,
              isDark: isDark,
              isCode: true,
            ),
            const SizedBox(height: 8),
          ],

          // What to do hint
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: accent.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withOpacity(0.2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Iconsax.lamp_on, size: 15, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _hintText(context),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _hintText(BuildContext context) => switch (reason) {
    MiniAppFailureReason.network => context.samStrings.failedNetworkHint,
    MiniAppFailureReason.timeout => context.samStrings.failedTimeoutHint,
    MiniAppFailureReason.serverError => context.samStrings.failedServerHint,
    MiniAppFailureReason.notFound => context.samStrings.failedNotFoundHint,
    MiniAppFailureReason.unknown => context.samStrings.failedUnknownHint,
  };
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
    required this.isDark,
    this.isCode = false,
  });
  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  final bool isDark;
  final bool isCode;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: accent),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white54 : Colors.black45,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black54,
              fontFamily: isCode ? 'monospace' : null,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Primary Button with optional loading state
// ─────────────────────────────────────────────────────────────────────────────

class _PrimaryButton extends StatefulWidget {
  const _PrimaryButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.isLoading = false,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool isLoading;

  @override
  State<_PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<_PrimaryButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      lowerBound: 0.95,
      upperBound: 1.0,
      value: 1.0,
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _ctrl,
      child: GestureDetector(
        onTapDown: widget.isLoading ? null : (_) => _ctrl.reverse(),
        onTapUp: widget.isLoading
            ? null
            : (_) {
                _ctrl.forward();
                widget.onTap();
              },
        onTapCancel: widget.isLoading ? null : () => _ctrl.forward(),
        child: Container(
          width: double.infinity,
          height: 54,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                widget.color,
                HSLColor.fromColor(widget.color)
                    .withLightness(
                      (HSLColor.fromColor(widget.color).lightness - 0.12).clamp(
                        0.0,
                        1.0,
                      ),
                    )
                    .toColor(),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: widget.color.withOpacity(0.4),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: widget.isLoading
                    ? _MiniSpinner(
                        key: const ValueKey('spin'),
                        color: Colors.white,
                      )
                    : Icon(
                        widget.icon,
                        key: const ValueKey('icon'),
                        color: Colors.white,
                        size: 20,
                      ),
              ),
              const SizedBox(width: 10),
              Text(
                widget.isLoading ? context.samStrings.retrying : widget.label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Secondary Button
// ─────────────────────────────────────────────────────────────────────────────

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.isDark,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withOpacity(0.07) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.4), width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Mini spinner (reused inside retry button)
// ─────────────────────────────────────────────────────────────────────────────

class _MiniSpinner extends StatefulWidget {
  const _MiniSpinner({super.key, required this.color});
  final Color color;

  @override
  State<_MiniSpinner> createState() => _MiniSpinnerState();
}

class _MiniSpinnerState extends State<_MiniSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Transform.rotate(
        angle: _ctrl.value * 2 * math.pi,
        child: SizedBox(
          width: 20,
          height: 20,
          child: CustomPaint(painter: _SpinnerPainter(widget.color)),
        ),
      ),
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 1;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = color.withOpacity(0.25),
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 1.2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_SpinnerPainter old) => old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────────
// Report Dialog
// ─────────────────────────────────────────────────────────────────────────────

class _ReportDialog extends StatelessWidget {
  const _ReportDialog({required this.accent});
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.green.withOpacity(0.12),
              ),
              child: const Icon(
                Iconsax.tick_circle,
                color: Colors.green,
                size: 28,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              context.samStrings.reportSentTitle,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              context.samStrings.reportSentMessage,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white60 : Colors.black54,
                height: 1.6,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width: double.infinity,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accent, accent.withOpacity(0.75)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Text(
                  context.samStrings.ok,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
