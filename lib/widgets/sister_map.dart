import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../core/theme.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';

enum MapPinKind { user, guardian, sister, victim, destination, start, member }

class MapPinData {
  final String id;
  final GeoPoint point;
  final String label;
  final MapPinKind kind;
  final String? name;
  final int? colorValue;
  final bool? online;
  final bool pulse;
  final bool showLabel;
  final IconData? icon;

  const MapPinData({
    required this.id,
    required this.point,
    required this.label,
    required this.kind,
    this.name,
    this.colorValue,
    this.online,
    this.pulse = false,
    this.showLabel = true,
    this.icon,
  });
}

class MapLineData {
  final List<GeoPoint> points;
  final Color color;
  final double width;

  const MapLineData({required this.points, required this.color, this.width = 4});
}

class MapAreaData {
  final GeoPoint point;
  final double radiusMeters;
  final Color color;

  const MapAreaData({required this.point, required this.radiusMeters, required this.color});
}

class SisterMap extends StatefulWidget {
  final List<MapPinData> pins;
  final List<MapLineData> lines;
  final List<MapAreaData> areas;
  final GeoPoint initialCenter;
  final double initialZoom;
  final bool autoFit;
  final String? fitKey;
  final EdgeInsets fitPadding;
  final BorderRadius borderRadius;
  final bool showRecenter;
  final bool showAttribution;
  final bool interactive;
  final ValueChanged<MapPinData>? onPinTap;

  const SisterMap({
    Key? key,
    this.pins = const [],
    this.lines = const [],
    this.areas = const [],
    this.initialCenter = kSohoPoint,
    this.initialZoom = 13.2,
    this.autoFit = true,
    this.fitKey,
    this.fitPadding = const EdgeInsets.fromLTRB(46, 62, 46, 66),
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.showRecenter = true,
    this.showAttribution = true,
    this.interactive = true,
    this.onPinTap,
  }) : super(key: key);

  @override
  State<SisterMap> createState() => _SisterMapState();
}

class _SisterMapState extends State<SisterMap> {
  final MapController _controller = MapController();
  bool _ready = false;

