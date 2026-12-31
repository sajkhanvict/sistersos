import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/models.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      body: AmbientBackground(
        violetGlow: false,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const BrandLockup(markSize: 36, fontSize: 20),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.safe.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.safe.withOpacity(0.24)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(color: AppColors.safe, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'PRIVATE BY DESIGN',
                            style: appText(
                              size: 9.5,
                              weight: FontWeight.w800,
                              color: AppColors.safe,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const _NetworkHero(),
                const SizedBox(height: 20),
                RichText(
                  text: TextSpan(
                    style: appText(size: 39, weight: FontWeight.w800, height: 1.08, letterSpacing: -1.4),
                    children: const [
                      TextSpan(text: 'Safety that\n'),
                      TextSpan(text: 'moves ', style: TextStyle(color: AppColors.coral)),
                      TextSpan(text: 'with you.'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'One swipe calls your trusted Circle. They see your live location, coordinate help, and stay with you until you\'re safe.',
                  style: appText(size: 14.5, color: AppColors.muted, height: 1.58),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: const [
                    _FeatureChip(icon: Icons.swipe_rounded, label: 'Swipe to send SOS'),
                    _FeatureChip(icon: Icons.map_rounded, label: 'Live guardian map'),
                    _FeatureChip(icon: Icons.route_rounded, label: 'Journey check-ins'),
                  ],
                ),
                const SizedBox(height: 18),
                GradientButton(
                  label: 'Explore live demo',
                  icon: Icons.bolt_rounded,
                  trailingIcon: Icons.arrow_forward_rounded,
                  onPressed: state.startDemo,
                ),
                const SizedBox(height: 12),
                GradientButton(
                  label: 'Set up my safety network',
                  icon: Icons.tune_rounded,
                  style: AppButtonStyle.secondary,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const SetupScreen()),
                    );
                  },
                ),
                if (state.lastAuthError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.warning.withOpacity(0.3)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.warning),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            state.lastAuthError!,
                            style: appText(size: 12.5, color: AppColors.textSoft, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline_rounded, size: 13, color: AppColors.mutedDark),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Email sign up · Live sync · Private by design',
                          style: appText(size: 11.5, color: AppColors.mutedDark),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FeatureChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.coralBright),
          const SizedBox(width: 6),
          Text(label, style: appText(size: 11.5, weight: FontWeight.w600, color: AppColors.textSoft)),
        ],
      ),
    );
  }
}

class _NetworkHero extends StatelessWidget {
  const _NetworkHero();

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.42,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: const LinearGradient(
            colors: [Color(0xFF1C1321), Color(0xFF110D17), Color(0xFF1A1020)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.4),
              blurRadius: 30,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            final center = Offset(w * 0.5, h * 0.5);
            final nodes = <Offset>[
              Offset(w * 0.17, h * 0.24),
              Offset(w * 0.82, h * 0.2),
              Offset(w * 0.15, h * 0.72),
              Offset(w * 0.85, h * 0.74),
            ];
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _NetworkPainter(center: center, nodes: nodes))),
                Positioned(
                  left: w * 0.17 - 24,
                  top: h * 0.24 - 24,
                  child: _heroAvatar('Maya Chen', 0xFFB79CFF, online: true),
                ),
                Positioned(
                  right: w * 0.18 - 24,
                  top: h * 0.2 - 24,
                  child: _heroAvatar('David Okafor', 0xFF6DB9FF, online: true),
                ),
                Positioned(
                  left: w * 0.15 - 24,
                  bottom: h * 0.28 - 24,
                  child: _heroAvatar('Ngozi Okafor', 0xFF4FD1A5, online: true),
                ),
                Positioned(
                  right: w * 0.15 - 24,
                  bottom: h * 0.26 - 24,
                  child: _heroAvatar('Zara Ali', 0xFFFF8FB1, online: true),
                ),
                Positioned(
                  left: center.dx - 44,
                  top: center.dy - 44,
                  child: const _SosOrb(size: 88),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  child: _floatingPill(Icons.shield_rounded, 'Family Circle · 4 guardians', AppColors.safe),
                ),
                Positioned(
                  right: 14,
                  bottom: 22,
                  child: _floatingPill(Icons.near_me_rounded, 'Ngozi · ETA 7 min', AppColors.coralBright),
                ),
                Positioned(
                  left: 16,
                  bottom: 22,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.bg.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white.withOpacity(0.1)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: AppColors.safe,
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: AppColors.safe.withOpacity(0.8), blurRadius: 6)],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text('LIVE PREVIEW', style: appText(size: 9, weight: FontWeight.w800, color: AppColors.textSoft, letterSpacing: 0.6)),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _heroAvatar(String name, int color, {bool online = false}) {
    return Avatar(
      name: name,
      colorValue: color,
      size: 48,
      online: online,
      ringColor: const Color(0xFF17101D),
      ringWidth: 3,
    );
  }

  Widget _floatingPill(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.bg.withOpacity(0.84),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(label, style: appText(size: 10, weight: FontWeight.w700, color: AppColors.textSoft)),
        ],
      ),
    );
  }
}

