import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/actions.dart';
import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../data/demo_data.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/sister_map.dart';
import 'circle_detail_screen.dart';

class CommandCenterScreen extends StatefulWidget {
  final String? alertId;
  final bool embedded;

  const CommandCenterScreen({Key? key, this.alertId, this.embedded = false}) : super(key: key);

  @override
  State<CommandCenterScreen> createState() => _CommandCenterScreenState();
}

class _CommandCenterScreenState extends State<CommandCenterScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  int _tab = 0;

  @override
  void didUpdateWidget(covariant CommandCenterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.alertId != oldWidget.alertId) {
      _tab = 0;
      _messageController.clear();
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (target > 0) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final alert = widget.alertId != null ? state.alertById(widget.alertId!) : state.focusedAlert;
    if (alert == null) {
      final fallback = Center(
        child: EmptyState(
          icon: Icons.radar_rounded,
          title: 'No alert selected',
          message: 'This alert is no longer available.',
          action: widget.embedded
              ? null
              : GradientButton(
                  label: 'Go back',
                  expand: false,
                  onPressed: () => Navigator.of(context).pop(),
                ),
        ),
      );
      return widget.embedded ? SafeArea(child: fallback) : Scaffold(body: AmbientBackground(child: fallback));
    }

    final circle = state.circleById(alert.circleId);
    final user = state.user;
    final own = alert.isOwn(user.id);
    final active = alert.isActive;

    final body = SingleChildScrollView(
      controller: _scrollController,
      padding: EdgeInsets.only(bottom: widget.embedded ? 118 : 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(context, state, alert, circle, own, active),
          _buildMap(context, state, alert, circle, own, active),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _MetricStrip(alert: alert, circle: circle, own: own, active: active),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: SegmentedPill(
              options: [
                const SegmentedOption('overview', 'Overview', icon: Icons.dashboard_rounded),
                SegmentedOption('chat', 'Chat · ${alert.messages.length}', icon: Icons.chat_bubble_rounded),
                SegmentedOption('team', 'Team · ${alert.responders.length}', icon: Icons.groups_rounded),
              ],
              selectedId: _tab == 0 ? 'overview' : (_tab == 1 ? 'chat' : 'team'),
              onChanged: (value) {
                setState(() {
                  _tab = value == 'overview' ? 0 : (value == 'chat' ? 1 : 2);
                });
                if (_tab == 1) _scrollToBottom();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _tab == 0
                ? _buildOverview(context, state, alert, circle, own, active)
                : _tab == 1
                    ? _buildChat(context, state, alert, circle, own, active)
                    : _buildTeam(context, state, alert, circle, own, active),
          ),
        ],
      ),
    );

    if (widget.embedded) return SafeArea(bottom: false, child: body);
    return Scaffold(
      body: AmbientBackground(child: SafeArea(child: body)),
    );
  }

  // ---------------------------------------------------------------------------
  // Header & map
  // ---------------------------------------------------------------------------

  Widget _buildHeader(
    BuildContext context,
    AppState state,
    SosAlert alert,
    Circle? circle,
    bool own,
    bool active,
  ) {
    final cName = circle?.name ?? 'Circle';
    final modeText = active ? (own ? 'Your live alert' : 'Active SOS') : 'Archived alert';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, widget.embedded ? 12 : 8, 20, 10),
      child: Row(
        children: [
          if (!widget.embedded) ...[
            AppIconButton(icon: Icons.arrow_back_rounded, onPressed: () => Navigator.of(context).pop()),
            const SizedBox(width: 10),
          ],
          IconBadge(
            icon: active ? Icons.sos_rounded : Icons.history_rounded,
            color: active ? AppColors.coral : AppColors.safe,
            filled: active,
            size: 40,
            iconSize: 20,
            radius: 13,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SOS Command Center',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 18.5, weight: FontWeight.w800, letterSpacing: -0.4),
                ),
                const SizedBox(height: 2),
                Text(
                  '$cName · $modeText',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 11.5, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppIconButton(icon: Icons.more_horiz_rounded, onPressed: () => _openMenu(context, state, alert)),
        ],
      ),
    );
  }

  _MapBundle _mapBundle(
    AppState state,
    SosAlert alert,
    Circle? circle,
    bool own,
    DateTime now,
  ) {
    final user = state.user;
    final pins = <MapPinData>[];
    final lines = <MapLineData>[];
    final areas = <MapAreaData>[];
    final active = alert.isActive;
    final victim = circle?.memberById(alert.triggeredById);
    var victimPoint = alert.point;
    if (state.isLive && active) {
      if (own) {
        if (user.point.lat != 0 || user.point.lng != 0) victimPoint = user.point;
      } else if (alert.livePoint != null) {
        victimPoint = alert.livePoint!;
      } else if (victim != null &&
          victim.isSharingLocation &&
          (victim.point.lat != 0 || victim.point.lng != 0)) {
        victimPoint = victim.point;
      }
    }
    final victimAccuracy = state.isLive && active
        ? (own ? user.locationAccuracyM : (victim?.accuracyM ?? alert.accuracyM))
        : alert.accuracyM;

    pins.add(
      MapPinData(
        id: 'victim',
        point: victimPoint,
        label: own ? 'You · needs help' : '${firstNameOf(alert.triggeredByName)} · needs help',
        kind: MapPinKind.victim,
        name: alert.triggeredByName,
        colorValue: victim?.colorValue ?? state.user.colorValue,
        pulse: active,
        showLabel: true,
      ),
    );

    areas.add(
      MapAreaData(
        point: victimPoint,
        radiusMeters: math.max(75, victimAccuracy * 5),
        color: AppColors.coral,
      ),
    );

    Journey? linked;
    for (final journey in state.journeys) {
      if (journey.id == alert.journeyId || journey.sosAlertId == alert.id) linked = journey;
    }
    if (linked == null && own) linked = state.activeOwnJourney;
    if (linked != null) {
      final routeProgress = state.journeyProgress(linked, now);
      lines.add(MapLineData(points: linked.traveledPathAt(routeProgress), color: AppColors.coral, width: 4.5));
      lines.add(
        MapLineData(
          points: linked.remainingPathFrom(routeProgress),
          color: Colors.white.withOpacity(0.2),
          width: 3,
        ),
      );
    }

    var arrivedIndex = 0;
    for (final responder in alert.responders) {
      if (responder.status == ResponderStatus.unable) continue;
      final member = circle?.memberById(responder.memberId);
      if (member == null) continue;
      var point = member.point;
      if (state.isLive) {
        if (point.lat == 0 && point.lng == 0) point = victimPoint;
      } else if (responder.status == ResponderStatus.arrived) {
        arrivedIndex++;
        point = DemoData.offsetGeo(alert.point, 0.00024 * arrivedIndex, 0.0003 * arrivedIndex);
      }
      final isMe = responder.memberId == user.id;
      final suffix = responder.status == ResponderStatus.arrived
          ? 'arrived'
          : responder.status == ResponderStatus.checkingIn
              ? 'checking in'
              : '${responder.etaMinutes} min';
      pins.add(
        MapPinData(
          id: 'resp-${responder.memberId}',
          point: point,
          label: '${isMe ? 'You' : firstNameOf(responder.name)} · $suffix',
          kind: member.role.canRespond ? MapPinKind.guardian : MapPinKind.sister,
          name: responder.name,
          colorValue: member.colorValue,
          online: true,
          showLabel: true,
        ),
      );
    }

    if (!own && alert.responderFor(user.id) == null) {
      pins.add(
        MapPinData(
          id: 'me',
          point: user.point,
          label: 'You',
          kind: MapPinKind.user,
          name: user.name,
          colorValue: user.colorValue,
          online: true,
          showLabel: true,
        ),
      );
    }

    return _MapBundle(pins: pins, lines: lines, areas: areas);
  }

  Widget _buildMap(
    BuildContext context,
    AppState state,
    SosAlert alert,
    Circle? circle,
    bool own,
    bool active,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
      child: Container(
        height: 264,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: active ? AppColors.coral.withOpacity(0.3) : AppColors.border,
          ),
          boxShadow: [
            BoxShadow(
              color: active ? AppColors.coral.withOpacity(0.1) : Colors.black.withOpacity(0.3),
              blurRadius: 26,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: NowBuilder(
          builder: (context, now) {
            final bundle = _mapBundle(state, alert, circle, own, now);
            return Stack(
              children: [
                SisterMap(
                  pins: bundle.pins,
                  lines: bundle.lines,
                  areas: bundle.areas,
                  initialCenter: alert.point,
                  fitKey: '${alert.id}-${active ? 'live' : 'archived'}',
                  borderRadius: BorderRadius.zero,
                  fitPadding: const EdgeInsets.fromLTRB(46, 62, 46, 68),
                  onPinTap: (pin) => _handlePinTap(context, state, alert, circle, pin),
                ),
                Positioned(
                  left: 12,
                  top: 12,
                  child: _LiveBadge(alert: alert, now: now),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _handlePinTap(
    BuildContext context,
    AppState state,
    SosAlert alert,
    Circle? circle,
    MapPinData pin,
  ) {
    if (circle == null) return;
    if (pin.id == 'me') {
      showAppSnack(
        context,
        'This is your live position. Update it from Profile → Safety & privacy.',
        icon: Icons.my_location_rounded,
        color: AppColors.coral,
      );
      return;
    }
    String? memberId;
    if (pin.id == 'victim') {
      memberId = alert.triggeredById;
    } else if (pin.id.startsWith('resp-')) {
      memberId = pin.id.substring(5);
    }
    if (memberId == null) return;
    final member = circle.memberById(memberId);
    if (member == null) return;
    final responder = alert.responderFor(memberId);
    final isVictim = memberId == alert.triggeredById;
    showAppSheet<void>(
      context,
      builder: (sheetContext) => AppSheet(
        title: member.name,
        subtitle: isVictim
            ? 'Person who triggered this SOS · ${circle.name}'
            : '${responder?.status.label ?? 'Guardian'} · ${circle.name}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Avatar(
                  name: member.name,
                  colorValue: member.colorValue,
                  size: 58,
                  online: member.isOnline,
                  ringColor: AppColors.surface,
                  ringWidth: 3,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Pill(
                        label: member.role.label,
                        icon: roleIconFor(member.role),
                        color: roleColor(member.role),
                      ),
                      if (responder != null)
                        Pill(
                          label: responder.status.label,
                          icon: responderIcon(responder.status),
                          color: responderColor(responder.status),
                        )
                      else if (isVictim)
                        const Pill(label: 'Needs help', icon: Icons.sos_rounded, color: AppColors.coralBright),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.place_rounded, size: 15, color: AppColors.coralBright),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          isVictim
                              ? '${alert.liveLabel ?? alert.label} · ±${(alert.liveLabel != null ? member.accuracyM : alert.accuracyM).round()} m'
                              : '${member.locationLabel} · ±${member.accuracyM.round()} m',
                          style: appText(size: 12.5, weight: FontWeight.w700, color: AppColors.textSoft, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                  if (responder != null && responder.status != ResponderStatus.unable) ...[
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Icon(responderIcon(responder.status), size: 15, color: responderColor(responder.status)),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            responder.status == ResponderStatus.arrived
                                ? 'On scene now'
                                : '${formatDistanceKm(responder.distanceKm)} away · ETA ${responder.etaMinutes} min',
                            style: appText(size: 12, color: AppColors.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: GradientButton(
                    label: 'Call ${firstNameOf(member.name)}',
                    icon: Icons.phone_in_talk_rounded,
                    style: AppButtonStyle.secondary,
                    height: 48,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      dialPhone(context, member.phone);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GradientButton(
                    label: 'Reply in chat',
                    icon: Icons.chat_bubble_rounded,
                    height: 48,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      setState(() => _tab = 1);
                      _scrollToBottom();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Overview tab
  // ---------------------------------------------------------------------------

  Widget _buildOverview(
    BuildContext context,
    AppState state,
    SosAlert alert,
    Circle? circle,
    bool own,
    bool active,
  ) {
    final user = state.user;
    final responders = _sortedResponders(alert);
    final preview = responders.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SummaryCard(alert: alert, circle: circle, own: own),
        const SizedBox(height: 12),
        if (active) ...[
          own
              ? _buildOwnControls(context, state, alert)
              : _ResponseCard(alert: alert, circle: circle),
          const SizedBox(height: 12),
        ],
        _ToolsRow(
          callLabel: own ? 'Call 999' : 'Call ${firstNameOf(alert.triggeredByName)}',
          callIcon: own ? Icons.phone_in_talk_rounded : Icons.call_rounded,
          callColor: own ? AppColors.coral : AppColors.safe,
          onCall: () {
            if (own) {
              dialPhone(context, '999');
            } else {
              dialPhone(context, circle?.memberById(alert.triggeredById)?.phone ?? '');
            }
          },
          onCopy: () => _copyUpdate(context, state, alert),
          onCircle: () => _openCircle(context, circle),
        ),
        const SizedBox(height: 20),
        _SectionTitle(
          title: 'Responders',
          trailing: responders.isEmpty ? null : '${responders.length}',
        ),
        const SizedBox(height: 10),
        if (preview.isEmpty)
          _InfoNote(
            icon: Icons.hourglass_top_rounded,
            color: active ? AppColors.warning : AppColors.muted,
            text: active
                ? (own
                    ? 'Your Circle was alerted. Responses will appear here in real time.'
                    : 'No one has responded yet. Set your status above so ${firstNameOf(alert.triggeredByName)} knows you are coming.')
                : 'No one recorded a response before this alert closed.',
          )
        else
          for (final responder in preview)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ResponderTile(
                responder: responder,
                member: circle?.memberById(responder.memberId),
                isMe: responder.memberId == user.id,
              ),
            ),
        if (responders.length > preview.length) ...[
          const SizedBox(height: 2),
          GradientButton(
            label: 'View all ${responders.length} responders',
            icon: Icons.groups_rounded,
            style: AppButtonStyle.secondary,
            height: 44,
            fontSize: 13,
            onPressed: () => setState(() => _tab = 2),
          ),
        ],
        if (alert.messages.isNotEmpty) ...[
          const SizedBox(height: 18),
          _SectionTitle(title: 'Emergency chat', trailing: '${alert.messages.length}'),
          const SizedBox(height: 10),
          _ChatPreview(
            alert: alert,
            onTap: () {
              setState(() => _tab = 1);
              _scrollToBottom();
            },
          ),
        ],
        const SizedBox(height: 16),
        _InfoNote(
          icon: Icons.lock_outline_rounded,
          color: AppColors.mutedDark,
          text: active
              ? 'Private to ${circle?.name ?? 'this Circle'}. Live location and chat archive automatically when the SOS ends.'
              : 'This alert is archived. Its chat is read-only and stays available to ${circle?.name ?? 'the Circle'}.',
        ),
      ],
    );
  }

  Widget _buildOwnControls(BuildContext context, AppState state, SosAlert alert) {
    return AppCard(
      padding: const EdgeInsets.all(15),
      radius: 22,
      gradient: const LinearGradient(
        colors: [Color(0xFF12251F), Color(0xFF15141C)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderColor: AppColors.safe.withOpacity(0.3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(icon: Icons.verified_user_rounded, color: AppColors.safe, size: 38, iconSize: 19, radius: 12),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('You are in control', style: appText(size: 14.5, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      'Guardians can see your live location until you end this SOS.',
                      style: appText(size: 11.5, color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: GradientButton(
                  label: 'I\'m safe · End SOS',
                  icon: Icons.verified_rounded,
                  style: AppButtonStyle.success,
                  height: 46,
                  fontSize: 13,
                  padding: EdgeInsets.zero,
                  onPressed: () => _confirmResolve(context, state, alert, true),
                ),
              ),
              const SizedBox(width: 8),
              AppIconButton(
                icon: Icons.campaign_rounded,
                size: 46,
                tooltip: 'Nudge guardians',
                onPressed: () async {
                  final result = await state.nudgeResponders(alert.id);
                  if (!context.mounted) return; // ignore: use_build_context_synchronously
                  showAppSnack(
                    context,
                    result.message,
                    icon: Icons.campaign_rounded,
                    color: AppColors.violet,
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _copyUpdate(BuildContext context, AppState state, SosAlert alert) {
    final text = 'SisterSOS alert: ${alert.triggeredByName} — ${alert.message}\n'
        'Location: ${alert.liveLabel ?? alert.label} (${(alert.livePoint ?? alert.point).lat.toStringAsFixed(5)}, ${(alert.livePoint ?? alert.point).lng.toStringAsFixed(5)})\n'
        'Started ${formatClock(alert.startedAt)} · Circle: ${state.circleName(alert.circleId)}';
    copyText(context, text, message: 'Alert update copied. Paste it into any app.');
  }

  void _openCircle(BuildContext context, Circle? circle) {
    if (circle == null) {
      showAppSnack(context, 'This Circle is no longer available.', icon: Icons.info_outline_rounded, color: AppColors.warning);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => CircleDetailScreen(circleId: circle.id)),
    );
  }

  // ---------------------------------------------------------------------------
  // Chat tab
  // ---------------------------------------------------------------------------

  Widget _buildChat(
    BuildContext context,
    AppState state,
    SosAlert alert,
    Circle? circle,
    bool own,
    bool active,
  ) {
    final quickReplies = own
        ? const ['Please hurry', 'Call me', 'I\'m somewhere bright', 'Stay on the line']
        : const ['On my way', 'Stay where you are', 'I\'ve called 999', 'Help is close'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!active) ...[
          const _InfoNote(
            icon: Icons.lock_rounded,
            color: AppColors.violet,
            text: 'This emergency chat is archived and read-only. It closed when the SOS ended.',
          ),
          const SizedBox(height: 14),
        ],
        _ChatThread(alert: alert, currentUserId: state.user.id),
        if (active) ...[
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _QuickChip(
                  label: 'Share location',
                  icon: Icons.share_location_rounded,
                  onTap: () => _sendMessage(context, state, alert, null, shareLocation: true),
                ),
                for (final reply in quickReplies) ...[
                  const SizedBox(width: 7),
                  _QuickChip(
                    label: reply,
                    icon: Icons.bolt_rounded,
                    onTap: () => _sendMessage(context, state, alert, reply, quickReply: true),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _messageController,
                  minLines: 1,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (value) => _sendMessage(context, state, alert, value),
                  style: appText(size: 13.5, weight: FontWeight.w500),
                  decoration: InputDecoration(
                    hintText: 'Message ${circle?.name ?? 'Circle'}…',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: AppColors.coral, width: 1.4),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _messageController,
                builder: (context, value, _) {
                  final enabled = value.text.trim().isNotEmpty;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: enabled ? () => _sendMessage(context, state, alert, value.text) : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: enabled ? AppColors.coralGradient : null,
                        color: enabled ? null : AppColors.surfaceHigh,
                        border: enabled ? null : Border.all(color: AppColors.border),
                        boxShadow: enabled
                            ? [BoxShadow(color: AppColors.coral.withOpacity(0.3), blurRadius: 14, offset: const Offset(0, 5))]
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        size: 21,
                        color: enabled ? Colors.white : AppColors.mutedDark,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _sendMessage(
    BuildContext context,
    AppState state,
    SosAlert alert,
    String? text, {
    bool quickReply = false,
    bool shareLocation = false,
  }) async {
    final isTextSend = !quickReply && !shareLocation;
    final result = await state.sendSosMessage(
      alert.id,
      text: text,
      quickReply: quickReply,
      shareLocation: shareLocation,
    );
    if (!mounted) return;
    if (!result.ok) {
      showAppSnack(
        context,
        result.message,
        icon: Icons.info_outline_rounded,
        color: AppColors.warning,
      );
      return;
    }
    if (isTextSend) _messageController.clear();
    _scrollToBottom();
  }

  // ---------------------------------------------------------------------------
  // Team tab
  // ---------------------------------------------------------------------------

  Widget _buildTeam(
    BuildContext context,
    AppState state,
    SosAlert alert,
    Circle? circle,
    bool own,
    bool active,
  ) {
    final user = state.user;
    final responders = _sortedResponders(alert);
    final pending = <CircleMember>[];
    if (circle != null &&
        alert.triggeredById != user.id) {
      // Only add the current user's pending row when they cannot respond.
    }
    if (circle != null) {
      for (final member in circle.members) {
        if (member.id == alert.triggeredById || member.id == user.id) continue;
        if (!member.role.canRespond) continue;
        if (alert.responderFor(member.id) == null) pending.add(member);
      }
      pending.sort((a, b) {
        if (a.isOnline != b.isOnline) return a.isOnline ? -1 : 1;
        return 0;
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active) ...[
          own
              ? _buildOwnControls(context, state, alert)
              : _ResponseCard(alert: alert, circle: circle),
          const SizedBox(height: 18),
        ],
        _SectionTitle(
          title: 'Responders',
          trailing: '${responders.length}',
        ),
        const SizedBox(height: 10),
        if (responders.isEmpty)
          _InfoNote(
            icon: Icons.groups_rounded,
            color: AppColors.muted,
            text: active
                ? 'No guardian has responded yet.'
                : 'No guardian responded to this alert.',
          )
        else
          for (final responder in responders)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ResponderTile(
                responder: responder,
                member: circle?.memberById(responder.memberId),
                isMe: responder.memberId == user.id,
              ),
            ),
        if (active && circle != null) ...[
          const SizedBox(height: 16),
          _SectionTitle(
            title: 'Not yet responded',
            trailing: '${pending.length}',
          ),
          const SizedBox(height: 10),
          if (pending.isEmpty)
            const _InfoNote(
              icon: Icons.verified_rounded,
              color: AppColors.safe,
              text: 'Every available Guardian has checked in.',
            )
          else
            for (final member in pending)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _PendingResponderRow(member: member),
              ),
        ],
        const SizedBox(height: 16),
        _InfoNote(
          icon: Icons.lock_outline_rounded,
          color: AppColors.mutedDark,
          text: active
              ? 'Responder updates are visible to everyone in ${circle?.name ?? 'this Circle'}.'
              : 'This response record is archived with the alert.',
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Menu & resolve
  // ---------------------------------------------------------------------------

  void _openMenu(BuildContext context, AppState state, SosAlert alert) {
    final user = state.user;
    final circle = state.circleById(alert.circleId);
    final own = alert.isOwn(user.id);
    final active = alert.isActive;

    showAppSheet<void>(
      context,
      builder: (sheetContext) {
        void run(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return AppSheet(
          title: 'Alert actions',
          subtitle: '${alert.triggeredByName} · ${circle?.name ?? 'Circle'}',
          child: Column(
            children: [
              if (active && own)
                _MenuAction(
                  icon: alert.silent ? Icons.volume_up_rounded : Icons.notifications_off_rounded,
                  color: AppColors.violet,
                  title: alert.silent ? 'Unmute alert sounds' : 'Mute alert sounds for this SOS',
                  subtitle: 'Guardians still receive every alert and chat message.',
                  onTap: () => run(() async {
                    final result = await state.toggleAlertSilent(alert.id);
                    if (!context.mounted) return; // ignore: use_build_context_synchronously
                    showAppSnack(context, result.message, icon: Icons.notifications_rounded, color: AppColors.violet);
                  }),
                ),
              if (active && own)
                _MenuAction(
                  icon: Icons.campaign_rounded,
                  color: AppColors.info,
                  title: 'Ask responders for an update',
                  subtitle: 'Sends a reminder to everyone in this alert.',
                  onTap: () => run(() async {
                    final result = await state.nudgeResponders(alert.id);
                    if (!context.mounted) return; // ignore: use_build_context_synchronously
                    showAppSnack(context, result.message, icon: Icons.campaign_rounded, color: AppColors.info);
                  }),
                ),
              _MenuAction(
                icon: Icons.copy_rounded,
                color: AppColors.info,
                title: 'Copy alert update',
                subtitle: 'Location, status and time to paste into any app.',
                onTap: () => run(() => _copyUpdate(context, state, alert)),
              ),
              if (circle != null)
                _MenuAction(
                  icon: Icons.diversity_3_rounded,
                  color: AppColors.violet,
                  title: 'Open ${circle.name}',
                  subtitle: 'Members, invite code and emergency routing.',
                  onTap: () => run(() => _openCircle(context, circle)),
                ),
              if (active && state.canResolveAlert(alert))
                _MenuAction(
                  icon: Icons.verified_user_rounded,
                  color: AppColors.coralBright,
                  title: own ? 'I\'m safe · End SOS' : 'Close SOS as Circle admin',
                  subtitle: 'Ends live emergency sharing and archives this chat.',
                  onTap: () => run(() => _confirmResolve(context, state, alert, own)),
                ),
              const SizedBox(height: 8),
              _InfoNote(
                icon: active ? Icons.lock_outline_rounded : Icons.archive_rounded,
                color: AppColors.mutedDark,
                text: active
                    ? 'Only the person who triggered the SOS or a Circle admin can end it.'
                    : 'This SOS is closed. The chat and responder history are archived.',
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmResolve(BuildContext context, AppState state, SosAlert alert, bool own) async {
    if (!alert.isActive) return;
    final ok = await showAppConfirm(
      context,
      title: own ? 'End your SOS?' : 'Close this SOS?',
      message: own
          ? 'Your Circle will be told you\'re safe. Live emergency sharing stops and this chat is archived.'
          : 'This tells the Circle the emergency is over. The chat becomes read-only and is archived.',
      confirmLabel: own ? 'I\'m safe' : 'Close SOS',
      icon: own ? Icons.verified_user_rounded : Icons.lock_rounded,
    );
    if (!ok) return;
    final result = await state.resolveAlert(alert.id);
    if (!mounted) return;
    showAppSnack(
      context,
      result.message,
      icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
      color: result.ok ? AppColors.safe : AppColors.warning,
    );
    if (result.ok && mounted && widget.alertId != null) {
      setState(() => _tab = 0);
    }
  }

  List<Responder> _sortedResponders(SosAlert alert) {
    int rank(ResponderStatus status) {
      switch (status) {
        case ResponderStatus.arrived:
          return 0;
        case ResponderStatus.onMyWay:
          return 1;
        case ResponderStatus.checkingIn:
          return 2;
        case ResponderStatus.unable:
          return 3;
      }
    }

    final list = List<Responder>.from(alert.responders);
    list.sort((a, b) {
      final r = rank(a.status).compareTo(rank(b.status));
      if (r != 0) return r;
      return a.etaMinutes.compareTo(b.etaMinutes);
    });
    return list;
  }
}

class _MapBundle {
  final List<MapPinData> pins;
  final List<MapLineData> lines;
  final List<MapAreaData> areas;

  const _MapBundle({required this.pins, required this.lines, required this.areas});
}

class _LiveBadge extends StatelessWidget {
  final SosAlert alert;
  final DateTime now;

  const _LiveBadge({required this.alert, required this.now});

  @override
  Widget build(BuildContext context) {
    final active = alert.isActive;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.bg.withOpacity(0.88),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: active ? AppColors.coral.withOpacity(0.45) : Colors.white.withOpacity(0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: active ? AppColors.coralBright : AppColors.muted,
              shape: BoxShape.circle,
              boxShadow: active
                  ? [BoxShadow(color: AppColors.coral.withOpacity(0.85), blurRadius: 7)]
                  : null,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            active
                ? 'LIVE · ${formatElapsed(alert.startedAt, now)}'
                : 'ARCHIVED · ${formatTimer((alert.endedAt ?? now).difference(alert.startedAt))}',
            style: appText(
              size: 10.5,
              weight: FontWeight.w800,
              color: active ? AppColors.coralBright : AppColors.textSoft,
              letterSpacing: 0.4,
            ),
          ),
          if (alert.silent) ...[
            const SizedBox(width: 7),
            const Icon(Icons.visibility_off_rounded, size: 12, color: AppColors.violet),
            const SizedBox(width: 3),
            Text(
              'SILENT',
              style: appText(size: 9, weight: FontWeight.w800, color: AppColors.violet, letterSpacing: 0.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricStrip extends StatelessWidget {
  final SosAlert alert;
  final Circle? circle;
  final bool own;
  final bool active;

  const _MetricStrip({required this.alert, required this.circle, required this.own, required this.active});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    String aValue;
    String aLabel;
    String bValue;
    String bLabel;
    String cValue;
    String cLabel;

    if (active) {
      if (own) {
        final responding = alert.responders.where((r) => r.status != ResponderStatus.unable).toList();
        final etas = responding
            .where((r) => r.status == ResponderStatus.onMyWay || r.status == ResponderStatus.checkingIn)
            .map((r) => r.etaMinutes)
            .toList();
        etas.sort();
        bValue = etas.isEmpty ? '—' : '${etas.first} min';
        bLabel = 'Nearest ETA';
        aValue = '${responding.length}';
        aLabel = responding.length == 1 ? 'Guardian responding' : 'Guardians responding';
        cValue = '±${alert.accuracyM.round()} m';
        cLabel = 'GPS accuracy';
      } else {
        final km = distanceKm(user.point, alert.point);
        final myStatus = alert.responderFor(user.id);
        if (myStatus != null && myStatus.status == ResponderStatus.arrived) {
          bValue = 'On scene';
        } else if (myStatus != null) {
          bValue = myStatus.status == ResponderStatus.unable ? '—' : '${myStatus.etaMinutes} min';
        } else {
          bValue = '${etaMinutes(km)} min';
        }
        bLabel = 'Your ETA';
        aValue = formatDistanceKm(km);
        aLabel = 'Your distance';
        cValue = '${alert.responders.where((r) => r.status != ResponderStatus.unable).length}';
        cLabel = 'Responding';
      }
    } else {
      final ended = alert.endedAt ?? alert.startedAt;
      aValue = formatTimer(ended.difference(alert.startedAt));
      aLabel = 'Duration';
      bValue = '${alert.responders.length}';
      bLabel = 'Responders';
      cValue = '${circle?.members.length ?? 0}';
      cLabel = 'Circle members';
    }

    return Row(
      children: [
        Expanded(child: _MetricTile(value: aValue, label: aLabel)),
        const SizedBox(width: 8),
        Expanded(child: _MetricTile(value: bValue, label: bLabel)),
        const SizedBox(width: 8),
        Expanded(child: _MetricTile(value: cValue, label: cLabel)),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String value;
  final String label;

  const _MetricTile({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: appText(size: 16, weight: FontWeight.w800, letterSpacing: -0.3)),
          ),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: appText(size: 9.8, color: AppColors.muted)),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final SosAlert alert;
  final Circle? circle;
  final bool own;

  const _SummaryCard({required this.alert, required this.circle, required this.own});

  @override
  Widget build(BuildContext context) {
    final victim = circle?.memberById(alert.triggeredById);
    final active = alert.isActive;
    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(
                name: alert.triggeredByName,
                colorValue: victim?.colorValue ?? 0xFFFF6B7D,
                size: 46,
                ringColor: active ? AppColors.coral : AppColors.surface,
                ringWidth: 2,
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
                            alert.triggeredByName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: appText(size: 16, weight: FontWeight.w800),
                          ),
                        ),
                        if (own) ...[
                          const SizedBox(width: 6),
                          const Pill(label: 'YOU', color: AppColors.coral, fontSize: 8.5, padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Triggered ${formatClock(alert.startedAt)} · ${circle?.name ?? 'Circle'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: appText(size: 11.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Pill(
                label: active ? 'ACTIVE' : 'ARCHIVED',
                icon: active ? Icons.sensors_rounded : Icons.archive_rounded,
                color: active ? AppColors.coralBright : AppColors.muted,
                fontSize: 9,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '"${alert.message}"',
            style: appText(size: 14, weight: FontWeight.w600, color: AppColors.text, height: 1.48),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.place_rounded, size: 15, color: AppColors.coralBright),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${alert.liveLabel ?? alert.label} · ±${alert.accuracyM.round()} m accuracy',
                  style: appText(size: 11.5, color: AppColors.muted, height: 1.4),
                ),
              ),
              if (victim != null) ...[
                const SizedBox(width: 8),
                const Icon(Icons.battery_charging_full_rounded, size: 14, color: AppColors.muted),
                const SizedBox(width: 3),
                Text('${victim.battery}%', style: appText(size: 11, color: AppColors.muted, weight: FontWeight.w600)),
              ],
            ],
          ),
          if (alert.kind != SosKind.manual || alert.silent) ...[
            const SizedBox(height: 11),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (alert.kind == SosKind.journey)
                  const Pill(label: 'Journey auto-SOS', icon: Icons.route_rounded, color: AppColors.violet, fontSize: 10),
                if (alert.kind == SosKind.drill)
                  const Pill(label: 'Simulation drill · sample data', icon: Icons.science_rounded, color: AppColors.info, fontSize: 10),
                if (alert.silent)
                  const Pill(label: 'Silent SOS · no sound or vibration', icon: Icons.visibility_off_rounded, color: AppColors.violet, fontSize: 10),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ResponseCard extends StatelessWidget {
  final SosAlert alert;
  final Circle? circle;

  const _ResponseCard({required this.alert, required this.circle});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final myStatus = alert.responderFor(user.id);
    final color = myStatus != null ? responderColor(myStatus.status) : AppColors.coral;

    Widget body;
    if (!user.role.canRespond) {
      body = Text(
        'You\'re in this Circle as a ${user.role.label}. You can follow the map, call ${firstNameOf(alert.triggeredByName)} and send support in chat.',
        style: appText(size: 12, color: AppColors.muted, height: 1.45),
      );
    } else if (!user.onWatch) {
      body = Row(
        children: [
          Expanded(
            child: Text(
              'You\'re off duty. Go on watch to share a response status with ${firstNameOf(alert.triggeredByName)}.',
              style: appText(size: 12, color: AppColors.muted, height: 1.4),
            ),
          ),
          const SizedBox(width: 8),
          GradientButton(
            label: 'Go on watch',
            icon: Icons.shield_rounded,
            expand: false,
            height: 38,
            fontSize: 11.5,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            onPressed: () => state.setOnWatch(true),
          ),
        ],
      );
    } else {
      body = LayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.maxWidth - 8) / 2;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final status in ResponderStatus.values)
                _ResponseOption(
                  width: width,
                  status: status,
                  selected: myStatus?.status == status,
                  onTap: () async {
                    final result = await state.setMyResponderStatus(alert.id, status);
                    if (!context.mounted) return; // ignore: use_build_context_synchronously
                    showAppSnack(
                      context,
                      result.message,
                      icon: result.ok ? responderIcon(status) : Icons.info_outline_rounded,
                      color: result.ok ? responderColor(status) : AppColors.warning,
                    );
                  },
                ),
            ],
          );
        },
      );
    }

    return AppCard(
      padding: const EdgeInsets.all(15),
      radius: 22,
      gradient: myStatus == null
          ? null
          : LinearGradient(
              colors: [color.withOpacity(0.13), AppColors.surface],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
      borderColor: myStatus == null ? AppColors.border : color.withOpacity(0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: myStatus != null ? responderIcon(myStatus.status) : Icons.directions_run_rounded,
                color: color,
                size: 38,
                iconSize: 19,
                radius: 12,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      myStatus == null ? 'Your response' : 'You: ${myStatus.status.label}',
                      style: appText(size: 14.5, weight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      myStatus == null
                          ? 'Let ${firstNameOf(alert.triggeredByName)} and the Circle know you\'re coming.'
                          : myStatus.status == ResponderStatus.arrived
                              ? 'You\'re marked as on scene. ${firstNameOf(alert.triggeredByName)} can see you.'
                              : myStatus.status == ResponderStatus.unable
                                  ? 'The Circle can see you can\'t respond right now.'
                                  : '${firstNameOf(alert.triggeredByName)} can see your ETA on the map.',
                      style: appText(size: 11.5, color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          body,
        ],
      ),
    );
  }
}

class _ResponseOption extends StatelessWidget {
  final double width;
  final ResponderStatus status;
  final bool selected;
  final VoidCallback onTap;

  const _ResponseOption({
    required this.width,
    required this.status,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = responderColor(status);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: width,
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.2) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? color : AppColors.border, width: selected ? 1.4 : 1),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.check_circle_rounded : responderIcon(status),
              size: 16,
              color: selected ? color : AppColors.muted,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                status == ResponderStatus.unable ? 'Can\'t respond' : status.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: appText(
                  size: 11.5,
                  weight: FontWeight.w700,
                  color: selected ? color : AppColors.textSoft,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolsRow extends StatelessWidget {
  final String callLabel;
  final IconData callIcon;
  final Color callColor;
  final VoidCallback onCall;
  final VoidCallback onCopy;
  final VoidCallback onCircle;

  const _ToolsRow({
    required this.callLabel,
    required this.callIcon,
    required this.callColor,
    required this.onCall,
    required this.onCopy,
    required this.onCircle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ToolButton(icon: callIcon, color: callColor, label: callLabel, onTap: onCall),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _ToolButton(
            icon: Icons.copy_rounded,
            color: AppColors.info,
            label: 'Copy update',
            onTap: onCopy,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _ToolButton(
            icon: Icons.diversity_3_rounded,
            color: AppColors.violet,
            label: 'Open Circle',
            onTap: onCircle,
          ),
        ),
      ],
    );
  }
}

class _ToolButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _ToolButton({required this.icon, required this.color, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      radius: 19,
      child: Column(
        children: [
          IconBadge(icon: icon, color: color, size: 37, iconSize: 18, radius: 12),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: appText(size: 11, weight: FontWeight.w700, color: AppColors.textSoft),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String? trailing;

  const _SectionTitle({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(title, style: appText(size: 15.5, weight: FontWeight.w800, letterSpacing: -0.2)),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Pill(label: trailing!, color: AppColors.muted, fontSize: 9.5, padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3)),
        ],
      ],
    );
  }
}

class _ResponderTile extends StatelessWidget {
  final Responder responder;
  final CircleMember? member;
  final bool isMe;

  const _ResponderTile({required this.responder, this.member, this.isMe = false});

  @override
  Widget build(BuildContext context) {
    final color = responderColor(responder.status);
    final subtitle = responder.status == ResponderStatus.unable
        ? (responder.note ?? 'Not able to respond right now.')
        : responder.status == ResponderStatus.arrived
            ? 'On scene now'
            : responder.status == ResponderStatus.checkingIn
                ? 'About ${responder.etaMinutes} min away · ${formatDistanceKm(responder.distanceKm)}'
                : 'ETA ${responder.etaMinutes} min · ${formatDistanceKm(responder.distanceKm)} away';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      radius: 19,
      child: Row(
        children: [
          Avatar(
            name: responder.name,
            colorValue: member?.colorValue ?? 0xFFA88BFF,
            size: 40,
            online: member?.isOnline,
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
                        responder.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(size: 13, weight: FontWeight.w800),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      const Pill(label: 'YOU', color: AppColors.coral, fontSize: 8, padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2)),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 10.8, color: AppColors.muted, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pill(
            label: responder.status.shortLabel,
            icon: responderIcon(responder.status),
            color: color,
            fontSize: 9.5,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          ),
        ],
      ),
    );
  }
}

class _PendingResponderRow extends StatelessWidget {
  final CircleMember member;

  const _PendingResponderRow({required this.member});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      radius: 18,
      child: Row(
        children: [
          Avatar(
            name: member.name,
            colorValue: member.colorValue,
            size: 36,
            online: member.isOnline,
            ringColor: AppColors.surface,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 12.5, weight: FontWeight.w700),
                ),
                const SizedBox(height: 1),
                Text(
                  '${member.relationship} · ${member.role.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 10.5, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Pill(
            label: member.isOnline ? 'Notified' : 'Offline',
            icon: member.isOnline ? Icons.notifications_none_rounded : Icons.cloud_off_rounded,
            color: member.isOnline ? AppColors.warning : AppColors.muted,
            fontSize: 9.5,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          ),
        ],
      ),
    );
  }
}

class _ChatPreview extends StatelessWidget {
  final SosAlert alert;
  final VoidCallback onTap;

  const _ChatPreview({required this.alert, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final last = alert.messages.last;
    final sender = last.isSystem ? 'SisterSOS' : firstNameOf(last.senderName);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      radius: 19,
      child: Row(
        children: [
          const IconBadge(icon: Icons.chat_bubble_rounded, color: AppColors.info, size: 38, iconSize: 18, radius: 12),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.isActive ? 'Emergency chat · live' : 'Emergency chat · archived',
                  style: appText(size: 12.5, weight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  '$sender: ${last.text}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 11.2, color: AppColors.muted, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
        ],
      ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _InfoNote({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 9),
          Expanded(child: Text(text, style: appText(size: 11.5, color: AppColors.textSoft, height: 1.42))),
        ],
      ),
    );
  }
}

class _ChatThread extends StatelessWidget {
  final SosAlert alert;
  final String currentUserId;

  const _ChatThread({required this.alert, required this.currentUserId});

  @override
  Widget build(BuildContext context) {
    if (alert.messages.isEmpty) {
      return const _InfoNote(
        icon: Icons.chat_bubble_outline_rounded,
        color: AppColors.muted,
        text: 'No messages yet.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final message in alert.messages) _bubble(context, message),
      ],
    );
  }

  Widget _bubble(BuildContext context, SosMessage message) {
    if (message.isSystem) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.045),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: Colors.white.withOpacity(0.05)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.auto_awesome_rounded, size: 11, color: AppColors.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    message.text,
                    textAlign: TextAlign.center,
                    style: appText(size: 10.8, color: AppColors.muted, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final mine = message.senderId == currentUserId;
    final time = formatClock(message.sentAt);
    if (mine) {
      return Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8, left: 42),
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 292),
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFB83752), Color(0xFF8F2B46)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(17),
                topRight: Radius.circular(17),
                bottomLeft: Radius.circular(17),
                bottomRight: Radius.circular(5),
              ),
              border: Border.all(color: AppColors.coral.withOpacity(0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.isLocation)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.location_on_rounded, size: 13, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(
                        'Live location',
                        style: appText(size: 10.5, weight: FontWeight.w800, color: Colors.white),
                      ),
                    ],
                  ),
                if (message.isLocation) const SizedBox(height: 3),
                Text(
                  message.text,
                  style: appText(size: 13, weight: FontWeight.w500, color: Colors.white, height: 1.42),
                ),
                if (message.isLocation && message.locationLabel != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    message.locationLabel!,
                    style: appText(size: 10.5, color: Colors.white.withOpacity(0.8), height: 1.3),
                  ),
                ],
                const SizedBox(height: 3),
                Align(
                  alignment: Alignment.bottomRight,
                  child: Text(
                    time,
                    style: appText(size: 9, weight: FontWeight.w600, color: Colors.white.withOpacity(0.7)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8, right: 28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(
            name: message.senderName,
            colorValue: alert.triggeredById == message.senderId ? 0xFFB79CFF : 0xFF6DB9FF,
            size: 28,
            ringColor: AppColors.surface,
            ringWidth: 1.5,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        message.senderName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(size: 10.8, weight: FontWeight.w800, color: AppColors.textSoft),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(time, style: appText(size: 9.2, color: AppColors.mutedDark)),
                  ],
                ),
                const SizedBox(height: 3),
                Container(
                  constraints: const BoxConstraints(maxWidth: 272),
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(5),
                      topRight: Radius.circular(17),
                      bottomLeft: Radius.circular(17),
                      bottomRight: Radius.circular(17),
                    ),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (message.isLocation)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.location_on_rounded, size: 13, color: AppColors.info),
                            const SizedBox(width: 4),
                            Text(
                              'Shared location',
                              style: appText(size: 10.5, weight: FontWeight.w800, color: AppColors.info),
                            ),
                          ],
                        ),
                      if (message.isLocation) const SizedBox(height: 3),
                      Text(
                        message.text,
                        style: appText(size: 13, weight: FontWeight.w500, color: AppColors.text, height: 1.42),
                      ),
                      if (message.isLocation && message.locationLabel != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          message.locationLabel!,
                          style: appText(size: 10.5, color: AppColors.muted, height: 1.3),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _QuickChip({required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.coral.withOpacity(0.1),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppColors.coral.withOpacity(0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AppColors.coralBright),
            const SizedBox(width: 5),
            Text(label, style: appText(size: 11.5, weight: FontWeight.w700, color: AppColors.coralBright)),
          ],
        ),
      ),
    );
  }
}

class _MenuAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuAction({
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