  @override
  void didUpdateWidget(covariant SisterMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fitKey != oldWidget.fitKey) {
      _scheduleFit();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  ll.LatLng _toLatLng(GeoPoint point) => ll.LatLng(point.lat, point.lng);

  List<GeoPoint> _allPoints() {
    final points = <GeoPoint>[];
    for (final pin in widget.pins) {
      if (pin.kind == MapPinKind.destination) continue;
      points.add(pin.point);
    }
    for (final line in widget.lines) {
      points.addAll(line.points);
    }
    if (points.isEmpty) points.add(widget.initialCenter);
    return points;
  }

  void _scheduleFit() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _ready) _fit();
    });
  }

  void _fit() {
    final points = _allPoints();
    if (points.isEmpty) return;
    if (points.length == 1) {
      _controller.move(_toLatLng(points.first), widget.initialZoom < 14 ? 14 : widget.initialZoom);
      return;
    }
    final bounds = LatLngBounds.fromPoints(points.map(_toLatLng).toList());
    _controller.fitBounds(
      bounds,
      options: FitBoundsOptions(padding: widget.fitPadding, maxZoom: 15.6),
    );
  }

  List<Polyline> _buildPolylines() {
    final result = <Polyline>[];
    for (final line in widget.lines) {
      if (line.points.length < 2) continue;
      final points = line.points.map(_toLatLng).toList();
      // Draw an explicit dark casing under each line. flutter_map's built-in
      // borderColor uses a cut-out paint that hides the line fill on device.
      result.add(
        Polyline(
          points: points,
          color: const Color(0x99100B18),
          strokeWidth: line.width + 3.5,
          borderColor: null,
          borderStrokeWidth: 0,
        ),
      );
      result.add(
        Polyline(
          points: points,
          color: line.color,
          strokeWidth: line.width,
          borderColor: null,
          borderStrokeWidth: 0,
        ),
      );
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final flags = widget.interactive
        ? InteractiveFlag.all & ~InteractiveFlag.rotate
        : InteractiveFlag.none;
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Stack(
        children: [
          const Positioned.fill(child: ColoredBox(color: Color(0xFF131019))),
          Positioned.fill(
            child: FlutterMap(
              mapController: _controller,
              options: MapOptions(
                center: _toLatLng(widget.initialCenter),
                zoom: widget.initialZoom,
                minZoom: 9.5,
                maxZoom: 18,
                interactiveFlags: flags,
                onMapReady: () {
                  _ready = true;
                  if (widget.autoFit) _scheduleFit();
                },
              ),
              children: [
                ColorFiltered(
                  // Turns standard OpenStreetMap tiles into a dark map that fits
                  // the SisterSOS palette (invert, rotate hue, lift shadows).
                  colorFilter: const ColorFilter.matrix(_darkMapMatrix),
                  child: TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.sistersos.sistersos',
                    // Transparent so unloading tiles show the dark map card, not
                    // a light flash (the filter below also transforms the color).
                    backgroundColor: Colors.transparent,
                    maxZoom: 19,
                  ),
                ),
                if (widget.areas.isNotEmpty)
                  CircleLayer(
                    circles: widget.areas
                        .map(
                          (area) => CircleMarker(
                            point: _toLatLng(area.point),
                            radius: area.radiusMeters,
                            useRadiusInMeter: true,
                            color: area.color.withOpacity(0.16),
                            borderColor: area.color.withOpacity(0.4),
                            borderStrokeWidth: 1.2,
                          ),
                        )
                        .toList(),
                  ),
                if (widget.lines.isNotEmpty)
                  PolylineLayer(
                    saveLayers: true,
                    polylines: _buildPolylines(),
                  ),
                MarkerLayer(
                  markers: widget.pins.map((pin) {
                    return Marker(
                      key: ValueKey<String>('marker-${pin.id}'),
                      point: _toLatLng(pin.point),
                      width: 156,
                      height: 94,
                      anchorPos: AnchorPos.exactly(Anchor(78, 28)),
                      builder: (context) => _MapPinWidget(
                        pin: pin,
                        onTap: widget.onPinTap == null ? null : () => widget.onPinTap!(pin),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          if (widget.showRecenter)
            Positioned(
              top: 12,
              right: 12,
              child: Material(
                color: AppColors.bg.withOpacity(0.82),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                  side: BorderSide(color: Colors.white.withOpacity(0.12)),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    if (_ready) _fit();
                  },
                  child: const SizedBox(
                    width: 38,
                    height: 38,
                    child: Icon(Icons.center_focus_strong_rounded, size: 19, color: AppColors.text),
                  ),
                ),
              ),
            ),
          if (widget.showAttribution)
            Positioned(
              left: 10,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.bg.withOpacity(0.62),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '© OpenStreetMap contributors',
                  style: appText(size: 8.5, weight: FontWeight.w500, color: Colors.white70, height: 1.2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const List<double> _darkMapMatrix = <double>[
  0.5874, -1.4635, -0.1474, 0.0, 313.6470,
  -0.4562, -0.4605, -0.1542, 0.0, 323.3050,
  -0.5171, -1.7357, 1.0390, 0.0, 374.2790,
  0.0, 0.0, 0.0, 1.0, 0.0,
];

class _MapPinWidget extends StatelessWidget {
  final MapPinData pin;
  final VoidCallback? onTap;

  const _MapPinWidget({required this.pin, this.onTap});

  @override
  Widget build(BuildContext context) {
    Widget marker;
    if (pin.kind == MapPinKind.destination) {
      marker = Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppColors.violetDeep,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(color: AppColors.violetDeep.withOpacity(0.5), blurRadius: 14),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(pin.icon ?? Icons.flag_rounded, size: 17, color: Colors.white),
      );
    } else if (pin.kind == MapPinKind.start) {
      marker = Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: AppColors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
        ),
      );
    } else {
      final color = pin.kind == MapPinKind.victim || pin.kind == MapPinKind.user
          ? AppColors.coral
          : (pin.colorValue != null ? Color(pin.colorValue!) : AppColors.violet);
      final avatar = Avatar(
        name: pin.name ?? pin.label,
        colorValue: pin.colorValue ?? color.value,
        size: pin.kind == MapPinKind.victim ? 44 : 40,
        online: pin.kind == MapPinKind.victim ? null : pin.online,
        ringColor: pin.kind == MapPinKind.user ? Colors.white : AppColors.bg,
        ringWidth: 2.4,
      );
      marker = pin.pulse
          ? _PulseWrap(color: color, size: 48, child: avatar)
          : Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 10, offset: const Offset(0, 4)),
                ],
              ),
              child: avatar,
            );
    }

    final labelText = pin.label;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: 56, child: Center(child: marker)),
          if (pin.showLabel)
            Container(
              constraints: const BoxConstraints(maxWidth: 148),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: pin.kind == MapPinKind.victim
                    ? const Color(0xFF3B111B).withOpacity(0.96)
                    : AppColors.bg.withOpacity(0.86),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: pin.kind == MapPinKind.victim
                      ? AppColors.coral.withOpacity(0.65)
                      : Colors.white.withOpacity(0.14),
                ),
              ),
              child: Text(
                labelText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: appText(
                  size: 9.8,
                  weight: FontWeight.w700,
                  color: pin.kind == MapPinKind.victim ? AppColors.coralBright : AppColors.text,
                  height: 1.2,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PulseWrap extends StatefulWidget {
  final Color color;
  final double size;
  final Widget child;

  const _PulseWrap({required this.color, required this.size, required this.child});

  @override
  State<_PulseWrap> createState() => _PulseWrapState();
}

class _PulseWrapState extends State<_PulseWrap> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2100))
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size + 40,
      height: widget.size + 40,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              for (final phase in [0.0, 0.5])
                _ring((_controller.value + phase) % 1.0),
              child!,
            ],
          );
        },
        child: widget.child,
      ),
    );
  }

  Widget _ring(double progress) {
    final diameter = widget.size + progress * 40;
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: widget.color.withOpacity((1 - progress) * 0.22),
        border: Border.all(
          color: widget.color.withOpacity((1 - progress) * 0.7),
          width: 1.6,
        ),
      ),
    );
  }
}