class _NetworkPainter extends CustomPainter {
  final Offset center;
  final List<Offset> nodes;

  _NetworkPainter({required this.center, required this.nodes});

  @override
  void paint(Canvas canvas, Size size) {
    // Soft map-like blocks.
    final blockPaint = Paint()..color = Colors.white.withOpacity(0.025);
    final rng = math.Random(7);
    for (var i = 0; i < 26; i++) {
      final rect = Rect.fromLTWH(
        rng.nextDouble() * size.width,
        rng.nextDouble() * size.height,
        30 + rng.nextDouble() * 70,
        18 + rng.nextDouble() * 50,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(10)), blockPaint);
    }
    // Grid lines.
    final grid = Paint()
      ..color = Colors.white.withOpacity(0.035)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 36) {
      canvas.drawLine(Offset(x, 0), Offset(x + 30, size.height), grid);
    }
    for (var y = 0.0; y < size.height; y += 36) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y + 24), grid);
    }
    // Amber "roads".
    final road = Paint()
      ..color = const Color(0xFFFFB454).withOpacity(0.07)
      ..strokeWidth = 7
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final roadPath = Path()
      ..moveTo(-20, size.height * 0.72)
      ..cubicTo(size.width * 0.24, size.height * 0.5, size.width * 0.4, size.height * 0.9, size.width * 0.72, size.height * 0.52)
      ..quadraticBezierTo(size.width * 0.9, size.height * 0.35, size.width + 20, size.height * 0.44);
    canvas.drawPath(roadPath, road);

    // Connection arcs.
    for (final node in nodes) {
      final path = Path()..moveTo(center.dx, center.dy);
      final mid = Offset((center.dx + node.dx) / 2, (center.dy + node.dy) / 2);
      final normal = Offset(-(node.dy - center.dy), node.dx - center.dx);
      final length = normal.distance == 0 ? 1.0 : normal.distance;
      final ctrl = mid + normal / length * 18;
      path.quadraticBezierTo(ctrl.dx, ctrl.dy, node.dx, node.dy);
      final linePaint = Paint()
        ..color = AppColors.coral.withOpacity(0.26)
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;
      canvas.drawPath(path, linePaint);
    }

    // Concentric radar circles around the SOS point.
    for (final radius in [size.width * 0.17, size.width * 0.29, size.width * 0.41]) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = AppColors.coral.withOpacity(0.12)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [AppColors.coral.withOpacity(0.32), AppColors.coral.withOpacity(0.0)],
      ).createShader(Rect.fromCircle(center: center, radius: size.width * 0.28));
    canvas.drawCircle(center, size.width * 0.28, glow);
  }

  @override
  bool shouldRepaint(covariant _NetworkPainter oldDelegate) => false;
}

class _SosOrb extends StatefulWidget {
  final double size;

  const _SosOrb({required this.size});

  @override
  State<_SosOrb> createState() => _SosOrbState();
}

class _SosOrbState extends State<_SosOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size + 44,
      height: widget.size + 44,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final children = <Widget>[];
          for (final phase in [0.0, 0.5]) {
            final progress = (_controller.value + phase) % 1.0;
            final d = widget.size + progress * 44;
            children.add(
              Container(
                width: d,
                height: d,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.coral.withOpacity((1 - progress) * 0.16),
                  border: Border.all(color: AppColors.coral.withOpacity((1 - progress) * 0.5), width: 1.5),
                ),
              ),
            );
          }
          children.add(child!);
          return Stack(alignment: Alignment.center, children: children);
        },
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.coralGradient,
            border: Border.all(color: Colors.white.withOpacity(0.38), width: 2.5),
            boxShadow: [
              BoxShadow(color: AppColors.coral.withOpacity(0.5), blurRadius: 30, spreadRadius: 2),
            ],
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.sos_rounded, size: 30, color: Colors.white),
              const SizedBox(height: 1),
              Text('SOS', style: appText(size: 9.5, weight: FontWeight.w800, color: Colors.white, letterSpacing: 1.2)),
            ],
          ),
        ),
      ),
    );
  }
}

