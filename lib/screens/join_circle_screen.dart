import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/theme.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../data/demo_data.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'circle_detail_screen.dart';

class JoinCircleScreen extends StatefulWidget {
  const JoinCircleScreen({Key? key}) : super(key: key);

  @override
  State<JoinCircleScreen> createState() => _JoinCircleScreenState();
}

class _JoinCircleScreenState extends State<JoinCircleScreen> {
  final TextEditingController _codeController = TextEditingController();
  MobileScannerController? _scannerController;
  String _mode = 'code';
  String? _error;
  bool _busy = false;
  bool _handled = false;
  DateTime _lastScanAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get _canScan {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
  }

  @override
  void initState() {
    super.initState();
    if (_canScan) _scannerController = MobileScannerController();
  }

  @override
  void dispose() {
    _codeController.dispose();
    final controller = _scannerController;
    if (controller != null) {
      controller.dispose();
    }
    super.dispose();
  }

  void _switchMode(String mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _error = null;
      _handled = false;
    });
  }

  Future<void> _join(String raw, {bool fromScan = false}) async {
    if (_busy || _handled) return;
    final state = AppScope.of(context);
    final code = parseInviteCode(raw);
    if (code == null) {
      setState(() {
        _error = fromScan
            ? 'That QR code isn\'t a SisterSOS Circle invite. Try another QR or enter the code.'
            : 'Enter a valid invite code, like RIVERSIDE-4M8T.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await state.joinCircleByCode(code);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.ok) {
      setState(() => _error = result.message);
      if (fromScan) {
        showAppSnack(context, result.message, icon: Icons.info_outline_rounded, color: AppColors.warning);
      }
      return;
    }
    _handled = true;
    if (fromScan) {
      try {
        await _scannerController?.stop();
      } catch (_) {
        // The scanner may already be stopped.
      }
    }
    if (!mounted) return;
    await _showSuccess(state, result);
  }

  Future<void> _showSuccess(AppState state, ActionResult result) async {
    final circleId = result.id;
    await showAppSheet<void>(
      context,
      builder: (sheetContext) => AppSheet(
        title: 'You\'re in!',
        showClose: false,
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.safeGradient,
                boxShadow: [BoxShadow(color: AppColors.safe.withOpacity(0.35), blurRadius: 26)],
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.group_add_rounded, size: 34, color: Color(0xFF06251B)),
            ),
            const SizedBox(height: 16),
            Text(
              circleId != null ? state.circleName(circleId) : 'Your new Circle',
              textAlign: TextAlign.center,
              style: appText(size: 21, weight: FontWeight.w800, letterSpacing: -0.4),
            ),
            const SizedBox(height: 7),
            Text(
              result.message,
              textAlign: TextAlign.center,
              style: appText(size: 13, color: AppColors.muted, height: 1.5),
            ),
            const SizedBox(height: 5),
            Text(
              'You\'re a member now. Circle admins can promote you to help approve members and set emergency routing.',
              textAlign: TextAlign.center,
              style: appText(size: 11.5, color: AppColors.mutedDark, height: 1.45),
            ),
            const SizedBox(height: 20),
            GradientButton(
              label: 'Open Circle',
              icon: Icons.arrow_forward_rounded,
              onPressed: () {
                Navigator.of(sheetContext).pop();
                if (circleId != null) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(builder: (_) => CircleDetailScreen(circleId: circleId)),
                  );
                } else {
                  Navigator.of(context).pop();
                }
              },
            ),
            const SizedBox(height: 8),
            GradientButton(
              label: 'Back to Circles',
              style: AppButtonStyle.ghost,
              height: 44,
              onPressed: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              AppPageHeader(
                title: 'Join a Circle',
                subtitle: 'Use an invite code or scan a QR code',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 6, 20, 30 + bottomInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedPill(
                        options: const [
                          SegmentedOption('code', 'Enter code', icon: Icons.key_rounded),
                          SegmentedOption('scan', 'Scan QR', icon: Icons.qr_code_scanner_rounded),
                        ],
                        selectedId: _mode,
                        onChanged: _switchMode,
                      ),
                      const SizedBox(height: 18),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: _mode == 'code'
                            ? _buildCodePanel(state)
                            : KeyedSubtree(key: const ValueKey('scan-panel'), child: _buildScanPanel(state)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCodePanel(AppState state) {
    return Column(
      key: const ValueKey('code-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  IconBadge(icon: Icons.key_rounded, color: AppColors.warning, size: 38, iconSize: 18, radius: 12),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Enter your invite code',
                      style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.text),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              TextField(
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (value) => _join(value),
                style: appText(size: 18, weight: FontWeight.w800, letterSpacing: 1.1),
                decoration: const InputDecoration(
                  hintText: 'CIRCLE-XXXX',
                  hintStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 1, color: AppColors.mutedDark),
                  prefixIcon: Icon(Icons.vpn_key_outlined, color: AppColors.muted),
                ),
              ),
              const SizedBox(height: 9),
              Text(
                'Invite codes are not case-sensitive. Ask a Circle admin for the code if you don\'t have one.',
                style: appText(size: 11.5, color: AppColors.muted, height: 1.45),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 14),
        GradientButton(
          label: _busy ? 'Joining…' : 'Join Circle',
          icon: _busy ? Icons.hourglass_top_rounded : Icons.login_rounded,
          onPressed: _busy ? null : () => _join(_codeController.text),
        ),
        if (!state.isLive) ...[
          const SizedBox(height: 22),
          Text('SAMPLE CIRCLES IN THIS PREVIEW', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
          const SizedBox(height: 9),
          for (final hint in DemoData.directoryHints) ...[
            _SampleCircleCard(
              hint: hint,
              alreadyMember: state.circles.any((c) => c.inviteCode.toUpperCase() == hint.code),
              onUse: () {
                _codeController.text = hint.code;
                _codeController.selection = TextSelection.collapsed(offset: hint.code.length);
                setState(() => _error = null);
              },
            ),
            const SizedBox(height: 8),
          ],
        ],
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.mutedDark),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Free accounts can belong to one Circle. Joining another needs Premium.',
                style: appText(size: 11, color: AppColors.mutedDark, height: 1.4),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildScanPanel(AppState state) {
    final controller = _scannerController;
    if (!_canScan || controller == null) {
      return Column(
        key: const ValueKey('scan-fallback'),
        children: [
          const _ErrorBanner(message: 'QR scanning is available in the Android and iOS app. On this preview, enter the invite code instead.'),
          const SizedBox(height: 12),
          GradientButton(
            label: 'Enter code instead',
            icon: Icons.keyboard_rounded,
            style: AppButtonStyle.secondary,
            onPressed: () => _switchMode('code'),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 318,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: AppColors.violet.withOpacity(0.35)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                controller: controller,
                fit: BoxFit.cover,
                onDetect: (capture) {
                  if (_handled || _busy) return;
                  final now = DateTime.now();
                  if (now.difference(_lastScanAt) < const Duration(milliseconds: 1800)) return;
                  for (final barcode in capture.barcodes) {
                    final raw = barcode.rawValue;
                    if (raw != null && raw.trim().isNotEmpty) {
                      _lastScanAt = now;
                      _join(raw, fromScan: true);
                      break;
                    }
                  }
                },
                errorBuilder: (context, error, child) {
                  return Container(
                    color: AppColors.surfaceHigh,
                    padding: const EdgeInsets.all(26),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.no_photography_rounded, size: 36, color: AppColors.muted),
                        const SizedBox(height: 10),
                        Text('Camera unavailable', style: appText(size: 15, weight: FontWeight.w800)),
                        const SizedBox(height: 5),
                        Text(
                          'Allow camera access to scan QR invites, or enter the invite code instead.',
                          textAlign: TextAlign.center,
                          style: appText(size: 12, color: AppColors.muted, height: 1.45),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const IgnorePointer(child: CustomPaint(painter: _ScannerFramePainter())),
              Positioned(
                top: 12,
                right: 12,
                child: ValueListenableBuilder<TorchState>(
                  valueListenable: controller.torchState,
                  builder: (context, torch, _) {
                    return Material(
                      color: AppColors.bg.withOpacity(0.78),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                        side: BorderSide(color: Colors.white.withOpacity(0.18)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          try {
                            controller.toggleTorch();
                          } catch (_) {
                            // Torch is unavailable on some devices and simulators.
                          }
                        },
                        child: SizedBox(
                          width: 42,
                          height: 42,
                          child: Icon(
                            torch == TorchState.on ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.bg.withOpacity(0.8),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(width: 6, height: 6, decoration: const BoxDecoration(color: AppColors.safe, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Hold steady. A SisterSOS QR joins automatically.',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: appText(size: 10.5, weight: FontWeight.w600, color: AppColors.textSoft),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 13),
        Text(
          'Scan a Circle QR from another SisterSOS phone or from a shared invite image.',
          textAlign: TextAlign.center,
          style: appText(size: 11.5, color: AppColors.muted, height: 1.45),
        ),
        const SizedBox(height: 12),
        GradientButton(
          label: 'Enter code instead',
          icon: Icons.keyboard_rounded,
          style: AppButtonStyle.secondary,
          height: 46,
          fontSize: 13.5,
          onPressed: () => _switchMode('code'),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withOpacity(0.1),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.danger.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.error_outline_rounded, size: 17, color: AppColors.coralBright),
          ),
          const SizedBox(width: 9),
          Expanded(child: Text(message, style: appText(size: 12.2, color: AppColors.coralBright, height: 1.42))),
        ],
      ),
    );
  }
}

class _SampleCircleCard extends StatelessWidget {
  final DirectoryHint hint;
  final bool alreadyMember;
  final VoidCallback onUse;

  const _SampleCircleCard({required this.hint, required this.alreadyMember, required this.onUse});

  @override
  Widget build(BuildContext context) {
    final isCommunity = hint.code.startsWith('RIVERSIDE');
    final color = isCommunity ? AppColors.info : AppColors.warning;
    return AppCard(
      onTap: alreadyMember ? null : onUse,
      padding: const EdgeInsets.all(13),
      radius: 20,
      child: Row(
        children: [
          IconBadge(
            icon: isCommunity ? Icons.holiday_village_rounded : Icons.work_rounded,
            color: color,
            size: 42,
            iconSize: 20,
            radius: 14,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(hint.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: appText(size: 14, weight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(hint.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: appText(size: 11, color: AppColors.muted)),
                const SizedBox(height: 4),
                Text(hint.code, style: appText(size: 11.5, weight: FontWeight.w800, color: color, letterSpacing: 0.5)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (alreadyMember)
            const Pill(label: 'JOINED', icon: Icons.check_rounded, color: AppColors.safe, fontSize: 9.5)
          else
            const Pill(label: 'Use code', icon: Icons.touch_app_rounded, color: AppColors.violet, fontSize: 9.5),
        ],
      ),
    );
  }
}

class _ScannerFramePainter extends CustomPainter {
  const _ScannerFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide * 0.64;
    final rect = Rect.fromCenter(center: Offset(size.width / 2, size.height / 2 - 6), width: side, height: side);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(22));

    final overlay = Path.combine(
      PathOperation.difference,
      Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height)),
      Path()..addRRect(rrect),
    );
    canvas.drawPath(overlay, Paint()..color = Colors.black.withOpacity(0.48));
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = Colors.white.withOpacity(0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final cornerPaint = Paint()
      ..color = AppColors.coralBright
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    const len = 24.0;
    // Top-left.
    canvas.drawPath(Path()..moveTo(rect.left, rect.top + len)..lineTo(rect.left, rect.top + 22)..arcToPoint(Offset(rect.left + 22, rect.top), radius: const Radius.circular(22))..lineTo(rect.left + len + 8, rect.top), cornerPaint);
    // Top-right.
    canvas.drawPath(Path()..moveTo(rect.right - len - 8, rect.top)..lineTo(rect.right - 22, rect.top)..arcToPoint(Offset(rect.right, rect.top + 22), radius: const Radius.circular(22), clockwise: false)..lineTo(rect.right, rect.top + len), cornerPaint);
    // Bottom-left.
    canvas.drawPath(Path()..moveTo(rect.left, rect.bottom - len)..lineTo(rect.left, rect.bottom - 22)..arcToPoint(Offset(rect.left + 22, rect.bottom), radius: const Radius.circular(22), clockwise: false)..lineTo(rect.left + len + 8, rect.bottom), cornerPaint);
    // Bottom-right.
    canvas.drawPath(Path()..moveTo(rect.right - len - 8, rect.bottom)..lineTo(rect.right - 22, rect.bottom)..arcToPoint(Offset(rect.right, rect.bottom - 22), radius: const Radius.circular(22))..lineTo(rect.right, rect.bottom - len), cornerPaint);
  }

  @override
  bool shouldRepaint(covariant _ScannerFramePainter oldDelegate) => false;
}
