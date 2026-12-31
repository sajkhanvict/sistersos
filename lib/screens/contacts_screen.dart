import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/actions.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../services/contacts_service.dart';

/// Finds SisterSOS users from the phone's address book and invites them to a
/// Circle. Phone numbers are turned into private hashes on the device; only
/// the hashes are sent to the server for matching.
class ContactsScreen extends StatefulWidget {
  const ContactsScreen({Key? key}) : super(key: key);

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final ContactsService _contacts = ContactsService();
  bool _started = false;
  bool _loading = true;
  bool _permissionDenied = false;
  bool _checkedDevice = false;
  int _contactCount = 0;
  String? _error;
  String? _circleId;
  List<ContactMatch> _matches = const [];
  final Set<String> _inviting = <String>{};
  final Set<String> _invited = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _circleId = AppScope.of(context).primaryCircle?.id;
    _load();
  }

  Future<void> _load() async {
    final state = AppScope.of(context);
    final circleId = _circleId ?? state.primaryCircle?.id;
    if (circleId == null) {
      setState(() {
        _loading = false;
        _error = 'Create or join a Circle first, then find contacts to invite.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _permissionDenied = false;
      _circleId = circleId;
    });
    try {
      final contacts = await _contacts.loadContactHashes();
      if (!mounted) return;
      final hashes = contacts.map((c) => c.hash).toList();
      final matches = await state.findContacts(circleId: circleId, hashes: hashes);
      if (!mounted) return;
      setState(() {
        _contactCount = contacts.length;
        _checkedDevice = true;
        _matches = matches;
        _loading = false;
      });
    } on ContactsException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _permissionDenied = error.permissionDenied;
        _error = error.message;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not check contacts right now. Try again.';
      });
    }
  }

  Future<void> _invite(ContactMatch match) async {
    final state = AppScope.of(context);
    final circleId = _circleId;
    if (circleId == null || _inviting.contains(match.id)) return;
    setState(() => _inviting.add(match.id));
    final result = await state.inviteContactToCircle(toUserId: match.id, circleId: circleId);
    if (!mounted) return;
    setState(() {
      _inviting.remove(match.id);
      if (result.ok) _invited.add(match.id);
    });
    showAppSnack(
      context,
      result.message,
      icon: result.ok ? Icons.mark_email_read_rounded : Icons.info_outline_rounded,
      color: result.ok ? AppColors.safe : AppColors.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final circles = state.circles;
    final circle = _circleId == null ? null : state.circleById(_circleId!);
    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              AppPageHeader(
                title: 'Find contacts',
                subtitle: 'Match phone contacts to SisterSOS users',
                onBack: () => Navigator.of(context).pop(),
                trailing: AppIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Check again',
                  onPressed: () {
                    if (!_loading) _load();
                  },
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.coralBright,
                  backgroundColor: AppColors.surface,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 40),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                        child: AppCard(
                          padding: const EdgeInsets.all(13),
                          radius: 18,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.safe),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  'Contact phone numbers are turned into private hashes on this phone. Only the hashes are sent, so unmatched contacts stay private. People you invite must accept before they join.',
                                  style: appText(size: 11.5, color: AppColors.muted, height: 1.42),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (circles.length > 1)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final item in circles)
                                _CircleChoice(
                                  label: item.name,
                                  selected: item.id == _circleId,
                                  onTap: (_loading || item.id == _circleId)
                                      ? null
                                      : () {
                                          setState(() => _circleId = item.id);
                                          _load();
                                        },
                                ),
                            ],
                          ),
                        ),
                      if (_loading)
                        Padding(
                          padding: const EdgeInsets.only(top: 70),
                          child: Column(
                            children: [
                              const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.coralBright),
                              ),
                              const SizedBox(height: 14),
                              Text('Checking your contacts…', style: appText(size: 12.5, color: AppColors.muted)),
                            ],
                          ),
                        )
                      else if (_error != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                          child: AppCard(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              children: [
                                IconBadge(
                                  icon: _permissionDenied ? Icons.contacts_rounded : Icons.cloud_off_rounded,
                                  color: AppColors.warning,
                                  size: 46,
                                  iconSize: 22,
                                  radius: 15,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _permissionDenied ? 'Contacts permission needed' : 'Contacts did not load',
                                  textAlign: TextAlign.center,
                                  style: appText(size: 15, weight: FontWeight.w800),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: appText(size: 12.5, color: AppColors.muted, height: 1.45),
                                ),
                                const SizedBox(height: 14),
                                if (_permissionDenied) ...[
                                  GradientButton(
                                    label: 'Open settings',
                                    icon: Icons.settings_rounded,
                                    height: 44,
                                    fontSize: 13,
                                    onPressed: () {
                                      openAppSettings();
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                GradientButton(
                                  label: 'Try again',
                                  icon: Icons.refresh_rounded,
                                  style: AppButtonStyle.secondary,
                                  height: 44,
                                  fontSize: 13,
                                  onPressed: _load,
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (_matches.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                          child: AppCard(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: EmptyState(
                              icon: Icons.contacts_rounded,
                              title: 'No contacts on SisterSOS yet',
                              message: _checkedDevice && _contactCount > 0
                                  ? 'None of your $_contactCount phone contacts are on SisterSOS yet. Share your invite code instead.'
                                  : 'No phone contacts found on this device. Share your invite code instead.',
                              action: circle == null
                                  ? null
                                  : GradientButton(
                                      label: 'Copy invite code',
                                      icon: Icons.copy_rounded,
                                      expand: false,
                                      height: 44,
                                      fontSize: 13,
                                      style: AppButtonStyle.secondary,
                                      onPressed: () => copyText(
                                        context,
                                        circle.inviteCode,
                                        message: 'Invite code copied.',
                                      ),
                                    ),
                            ),
                          ),
                        )
                      else ...[
                        SectionHeader(
                          title: '${_matches.length} ${_matches.length == 1 ? 'contact' : 'contacts'} found',
                          subtitle: 'Tap Invite to send a request. They choose whether to join.',
                        ),
                        for (final match in _matches)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                            child: AppCard(
                              padding: const EdgeInsets.all(13),
                              radius: 20,
                              child: Row(
                                children: [
                                  Avatar(
                                    name: match.name,
                                    colorValue: kAvatarPalette[match.name.hashCode.abs() % kAvatarPalette.length],
                                    size: 42,
                                    ringColor: AppColors.surface,
                                    ringWidth: 2,
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          match.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: appText(size: 14, weight: FontWeight.w800),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          match.label == match.name ? 'On SisterSOS' : '${match.name} on SisterSOS',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: appText(size: 11.5, color: AppColors.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _trailing(match),
                                ],
                              ),
                            ),
                          ),
                      ],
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

  Widget _trailing(ContactMatch match) {
    if (match.alreadyMember) {
      return const Pill(label: 'IN CIRCLE', color: AppColors.safe, fontSize: 8.5);
    }
    if (match.invited || _invited.contains(match.id)) {
      return const Pill(label: 'INVITED', color: AppColors.warning, fontSize: 8.5);
    }
    if (match.incomingInvite) {
      return const Pill(label: 'CHECK INVITES', color: AppColors.violet, fontSize: 8.5);
    }
    final busy = _inviting.contains(match.id);
    return GradientButton(
      label: busy ? 'Sending…' : 'Invite',
      icon: busy ? null : Icons.person_add_alt_1_rounded,
      expand: false,
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      fontSize: 12,
      onPressed: busy ? null : () => _invite(match),
    );
  }
}

class _CircleChoice extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _CircleChoice({required this.label, required this.selected, this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.coral : AppColors.border;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.coral.withOpacity(0.14) : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withOpacity(selected ? 0.7 : 1), width: selected ? 1.4 : 1),
        ),
        child: Text(
          label,
          style: appText(size: 11.5, weight: FontWeight.w700, color: selected ? AppColors.text : AppColors.muted),
        ),
      ),
    );
  }
}