class SetupScreen extends StatefulWidget {
  const SetupScreen({Key? key}) : super(key: key);

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _circleController = TextEditingController(text: 'My Safety Circle');
  final TextEditingController _codeController = TextEditingController();
  UserRole _role = UserRole.both;
  String _mode = 'signup';
  String _circleMode = 'create';
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _circleController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final state = AppScope.of(context);
    setState(() => _error = null);
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (_mode == 'signin') {
      if (email.isEmpty || password.isEmpty) {
        setState(() => _error = 'Enter your email and password.');
        return;
      }
      setState(() => _busy = true);
      final result = await state.signIn(email: email, password: password);
      if (!mounted) return;
      if (!result.ok) {
        setState(() {
          _busy = false;
          _error = result.message;
        });
        return;
      }
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    final name = _nameController.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Tell us your name so Guardians know who needs help.');
      return;
    }
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (password.length < 8) {
      setState(() => _error = 'Use at least 8 characters for your password.');
      return;
    }
    final rawCode = _codeController.text.trim();
    if (_circleMode == 'join' && rawCode.isEmpty) {
      setState(() => _error = 'Enter the invite code from your Circle admin.');
      return;
    }
    setState(() => _busy = true);
    final result = await state.signUp(
      name: name,
      email: email,
      password: password,
      phone: _phoneController.text.trim(),
      role: _role,
      circleName: _circleMode == 'create' ? _circleController.text.trim() : null,
      joinCode: _circleMode == 'join' ? rawCode : null,
    );
    if (!mounted) return;
    if (!result.ok) {
      setState(() {
        _busy = false;
        _error = result.message;
      });
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _openServerDialog() async {
    final state = AppScope.of(context);
    final controller = TextEditingController(text: state.serverUrl);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Server address', style: appText(size: 17, weight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Use http://10.0.2.2:8787 in the Android emulator, your computer\'s LAN address on a real phone, or your HTTPS server in production.',
              style: appText(size: 12, color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                hintText: 'https://sistersos.example.com',
                prefixIcon: Icon(Icons.dns_outlined, color: AppColors.muted),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      state.setServerUrl(controller.text);
    }
    controller.dispose();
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
                title: 'Set up your network',
                subtitle: _mode == 'signup' ? 'Live account · About 60 seconds' : 'Welcome back',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + bottomInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SegmentedPill(
                        options: const [
                          SegmentedOption('signup', 'Create account', icon: Icons.person_add_alt_1_rounded),
                          SegmentedOption('signin', 'Sign in', icon: Icons.login_rounded),
                        ],
                        selectedId: _mode,
                        onChanged: (value) {
                          if (_busy) return;
                          setState(() {
                            _mode = value;
                            _error = null;
                          });
                        },
                      ),
                      const SizedBox(height: 20),
                      _stepLabel('01', _mode == 'signup' ? 'What should we call you?' : 'Sign in to your account'),
                      const SizedBox(height: 10),
                      if (_mode == 'signup') ...[
                        TextField(
                          controller: _nameController,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          onChanged: (_) => setState(() => _error = null),
                          decoration: const InputDecoration(
                            hintText: 'Your full name',
                            prefixIcon: Icon(Icons.person_outline_rounded, color: AppColors.muted),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        onChanged: (_) => setState(() => _error = null),
                        decoration: const InputDecoration(
                          hintText: 'Email address',
                          prefixIcon: Icon(Icons.mail_outline_rounded, color: AppColors.muted),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordController,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() => _error = null),
                        decoration: InputDecoration(
                          hintText: _mode == 'signup' ? 'Password (8+ characters)' : 'Password',
                          prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.muted),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              size: 19,
                              color: AppColors.muted,
                            ),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                      ),
                      if (_mode == 'signup') ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          onChanged: (_) => setState(() => _error = null),
                          decoration: const InputDecoration(
                            hintText: 'Phone number (optional, for contact matching)',
                            prefixIcon: Icon(Icons.phone_outlined, color: AppColors.muted),
                          ),
                        ),
                        const SizedBox(height: 24),
                        _stepLabel('02', 'How will you use SisterSOS?'),
                      const SizedBox(height: 10),
                      for (final role in UserRole.values) ...[
                        _RoleOption(
                          role: role,
                          selected: _role == role,
                          onTap: () => setState(() => _role = role),
                        ),
                        const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 14),
                      _stepLabel('03', 'Your first Circle'),
                      const SizedBox(height: 10),
                      SegmentedPill(
                        options: const [
                          SegmentedOption('create', 'Create a Circle', icon: Icons.add_circle_outline_rounded),
                          SegmentedOption('join', 'Join with a code', icon: Icons.qr_code_rounded),
                        ],
                        selectedId: _circleMode,
                        onChanged: (value) => setState(() {
                          _circleMode = value;
                          _error = null;
                        }),
                      ),
                      const SizedBox(height: 14),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        child: _circleMode == 'create'
                            ? Column(
                                key: const ValueKey('create'),
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TextField(
                                    controller: _circleController,
                                    textCapitalization: TextCapitalization.words,
                                    decoration: const InputDecoration(
                                      hintText: 'Circle name',
                                      prefixIcon: Icon(Icons.shield_outlined, color: AppColors.muted),
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                key: const ValueKey('join'),
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TextField(
                                    controller: _codeController,
                                    textCapitalization: TextCapitalization.characters,
                                    onChanged: (_) => setState(() => _error = null),
                                    decoration: const InputDecoration(
                                      hintText: 'Paste the invite code or link',
                                      prefixIcon: Icon(Icons.key_rounded, color: AppColors.muted),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      ],
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.info.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.info.withOpacity(0.2)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline_rounded, size: 17, color: AppColors.info),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _mode == 'signin'
                                    ? 'Sign in to sync your Circles, alerts and journeys across your devices.'
                                    : 'Your account is stored on the SisterSOS server and synced live. Phone numbers in your address book are hashed on this device before matching and are never uploaded. Your own phone number, if you add it, is saved to your account for matching and so your Circle can call you. New accounts start on the Free plan.',
                                style: appText(size: 12, color: AppColors.textSoft, height: 1.45),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.danger.withOpacity(0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline_rounded, size: 18, color: AppColors.coralBright),
                              const SizedBox(width: 9),
                              Expanded(child: Text(_error!, style: appText(size: 12.5, color: AppColors.coralBright, height: 1.4))),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      GradientButton(
                        label: _busy
                            ? 'Please wait…'
                            : _mode == 'signin'
                                ? 'Sign in'
                                : _circleMode == 'join'
                                    ? 'Create account and join Circle'
                                    : 'Create my account',
                        icon: _busy ? null : Icons.arrow_forward_rounded,
                        trailingIcon: _busy ? null : Icons.shield_rounded,
                        onPressed: _busy ? null : _submit,
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: TextButton.icon(
                          onPressed: _busy ? null : _openServerDialog,
                          icon: const Icon(Icons.dns_outlined, size: 15),
                          label: Text(
                            'Server: ${state.serverUrl} · Change',
                            style: appText(size: 11.5, color: AppColors.muted),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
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

  Widget _stepLabel(String number, String label) {
    return Row(
      children: [
        Text(number, style: appText(size: 11, weight: FontWeight.w800, color: AppColors.coral, letterSpacing: 1)),
        const SizedBox(width: 8),
        Text(label, style: appText(size: 15.5, weight: FontWeight.w800)),
      ],
    );
  }
}

class _RoleOption extends StatelessWidget {
  final UserRole role;
  final bool selected;
  final VoidCallback onTap;

  const _RoleOption({required this.role, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final Color color;
    switch (role) {
      case UserRole.sister:
        icon = Icons.favorite_rounded;
        color = AppColors.coral;
        break;
      case UserRole.guardian:
        icon = Icons.shield_rounded;
        color = AppColors.violet;
        break;
      case UserRole.both:
        icon = Icons.sync_alt_rounded;
        color = AppColors.safe;
        break;
    }
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.1) : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? color.withOpacity(0.65) : AppColors.border, width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            IconBadge(icon: icon, color: color, size: 42, radius: 14, filled: selected),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(role.label, style: appText(size: 15, weight: FontWeight.w800)),
                      if (role == UserRole.both) ...[
                        const SizedBox(width: 7),
                        const Pill(label: 'MOST FLEXIBLE', color: AppColors.safe, fontSize: 8.5, padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(role.description, style: appText(size: 12, color: AppColors.muted, height: 1.4)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? color : Colors.transparent,
                border: Border.all(color: selected ? color : AppColors.mutedDark, width: 1.6),
              ),
              child: selected ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
            ),
          ],
        ),
      ),
    );
  }
}

