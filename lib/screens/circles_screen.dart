import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import 'circle_detail_screen.dart';
import 'contacts_screen.dart';
import 'join_circle_screen.dart';
import 'plans_screen.dart';

class CirclesTab extends StatefulWidget {
  const CirclesTab({Key? key}) : super(key: key);

  @override
  State<CirclesTab> createState() => _CirclesTabState();
}

class _CirclesTabState extends State<CirclesTab> {
  Future<void> _openCreateSheet() async {
    final state = AppScope.of(context);
    if (state.user.plan == PlanTier.free && state.circles.isNotEmpty) {
      await showAppSheet<void>(
        context,
        builder: (sheetContext) => AppSheet(
          title: 'More Circles. More cover.',
          subtitle: 'The Free plan includes one Circle. Premium unlocks unlimited Circles, Silent SOS and auto-SOS escalation.',
          child: Column(
            children: [
              const _LimitArt(),
              const SizedBox(height: 18),
              GradientButton(
                label: 'See Premium',
                icon: Icons.auto_awesome_rounded,
                style: AppButtonStyle.violet,
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const PlansScreen()),
                  );
                },
              ),
              const SizedBox(height: 8),
              GradientButton(
                label: 'Not now',
                style: AppButtonStyle.ghost,
                height: 44,
                onPressed: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        ),
      );
      return;
    }
    final createdId = await showAppSheet<String>(
      context,
      builder: (_) => const _CreateCircleSheet(),
    );
    if (createdId != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => CircleDetailScreen(circleId: createdId)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final pendingMine = state.joinRequests
        .where((r) => state.circleById(r.circleId)?.isAdmin(user.id) ?? false)
        .toList()
      ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 12, bottom: 118),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppPageHeader(
              title: 'Trusted Circles',
              subtitle: 'Private groups that look out for each other',
              leadingOverride: const Padding(
                padding: EdgeInsets.only(right: 12),
                child: IconBadge(icon: Icons.diversity_3_rounded, color: AppColors.violet, size: 40, radius: 13),
              ),
              trailing: AppIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Create Circle',
                onPressed: _openCreateSheet,
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: GradientButton(
                      label: 'Create Circle',
                      icon: Icons.add_circle_outline_rounded,
                      height: 46,
                      fontSize: 13.5,
                      onPressed: _openCreateSheet,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GradientButton(
                      label: 'Join Circle',
                      icon: Icons.qr_code_scanner_rounded,
                      style: AppButtonStyle.secondary,
                      height: 46,
                      fontSize: 13.5,
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const JoinCircleScreen()),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (state.isLive) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: GradientButton(
                  label: 'Find contacts to invite',
                  icon: Icons.contacts_rounded,
                  style: AppButtonStyle.secondary,
                  height: 46,
                  fontSize: 13.5,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const ContactsScreen()),
                    );
                  },
                ),
              ),
            ],
            if (state.incomingInvites.isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionHeader(
                title: 'Circle invites',
                subtitle: 'People who found you in their contacts. Accept only people you trust.',
              ),
              for (final invite in state.incomingInvites)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: _InviteCard(invite: invite),
                ),
            ],
            if (pendingMine.isNotEmpty) ...[
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AppCard(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CircleDetailScreen(circleId: pendingMine.first.circleId),
                      ),
                    );
                  },
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  radius: 20,
                  gradient: const LinearGradient(colors: [Color(0xFF2B2114), Color(0xFF1A1519)]),
                  borderColor: AppColors.warning.withOpacity(0.35),
                  child: Row(
                    children: [
                      const IconBadge(icon: Icons.hourglass_top_rounded, color: AppColors.warning, size: 38, iconSize: 18, radius: 12),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${pendingMine.length} join ${pendingMine.length == 1 ? 'request' : 'requests'} waiting',
                              style: appText(size: 13.5, weight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Review ${pendingMine.first.name} and others in your Circles.',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: appText(size: 11.5, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.arrow_forward_rounded, size: 18, color: AppColors.warning),
                    ],
                  ),
                ),
              ),
            ],
            if (state.circles.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: EmptyState(
                    icon: Icons.diversity_3_rounded,
                    title: 'Start your safety network',
                    message: 'Create a private Circle for family or friends. Or join one with an invite code or QR.',
                    action: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        GradientButton(
                          label: 'Create Circle',
                          icon: Icons.add_rounded,
                          expand: false,
                          height: 46,
                          fontSize: 13,
                          onPressed: _openCreateSheet,
                        ),
                        GradientButton(
                          label: 'Join with code',
                          icon: Icons.key_rounded,
                          style: AppButtonStyle.secondary,
                          expand: false,
                          height: 46,
                          fontSize: 13,
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) => const JoinCircleScreen()),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              SectionHeader(
                title: 'Your Circles',
                subtitle: '${state.circles.length} ${state.circles.length == 1 ? 'Circle' : 'Circles'} · tap to manage members and invites',
              ),
              for (final circle in state.circles)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: _CircleListCard(
                    circle: circle,
                    pendingCount: state.requestsForCircle(circle.id).length,
                    isAdmin: circle.isAdmin(user.id),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CircleDetailScreen(circleId: circle.id),
                        ),
                      );
                    },
                  ),
                ),
            ],
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        IconBadge(icon: Icons.lock_outline_rounded, color: AppColors.safe, size: 36, iconSize: 17, radius: 12),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'How trusted Circles work',
                            style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.text),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 13),
                    const _HowRow(icon: Icons.qr_code_2_rounded, text: 'Share a private QR code or invite code. Only people you invite can ask to join.'),
                    const _HowRow(icon: Icons.how_to_reg_rounded, text: 'Circle admins accept or decline join requests and keep the member list clean.'),
                    const _HowRow(icon: Icons.call_split_rounded, text: 'SOS alerts follow the emergency routing chosen for each Circle.'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InviteCard extends StatefulWidget {
  final CircleInvite invite;

  const _InviteCard({required this.invite});

  @override
  State<_InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends State<_InviteCard> {
  bool _busy = false;

  Future<void> _respond(bool accept) async {
    if (_busy) return;
    final state = AppScope.of(context);
    setState(() => _busy = true);
    final result = await state.respondToInvite(widget.invite.id, accept);
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnack(
      context,
      result.message,
      icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
      color: result.ok ? AppColors.safe : AppColors.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final invite = widget.invite;
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      borderColor: AppColors.violet.withOpacity(0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(
                icon: Icons.person_add_alt_1_rounded,
                color: AppColors.violet,
                size: 38,
                iconSize: 18,
                radius: 12,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${invite.fromName} invited you',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: appText(size: 13.5, weight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Join ${invite.circleName} on SisterSOS. Your phone number stays private.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: appText(size: 11.5, color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GradientButton(
                  label: _busy ? 'Please wait…' : 'Accept',
                  icon: _busy ? null : Icons.check_rounded,
                  height: 40,
                  fontSize: 12.5,
                  onPressed: _busy ? null : () => _respond(true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GradientButton(
                  label: 'Decline',
                  icon: Icons.close_rounded,
                  style: AppButtonStyle.secondary,
                  height: 40,
                  fontSize: 12.5,
                  onPressed: _busy ? null : () => _respond(false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HowRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _HowRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: AppColors.violet),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: appText(size: 12, color: AppColors.muted, height: 1.45))),
        ],
      ),
    );
  }
}

class _CircleListCard extends StatelessWidget {
  final Circle circle;
  final int pendingCount;
  final bool isAdmin;
  final VoidCallback onTap;

  const _CircleListCard({
    required this.circle,
    required this.pendingCount,
    required this.isAdmin,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = Color(circle.colorValue);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(15),
      radius: 24,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(
            icon: circleIconFor(circle.iconKey),
            color: color,
            size: 48,
            iconSize: 23,
            radius: 16,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        circle.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(size: 15.5, weight: FontWeight.w800, letterSpacing: -0.2),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (pendingCount > 0)
                      Pill(
                        label: '$pendingCount pending',
                        color: AppColors.warning,
                        fontSize: 8.5,
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      )
                    else
                      Pill(
                        label: isAdmin ? 'ADMIN' : 'MEMBER',
                        color: isAdmin ? AppColors.safe : AppColors.muted,
                        fontSize: 8.5,
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  circle.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 11.8, color: AppColors.muted, height: 1.4),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    AvatarStack(members: circle.members, size: 25, maxVisible: 3),
                    const SizedBox(width: 7),
                    Text(
                      '${circle.members.length} members',
                      style: appText(size: 10.8, color: AppColors.muted, weight: FontWeight.w600),
                    ),
                    const Spacer(),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(color: AppColors.safe, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${circle.responders.length} on watch',
                      style: appText(size: 10.8, color: AppColors.textSoft, weight: FontWeight.w700),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _LimitArt extends StatelessWidget {
  const _LimitArt();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Color(0xFF231A36), Color(0xFF17131F)]),
        border: Border.all(color: AppColors.violet.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _previewCircle('Family', Icons.family_restroom_rounded, AppColors.coral),
              const SizedBox(width: 10),
              _previewCircle('Friends', Icons.diversity_3_rounded, AppColors.violet),
              const SizedBox(width: 10),
              _previewCircle('Community', Icons.holiday_village_rounded, AppColors.info),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Family, friends, work, neighbourhood. Each Circle gets its own alerts and routing.',
            textAlign: TextAlign.center,
            style: appText(size: 12, color: AppColors.muted, height: 1.45),
          ),
        ],
      ),
    );
  }

  Widget _previewCircle(String label, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: appText(size: 10.5, weight: FontWeight.w700, color: AppColors.textSoft)),
          ],
        ),
      ),
    );
  }
}

