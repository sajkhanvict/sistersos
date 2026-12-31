import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../core/actions.dart';
import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../state/app_state.dart';

class CircleDetailScreen extends StatelessWidget {
  final String circleId;

  const CircleDetailScreen({Key? key, required this.circleId}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final circle = state.circleById(circleId);
    if (circle == null) {
      return Scaffold(
        body: AmbientBackground(
          child: SafeArea(
            child: Column(
              children: [
                AppPageHeader(title: 'Circle', onBack: () => Navigator.of(context).pop()),
                Expanded(
                  child: EmptyState(
                    icon: Icons.diversity_3_rounded,
                    title: 'Circle not found',
                    message: 'This Circle may have been removed.',
                    action: GradientButton(
                      label: 'Go back',
                      expand: false,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final user = state.user;
    final isAdmin = circle.isAdmin(user.id);
    final requests = state.requestsForCircle(circle.id);
    final members = List<CircleMember>.from(circle.members)
      ..sort((a, b) {
        if (a.isAdmin != b.isAdmin) return a.isAdmin ? -1 : 1;
        if (a.isOnline != b.isOnline) return a.isOnline ? -1 : 1;
        return a.name.compareTo(b.name);
      });

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppPageHeader(
                  title: circle.name,
                  subtitle: isAdmin ? 'You manage this Circle' : 'Trusted Circle member',
                  onBack: () => Navigator.of(context).pop(),
                  trailing: AppIconButton(
                    icon: Icons.more_horiz_rounded,
                    tooltip: 'Circle options',
                    onPressed: () => _openMenu(context, state, circle),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: _CircleHeroCard(
                    circle: circle,
                    isAdmin: isAdmin,
                    onShowQr: () => _showQr(context, circle),
                    onShare: () => _shareInvite(context, circle),
                    onCopy: () => copyText(context, circle.inviteCode, message: 'Invite code copied.'),
                  ),
                ),
                if (isAdmin && requests.isNotEmpty) ...[
                  SectionHeader(
                    title: 'Join requests',
                    subtitle: '${requests.length} ${requests.length == 1 ? 'person wants' : 'people want'} to join. Accept only people you trust.',
                  ),
                  for (final request in requests)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                      child: _JoinRequestCard(
                        request: request,
                        onAccept: () {
                          final result = state.reviewJoinRequest(request.id, true);
                          showAppSnack(
                            context,
                            result.message,
                            icon: result.ok ? Icons.how_to_reg_rounded : Icons.info_outline_rounded,
                            color: result.ok ? AppColors.safe : AppColors.warning,
                          );
                        },
                        onDecline: () {
                          final result = state.reviewJoinRequest(request.id, false);
                          showAppSnack(
                            context,
                            result.message,
                            icon: Icons.person_remove_rounded,
                            color: AppColors.muted,
                          );
                        },
                      ),
                    ),
                ],
                SectionHeader(
                  title: 'Members',
                  subtitle: '${circle.members.length} people · ${circle.responders.length} Guardians on watch${isAdmin ? ' · tap a member to manage' : ''}',
                ),
                for (final member in members)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: _MemberTile(
                      member: member,
                      isYou: member.id == user.id,
                      canManage: isAdmin && member.id != user.id,
                      onTap: isAdmin && member.id != user.id
                          ? () => _openMemberActions(context, state, circle, member)
                          : null,
                    ),
                  ),
                const SectionHeader(
                  title: 'Emergency routing',
                  subtitle: 'Who gets an SOS first in this Circle',
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    children: [
                      for (final routing in EmergencyRouting.values) ...[
                        _DetailRoutingOption(
                          routing: routing,
                          selected: circle.routing == routing,
                          color: Color(circle.colorValue),
                          readOnly: !isAdmin,
                          onTap: () async {
                            if (!isAdmin) {
                              showAppSnack(
                                context,
                                'Only Circle admins can change emergency routing.',
                                icon: Icons.lock_outline_rounded,
                                color: AppColors.warning,
                              );
                              return;
                            }
                            final result = await state.updateCircleRouting(circle.id, routing);
                            if (!context.mounted) return; // ignore: use_build_context_synchronously
                            showAppSnack(
                              context,
                              result.message,
                              icon: result.ok ? Icons.call_split_rounded : Icons.info_outline_rounded,
                              color: result.ok ? AppColors.safe : AppColors.warning,
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: GradientButton(
                    label: 'Leave Circle',
                    icon: Icons.logout_rounded,
                    style: AppButtonStyle.softDanger,
                    height: 46,
                    fontSize: 13.5,
                    onPressed: () => _confirmLeave(context, state, circle),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.lock_outline_rounded, size: 13, color: AppColors.mutedDark),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Only members of ${circle.name} can see its alerts, live locations and emergency chats. Invite codes can be reset by admins at any time.',
                          style: appText(size: 10.8, color: AppColors.mutedDark, height: 1.45),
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

  Future<void> _shareInvite(BuildContext context, Circle circle) async {
    final text = 'Join my "${circle.name}" Circle on SisterSOS.\n'
        'Invite code: ${circle.inviteCode}\n'
        'Open SisterSOS → Circles → Join Circle, then enter the code or scan the QR.\n\n'
        'SisterSOS — safety that moves with you.';
    try {
      await Share.share(text);
    } catch (_) {
      if (context.mounted) {
        await copyText(context, text, message: 'Sharing isn\'t available here. Invite copied instead.');
      }
    }
  }

  void _showQr(BuildContext context, Circle circle) {
    showAppSheet<void>(
      context,
      builder: (sheetContext) => AppSheet(
        title: 'Invite to ${circle.name}',
        subtitle: 'They scan this in SisterSOS → Circles → Join Circle.',
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(color: Color(circle.colorValue).withOpacity(0.25), blurRadius: 26, offset: const Offset(0, 12)),
                ],
              ),
              child: QrImageView(
                data: 'sistersos://join?code=${circle.inviteCode}',
                version: QrVersions.auto,
                size: 208,
                padding: EdgeInsets.zero,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF0B0910),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF0B0910),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.key_rounded, size: 18, color: AppColors.warning),
                  const SizedBox(width: 9),
                  Expanded(
                    child: SelectableText(
                      circle.inviteCode,
                      style: appText(size: 17, weight: FontWeight.w800, letterSpacing: 0.8),
                    ),
                  ),
                  AppIconButton(
                    icon: Icons.copy_rounded,
                    size: 36,
                    tooltip: 'Copy code',
                    onPressed: () => copyText(sheetContext, circle.inviteCode, message: 'Invite code copied.'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Or share the code directly. They enter it or scan this QR in SisterSOS → Circles → Join Circle.',
              textAlign: TextAlign.center,
              style: appText(size: 11.5, color: AppColors.muted, height: 1.45),
            ),
            const SizedBox(height: 14),
            GradientButton(
              label: 'Share invite',
              icon: Icons.ios_share_rounded,
              style: AppButtonStyle.secondary,
              height: 46,
              fontSize: 13.5,
              onPressed: () {
                Navigator.of(sheetContext).pop();
                _shareInvite(context, circle);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openMenu(BuildContext context, AppState state, Circle circle) {
    final isAdmin = circle.isAdmin(state.user.id);
    showAppSheet<void>(
      context,
      builder: (sheetContext) {
        void run(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return AppSheet(
          title: '${circle.name} options',
          subtitle: isAdmin ? 'Admin controls' : 'Circle actions',
          child: Column(
            children: [
              _CircleMenuAction(
                icon: Icons.qr_code_2_rounded,
                color: AppColors.violet,
                title: 'Show QR invite',
                subtitle: 'A scannable code for people you trust.',
                onTap: () => run(() => _showQr(context, circle)),
              ),
              _CircleMenuAction(
                icon: Icons.ios_share_rounded,
                color: AppColors.info,
                title: 'Share invite',
                subtitle: 'Send the invite code in any app.',
                onTap: () => run(() => _shareInvite(context, circle)),
              ),
              _CircleMenuAction(
                icon: Icons.copy_rounded,
                color: AppColors.warning,
                title: 'Copy invite code',
                subtitle: circle.inviteCode,
                onTap: () => run(() => copyText(context, circle.inviteCode, message: 'Invite code copied.')),
              ),
              if (isAdmin) ...[
                _CircleMenuAction(
                  icon: Icons.refresh_rounded,
                  color: AppColors.warning,
                  title: 'Reset invite code',
                  subtitle: 'Old codes and QR images stop working.',
                  onTap: () => run(() => _resetCode(context, state, circle)),
                ),
                if (!state.isLive)
                  _CircleMenuAction(
                    icon: Icons.person_add_alt_1_rounded,
                    color: AppColors.safe,
                    title: 'Add demo join request',
                    subtitle: 'Preview the accept and decline flow.',
                    onTap: () => run(() {
                      final result = state.simulateJoinRequest(circle.id);
                      showAppSnack(
                        context,
                        result.message,
                        icon: result.ok ? Icons.person_add_alt_1_rounded : Icons.info_outline_rounded,
                        color: result.ok ? AppColors.safe : AppColors.warning,
                      );
                    }),
                  ),
              ],
              _CircleMenuAction(
                icon: Icons.logout_rounded,
                color: AppColors.coralBright,
                title: 'Leave Circle',
                subtitle: 'Stop receiving alerts and seeing live locations.',
                onTap: () => run(() => _confirmLeave(context, state, circle)),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _resetCode(BuildContext context, AppState state, Circle circle) async {
    final ok = await showAppConfirm(
      context,
      title: 'Reset invite code?',
      message: 'The old code and QR stop working immediately. Everyone already in ${circle.name} stays a member.',
      confirmLabel: 'Reset code',
      icon: Icons.refresh_rounded,
    );
    if (!ok) return;
    final result = await state.regenerateInviteCode(circle.id);
    if (!context.mounted) return; // ignore: use_build_context_synchronously
    showAppSnack(
      context,
      result.ok ? 'New invite code: ${result.id}' : result.message,
      icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
      color: result.ok ? AppColors.safe : AppColors.warning,
    );
  }

  Future<void> _confirmLeave(BuildContext context, AppState state, Circle circle) async {
    final isAdmin = circle.isAdmin(state.user.id);
    final others = circle.members.where((m) => m.id != state.user.id).toList();
    final isOnlyAdmin = isAdmin && others.isNotEmpty && others.every((m) => !m.isAdmin);
    final ok = await showAppConfirm(
      context,
      title: 'Leave ${circle.name}?',
      message: others.isEmpty
          ? 'You\'re the only member, so this Circle will be removed from your account.'
          : isOnlyAdmin
              ? 'You\'re the only admin. Make another member an admin first, or your request will be blocked.'
              : 'You\'ll stop receiving alerts, seeing live locations and reading this Circle\'s emergency chats.',
      confirmLabel: 'Leave Circle',
      destructive: true,
      icon: Icons.logout_rounded,
    );
    if (!ok) return;
    final result = await state.leaveCircle(circle.id);
    if (!context.mounted) return; // ignore: use_build_context_synchronously
    showAppSnack(
      context,
      result.message,
      icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
      color: result.ok ? AppColors.safe : AppColors.warning,
    );
    if (result.ok) Navigator.of(context).pop();
  }

  void _openMemberActions(BuildContext context, AppState state, Circle circle, CircleMember member) {
    final isAdmin = circle.isAdmin(state.user.id);
    if (!isAdmin) return;
    showAppSheet<void>(
      context,
      builder: (sheetContext) {
        void run(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return AppSheet(
          title: member.name,
          subtitle: '${member.relationship} · ${circle.name}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Avatar(
                    name: member.name,
                    colorValue: member.colorValue,
                    size: 54,
                    online: member.isOnline,
                    ringColor: AppColors.surface,
                    ringWidth: 3,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Pill(label: member.role.label, icon: roleIconFor(member.role), color: roleColor(member.role)),
                        Pill(
                          label: member.isAdmin ? 'Admin' : 'Member',
                          icon: member.isAdmin ? Icons.admin_panel_settings_rounded : Icons.person_rounded,
                          color: member.isAdmin ? AppColors.safe : AppColors.muted,
                        ),
                        Pill(
                          label: member.isOnline ? 'Online' : 'Offline',
                          color: member.isOnline ? AppColors.safe : AppColors.muted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('RESPONDER ROLE', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
              const SizedBox(height: 8),
              SegmentedPill(
                options: [
                  for (final role in UserRole.values)
                    SegmentedOption(role.name, role.label, icon: roleIconFor(role)),
                ],
                selectedId: member.role.name,
                onChanged: (value) {
                  UserRole picked = UserRole.sister;
                  for (final role in UserRole.values) {
                    if (role.name == value) picked = role;
                  }
                  run(() async {
                    final result = await state.setMemberRole(circle.id, member.id, picked);
                    if (!context.mounted) return; // ignore: use_build_context_synchronously
                    showAppSnack(
                      context,
                      result.message,
                      icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                      color: result.ok ? AppColors.safe : AppColors.warning,
                    );
                  });
                },
              ),
              const SizedBox(height: 8),
              Text(
                'Guardians receive SOS alerts and can respond. Sisters can trigger SOS and start monitored journeys. Both can do everything.',
                style: appText(size: 11.5, color: AppColors.muted, height: 1.45),
              ),
              const SizedBox(height: 16),
              _CircleMenuAction(
                icon: member.isAdmin ? Icons.remove_moderator_rounded : Icons.admin_panel_settings_rounded,
                color: AppColors.safe,
                title: member.isAdmin ? 'Remove admin access' : 'Make Circle admin',
                subtitle: member.isAdmin
                    ? 'They stay in the Circle but can\'t manage members or routing.'
                    : 'They can approve members, change routing and close SOS alerts.',
                onTap: () => run(() async {
                  final result = await state.setMemberAdmin(circle.id, member.id, !member.isAdmin);
                  if (!context.mounted) return; // ignore: use_build_context_synchronously
                  showAppSnack(
                    context,
                    result.message,
                    icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                    color: result.ok ? AppColors.safe : AppColors.warning,
                  );
                }),
              ),
              _CircleMenuAction(
                icon: Icons.person_remove_rounded,
                color: AppColors.coralBright,
                title: 'Remove from Circle',
                subtitle: 'They lose access to alerts, map and chats for ${circle.name}.',
                onTap: () => run(() async {
                  final confirmed = await showAppConfirm(
                    context,
                    title: 'Remove ${member.name}?',
                    message: '${member.name} will lose access to ${circle.name} immediately. You can invite them again later with a new code.',
                    confirmLabel: 'Remove',
                    destructive: true,
                    icon: Icons.person_remove_rounded,
                  );
                  if (!confirmed) return;
                  // ignore: use_build_context_synchronously
                  if (!context.mounted) return;
                  final result = await state.removeCircleMember(circle.id, member.id);
                  if (!context.mounted) return; // ignore: use_build_context_synchronously
                  showAppSnack(
                    context,
                    result.message,
                    icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                    color: result.ok ? AppColors.safe : AppColors.warning,
                  );
                }),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CircleHeroCard extends StatelessWidget {
  final Circle circle;
  final bool isAdmin;
  final VoidCallback onShowQr;
  final VoidCallback onShare;
  final VoidCallback onCopy;

  const _CircleHeroCard({
    required this.circle,
    required this.isAdmin,
    required this.onShowQr,
    required this.onShare,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final color = Color(circle.colorValue);
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: [color.withOpacity(0.22), AppColors.surface, AppColors.surface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: color.withOpacity(0.35)),
        boxShadow: [
          BoxShadow(color: color.withOpacity(0.1), blurRadius: 28, offset: const Offset(0, 12)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(icon: circleIconFor(circle.iconKey), color: color, size: 52, iconSize: 25, radius: 17, filled: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      circle.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: appText(size: 20, weight: FontWeight.w800, letterSpacing: -0.5, height: 1.18),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Created ${formatShortDate(circle.createdAt, DateTime.now())}',
                      style: appText(size: 11.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Text(circle.description, style: appText(size: 12.5, color: AppColors.textSoft, height: 1.45)),
          const SizedBox(height: 13),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Pill(
                label: isAdmin ? 'Admin' : 'Member',
                icon: isAdmin ? Icons.admin_panel_settings_rounded : Icons.person_rounded,
                color: isAdmin ? AppColors.safe : AppColors.muted,
              ),
              Pill(label: '${circle.members.length} members', icon: Icons.groups_rounded, color: AppColors.info),
              Pill(label: '${circle.responders.length} on watch', icon: Icons.shield_rounded, color: AppColors.safe),
            ],
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.25),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: Colors.white.withOpacity(0.09)),
            ),
            child: Row(
              children: [
                const IconBadge(icon: Icons.key_rounded, color: AppColors.warning, size: 34, iconSize: 17, radius: 11),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('INVITE CODE', style: appText(size: 8.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
                      const SizedBox(height: 1),
                      Text(circle.inviteCode, style: appText(size: 15.5, weight: FontWeight.w800, letterSpacing: 0.7)),
                    ],
                  ),
                ),
                AppIconButton(icon: Icons.copy_rounded, size: 34, tooltip: 'Copy invite code', onPressed: onCopy),
              ],
            ),
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: GradientButton(
                  label: 'QR invite',
                  icon: Icons.qr_code_2_rounded,
                  height: 44,
                  fontSize: 13,
                  padding: EdgeInsets.zero,
                  onPressed: onShowQr,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GradientButton(
                  label: 'Share invite',
                  icon: Icons.ios_share_rounded,
                  style: AppButtonStyle.secondary,
                  height: 44,
                  fontSize: 13,
                  padding: EdgeInsets.zero,
                  onPressed: onShare,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _JoinRequestCard extends StatelessWidget {
  final JoinRequest request;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  const _JoinRequestCard({required this.request, required this.onAccept, required this.onDecline});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      borderColor: AppColors.warning.withOpacity(0.28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(name: request.name, colorValue: request.colorValue, size: 42, ringColor: AppColors.surface),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            request.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: appText(size: 14, weight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Pill(
                          label: request.role.label,
                          color: roleColor(request.role),
                          fontSize: 8.5,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    NowBuilder(
                      builder: (context, now) => Text(
                        '${request.relationship} · asked ${timeAgo(request.requestedAt, now)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(size: 11, color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderSoft),
            ),
            child: Text(
              '"${request.note}"',
              style: appText(size: 12, color: AppColors.textSoft, height: 1.4),
            ),
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: GradientButton(
                  label: 'Decline',
                  icon: Icons.close_rounded,
                  style: AppButtonStyle.secondary,
                  height: 40,
                  fontSize: 12.5,
                  padding: EdgeInsets.zero,
                  onPressed: onDecline,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GradientButton(
                  label: 'Accept',
                  icon: Icons.check_rounded,
                  style: AppButtonStyle.success,
                  height: 40,
                  fontSize: 12.5,
                  padding: EdgeInsets.zero,
                  onPressed: onAccept,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  final CircleMember member;
  final bool isYou;
  final bool canManage;
  final VoidCallback? onTap;

  const _MemberTile({
    required this.member,
    required this.isYou,
    required this.canManage,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final live = member.isOnline && member.isSharingLocation;
    final relationship = member.relationship.trim();
    final roleLabel = member.role.label;
    final details = (relationship.isEmpty || relationship.toLowerCase() == roleLabel.toLowerCase())
        ? roleLabel
        : '$relationship · $roleLabel';
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      radius: 20,
      child: Row(
        children: [
          Avatar(
            name: member.name,
            colorValue: member.colorValue,
            size: 42,
            online: member.isOnline,
            ringColor: AppColors.surface,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        member.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(size: 13.5, weight: FontWeight.w800),
                      ),
                    ),
                    if (isYou) ...[
                      const SizedBox(width: 5),
                      const Pill(label: 'YOU', color: AppColors.coral, fontSize: 8, padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2)),
                    ],
                    if (member.isAdmin) ...[
                      const SizedBox(width: 5),
                      const Pill(label: 'ADMIN', color: AppColors.safe, fontSize: 8, padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2)),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '$details${member.isSample ? ' · sample' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (live)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(color: AppColors.safe, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 4),
                    Text('LIVE', style: appText(size: 8.5, weight: FontWeight.w800, color: AppColors.safe, letterSpacing: 0.5)),
                  ],
                )
              else
                Text(
                  member.isOnline ? 'ONLINE' : 'OFFLINE',
                  style: appText(
                    size: 8.5,
                    weight: FontWeight.w800,
                    color: member.isOnline ? AppColors.warning : AppColors.mutedDark,
                    letterSpacing: 0.5,
                  ),
                ),
              if (canManage) ...[
                const SizedBox(height: 4),
                const Icon(Icons.tune_rounded, size: 15, color: AppColors.mutedDark),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailRoutingOption extends StatelessWidget {
  final EmergencyRouting routing;
  final bool selected;
  final Color color;
  final bool readOnly;
  final VoidCallback onTap;

  const _DetailRoutingOption({
    required this.routing,
    required this.selected,
    required this.color,
    required this.readOnly,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.1) : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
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
              width: 21,
              height: 21,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? color : Colors.transparent,
                border: Border.all(color: selected ? color : AppColors.mutedDark, width: 1.6),
              ),
              alignment: Alignment.center,
              child: selected ? const Icon(Icons.check_rounded, size: 13, color: Colors.white) : null,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(routing.label, style: appText(size: 13.5, weight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(routing.description, style: appText(size: 11.8, color: AppColors.muted, height: 1.42)),
                ],
              ),
            ),
            if (readOnly) ...[
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.mutedDark),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CircleMenuAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _CircleMenuAction({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        radius: 18,
        color: AppColors.surfaceHigh,
        borderColor: AppColors.border,
        child: Row(
          children: [
            IconBadge(icon: icon, color: color, size: 38, iconSize: 18, radius: 12),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: appText(size: 13, weight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: appText(size: 11, color: AppColors.muted, height: 1.35)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, size: 19, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