class _CreateCircleSheet extends StatefulWidget {
  const _CreateCircleSheet();

  @override
  State<_CreateCircleSheet> createState() => _CreateCircleSheetState();
}

class _CreateCircleSheetState extends State<_CreateCircleSheet> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  String _iconKey = 'shield';
  int _colorValue = 0xFFFF6B7D;
  EmergencyRouting _routing = EmergencyRouting.allGuardians;
  bool _addSamples = true;
  bool _busy = false;
  String? _error;

  static const List<List<String>> _iconOptions = [
    ['shield', 'Private'],
    ['family', 'Family'],
    ['friends', 'Friends'],
    ['community', 'Local'],
    ['work', 'Work'],
    ['travel', 'Travel'],
  ];

  static const List<int> _colorOptions = [
    0xFFFF6B7D,
    0xFFA88BFF,
    0xFF48D6A4,
    0xFF6DB9FF,
    0xFFFFB454,
    0xFFFF8FB1,
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final state = AppScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await state.createCircle(
      name: _nameController.text,
      description: _descriptionController.text,
      iconKey: _iconKey,
      colorValue: _colorValue,
      routing: _routing,
      addSampleMembers: _addSamples && !state.isLive,
    );
    if (!mounted) return;
    if (!result.ok) {
      setState(() {
        _busy = false;
        _error = result.message;
      });
      return;
    }
    Navigator.of(context).pop(result.id);
  }

  @override
  Widget build(BuildContext context) {
    return AppSheet(
      title: 'Create a Circle',
      subtitle: 'A private space for people you trust to coordinate help.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
              hintText: 'Circle name, e.g. Family Circle',
              prefixIcon: Icon(Icons.diversity_3_rounded, color: AppColors.muted),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descriptionController,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'Short description (optional)',
              prefixIcon: Icon(Icons.notes_rounded, color: AppColors.muted),
            ),
          ),
          const SizedBox(height: 18),
          Text('CHOOSE AN ICON', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in _iconOptions)
                GestureDetector(
                  onTap: () => setState(() => _iconKey = option[0]),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    decoration: BoxDecoration(
                      color: _iconKey == option[0] ? Color(_colorValue).withOpacity(0.16) : AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _iconKey == option[0] ? Color(_colorValue).withOpacity(0.75) : AppColors.border,
                        width: _iconKey == option[0] ? 1.4 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          circleIconFor(option[0]),
                          size: 16,
                          color: _iconKey == option[0] ? Color(_colorValue) : AppColors.muted,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          option[1],
                          style: appText(
                            size: 11.5,
                            weight: FontWeight.w700,
                            color: _iconKey == option[0] ? AppColors.text : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text('ACCENT COLOUR', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final color in _colorOptions)
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      onTap: () => setState(() => _colorValue = color),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Color(color),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _colorValue == color ? Colors.white : Colors.transparent,
                            width: 2.5,
                          ),
                          boxShadow: _colorValue == color
                              ? [BoxShadow(color: Color(color).withOpacity(0.5), blurRadius: 12)]
                              : null,
                        ),
                        child: _colorValue == color ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text('EMERGENCY ROUTING', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
          const SizedBox(height: 9),
          for (final routing in EmergencyRouting.values) ...[
            _RoutingChoice(
              routing: routing,
              selected: _routing == routing,
              color: Color(_colorValue),
              onTap: () => setState(() => _routing = routing),
            ),
            const SizedBox(height: 8),
          ],
          if (!AppScope.of(context).isLive)
            Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Add 3 sample members', style: appText(size: 12.5, weight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        'Test alerts right away. Remove or replace them later.',
                        style: appText(size: 11, color: AppColors.muted, height: 1.35),
                      ),
                    ],
                  ),
                ),
                Switch(value: _addSamples, onChanged: (value) => setState(() => _addSamples = value)),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppColors.danger.withOpacity(0.1),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: AppColors.danger.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, size: 17, color: AppColors.coralBright),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_error!, style: appText(size: 12, color: AppColors.coralBright, height: 1.4))),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          GradientButton(
            label: _busy ? 'Creating…' : 'Create Circle',
            icon: _busy ? null : Icons.add_circle_outline_rounded,
            onPressed: _busy ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _RoutingChoice extends StatelessWidget {
  final EmergencyRouting routing;
  final bool selected;
  final Color color;
  final VoidCallback? onTap;

  const _RoutingChoice({
    required this.routing,
    required this.selected,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.1) : AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? color.withOpacity(0.55) : AppColors.border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 20,
              height: 20,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? color : Colors.transparent,
                border: Border.all(color: selected ? color : AppColors.mutedDark, width: 1.6),
              ),
              child: selected ? const Icon(Icons.check_rounded, size: 13, color: Colors.white) : null,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(routing.label, style: appText(size: 13, weight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(routing.description, style: appText(size: 11.5, color: AppColors.muted, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
