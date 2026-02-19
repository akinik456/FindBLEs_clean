import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'findbles_bridge.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FindBLEsApp());
}

class FindBLEsApp extends StatelessWidget {
  const FindBLEsApp({super.key});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF8B5CF6); // Neon violet

    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FindBLEs',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: scheme.surface,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
      ),
      home: const ScannerPage(accent: accent),
    );
  }
}

class ScannerPage extends StatefulWidget {
  final Color accent;
  const ScannerPage({super.key, required this.accent});

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> with SingleTickerProviderStateMixin {
  bool _isScanning = false;

  // Latest background results by id
  final Map<String, _BgDevice> _latest = {};

  // Smoothed RSSI (EWMA) by id
  final Map<String, double> _rssiSmooth = {};
  static const double _alphaList = 0.25; // 0.15 more stable, 0.35 faster

  StreamSubscription<Map<dynamic, dynamic>>? _bgSub;

  late final AnimationController _radarCtrl;

  // UI throttle
  DateTime _lastUiUpdate = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();

    _radarCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

    _bgSub = FindBlesBridge.events().listen((e) {
  final type = e['type'];

  if (type == 'scanState') {
    final state = e['state'];
    if (!mounted) return;
    setState(() => _isScanning = (state == 'running'));
    return;
  }

  if (type == 'deviceSeen') {
    final id = (e['id'] ?? 'unknown').toString();
    final name = (e['name'] as String?)?.trim();
    final rssi = (e['rssi'] is int) ? (e['rssi'] as int) : int.tryParse('${e['rssi']}') ?? -999;
    final ts = (e['ts'] is int) ? (e['ts'] as int) : int.tryParse('${e['ts']}') ?? DateTime.now().millisecondsSinceEpoch;

    _latest[id] = _BgDevice(
      id: id,
      name: (name == null || name.isEmpty) ? null : name,
      rssi: rssi,
      tsMs: ts,
    );

    final prev = _rssiSmooth[id];
    final cur = rssi.toDouble();
    _rssiSmooth[id] = (prev == null) ? cur : (prev + _alphaList * (cur - prev));

    final now = DateTime.now();
    if (now.difference(_lastUiUpdate).inMilliseconds >= 50) {
      _lastUiUpdate = now;
      if (mounted) setState(() {});
    }
  }
});    
  }

  @override
  void dispose() {
    _bgSub?.cancel();
    _radarCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleScan() async {
  if (_isScanning) {
    await FindBlesBridge.stop();
    return;
  }

  _latest.clear();
  _rssiSmooth.clear();
  setState(() {});

  await FindBlesBridge.start();
}

  List<_BgDevice> get _sortedResults {
  final list = _latest.values.toList();
  list.sort((a, b) => b.rssi.compareTo(a.rssi)); // stronger first
  return list;
}

  @override
  Widget build(BuildContext context) {
    final results = _sortedResults;

    return Scaffold(
      appBar: AppBar(
        title: const Text('FindBLEs'),
        centerTitle: true,
        actions: [
  IconButton(
    tooltip: _isScanning ? 'Background ON (tap to stop)' : 'Background OFF (tap to start)',
    onPressed: _toggleScan,
    icon: Icon(_isScanning ? Icons.shield_rounded : Icons.shield_outlined),
  ),
  IconButton(
    tooltip: 'Clear',
    onPressed: () => setState(() {
      _latest.clear();
      _rssiSmooth.clear();
    }),
    icon: const Icon(Icons.layers_clear_rounded),
  ),
],
      ),
      body: Stack(
        children: [
          const _Background(),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _radarCtrl,
                builder: (_, __) => _RadarBackdrop(
                  t: _radarCtrl.value,
                  enabled: _isScanning,
                  accent: widget.accent,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _TopGlassPanel(
                    accent: widget.accent,
                    isScanning: _isScanning,
                    deviceCount: results.length,
                    onScanPressed: _toggleScan,
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: results.isEmpty
                      ? _EmptyState(isScanning: _isScanning)
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: results.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final r = results[i];
                            final id = r.id;

                            final name = (r.name ?? '').trim().isEmpty ? 'Unknown device' : r.name!.trim();

                            final sm = _rssiSmooth[id];
                            final shownRssi = (sm ?? r.rssi.toDouble()).round();

                            return _GlassDeviceCard(
                              accent: widget.accent,
                              name: name,
                              id: id,
                              rssi: shownRssi,
                              onTap: () => _openDeviceSheet(context, r),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

    void _openDeviceSheet(BuildContext context, _BgDevice r) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DeviceSheet(
        accent: widget.accent,
        initial: r,
        eventsStream: FindBlesBridge.events(),
        targetId: r.id,
      ),
    );
  }
}


class _BgDevice {
  final String id;
  final String? name;
  final int rssi;
  final int tsMs;

  const _BgDevice({
    required this.id,
    required this.name,
    required this.rssi,
    required this.tsMs,
  });
}

class _Background extends StatelessWidget {
  const _Background();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-0.2, -0.7),
          radius: 1.2,
          colors: [
            Color(0xFF140A2E),
            Color(0xFF0B1020),
            Color(0xFF061826),
          ],
        ),
      ),
    );
  }
}

class _RadarBackdrop extends StatelessWidget {
  final double t;
  final bool enabled;
  final Color accent;

  const _RadarBackdrop({required this.t, required this.enabled, required this.accent});

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();
    return CustomPaint(painter: _RadarPainter(t: t, glow: accent));
  }
}

class _RadarPainter extends CustomPainter {
  final double t;
  final Color glow;

  _RadarPainter({required this.t, required this.glow});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.30);
    final radius = math.min(size.width, size.height) * 0.55;

    final bg = Paint()
      ..shader = RadialGradient(
        colors: [glow.withOpacity(0.10), Colors.transparent],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, bg);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = glow.withOpacity(0.12);
    for (int i = 1; i <= 4; i++) {
      canvas.drawCircle(center, radius * (i / 4.0), ringPaint);
    }

    final sweepAngle = (math.pi / 5);
    final angle = (t * math.pi * 2);

    final rect = Rect.fromCircle(center: center, radius: radius);
    final path = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(rect, angle, sweepAngle, false)
      ..close();

    final sweep = Paint()
      ..shader = SweepGradient(
        startAngle: angle,
        endAngle: angle + sweepAngle,
        colors: [
          glow.withOpacity(0.0),
          glow.withOpacity(0.20),
          glow.withOpacity(0.0),
        ],
      ).createShader(rect);
    canvas.drawPath(path, sweep);

    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = glow.withOpacity(0.45);

    final p2 = center + Offset(math.cos(angle + sweepAngle) * radius, math.sin(angle + sweepAngle) * radius);
    canvas.drawLine(center, p2, edge);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) => oldDelegate.t != t || oldDelegate.glow != glow;
}

class _TopGlassPanel extends StatelessWidget {
  final Color accent;
  final bool isScanning;
  final int deviceCount;
  final VoidCallback onScanPressed;

  const _TopGlassPanel({
    required this.accent,
    required this.isScanning,
    required this.deviceCount,
    required this.onScanPressed,
  });

  @override
  Widget build(BuildContext context) {
    return _Glass(
      borderGlow: accent.withOpacity(0.30),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isScanning ? 'Scanning…' : 'Ready',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 0.2),
                ),
                const SizedBox(height: 4),
                Text(
                  '$deviceCount device${deviceCount == 1 ? '' : 's'} found',
                  style: TextStyle(color: Colors.white.withOpacity(0.72)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _GlowButton(
            label: isScanning ? 'Stop' : 'Scan',
            icon: isScanning ? Icons.stop_rounded : Icons.radar_rounded,
            accent: accent,
            onPressed: onScanPressed,
          ),
        ],
      ),
    );
  }
}

class _GlowButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color accent;
  final VoidCallback onPressed;

  const _GlowButton({
    required this.label,
    required this.icon,
    required this.accent,
    required this.onPressed,
  });

  @override
  State<_GlowButton> createState() => _GlowButtonState();
}

class _GlowButtonState extends State<_GlowButton> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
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
      builder: (_, __) {
        final s = 0.6 + 0.4 * math.sin(_ctrl.value * math.pi * 2);
        final glow = widget.accent.withOpacity(0.25 + 0.25 * s);

        return InkWell(
          onTap: widget.onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  widget.accent.withOpacity(0.95),
                  widget.accent.withOpacity(0.55),
                  const Color(0xFF111827).withOpacity(0.55),
                ],
              ),
              boxShadow: [
                BoxShadow(color: glow, blurRadius: 26, spreadRadius: 1, offset: const Offset(0, 10)),
              ],
              border: Border.all(color: widget.accent.withOpacity(0.35)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Text(widget.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GlassDeviceCard extends StatelessWidget {
  final Color accent;
  final String name;
  final String id;
  final int rssi;
  final VoidCallback onTap;

  const _GlassDeviceCard({
    required this.accent,
    required this.name,
    required this.id,
    required this.rssi,
    required this.onTap,
  });

  double _strength01(int rssi) {
    final v = (rssi + 100) / 65.0;
    return v.clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final s = _strength01(rssi);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: _Glass(
        borderGlow: accent.withOpacity(0.22),
        child: Row(
          children: [
            _MiniGauge(value: s, accent: accent, label: '$rssi'),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    id,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withOpacity(0.70)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, color: Colors.white.withOpacity(0.7)),
          ],
        ),
      ),
    );
  }
}

class _MiniGauge extends StatelessWidget {
  final double value;
  final Color accent;
  final String label;

  const _MiniGauge({required this.value, required this.accent, required this.label});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 62,
      height: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 46,
              backgroundColor: Colors.white.withOpacity(0.06),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent.withOpacity(0.30)),
            ),
          ),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  final Widget child;
  final Color borderGlow;

  const _Glass({required this.child, required this.borderGlow});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
            boxShadow: [
              BoxShadow(color: borderGlow, blurRadius: 22, spreadRadius: 0, offset: const Offset(0, 10)),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool isScanning;
  const _EmptyState({required this.isScanning});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bluetooth_searching_rounded, size: 60, color: Colors.white.withOpacity(0.85)),
            const SizedBox(height: 12),
            Text(
              isScanning ? 'Looking for nearby devices…' : 'No devices yet',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Put the target device into pairing mode for best visibility.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withOpacity(0.72)),
            ),
          ],
        ),
      ),
    );
  }
}

// ===== Device sheet with smoothing + trend + system beep/haptics =====

class _DeviceSheet extends StatefulWidget {
  final Color accent;
  final _BgDevice initial;
  final Stream<Map<dynamic, dynamic>> eventsStream;
  final String targetId;

  const _DeviceSheet({
    required this.accent,
    required this.initial,
    required this.eventsStream,
    required this.targetId,
  });

  @override
  State<_DeviceSheet> createState() => _DeviceSheetState();
}

class _DeviceSheetState extends State<_DeviceSheet> with SingleTickerProviderStateMixin {
  late _BgDevice _latest;
  StreamSubscription<Map<dynamic, dynamic>>? _sub;

  double? _smoothRssi;
  static const double _alphaDetail = 0.20;

  final List<double> _trend = [];
  static const int _trendWindow = 10;

  bool _pulseEnabled = true;
  late final AnimationController _ringCtrl;
  Timer? _pulseTimer;
  int _pulseTick = 0;

  @override
  void initState() {
    super.initState();
    _latest = widget.initial;

    _ringCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

    _smoothRssi = widget.initial.rssi.toDouble();
    _trend.add(_smoothRssi!);
    _schedulePulse(widget.initial.rssi);

    _sub = widget.eventsStream.listen((e) {
      if (e['type'] != 'deviceSeen') return;
      final id = (e['id'] ?? 'unknown').toString();
      if (id != widget.targetId) return;

      final rssi = (e['rssi'] is int) ? (e['rssi'] as int) : int.tryParse('${e['rssi']}') ?? -999;
      final name = (e['name'] as String?)?.trim();
      final ts = (e['ts'] is int) ? (e['ts'] as int) : int.tryParse('${e['ts']}') ?? DateTime.now().millisecondsSinceEpoch;

      final cur = rssi.toDouble();
      _smoothRssi = (_smoothRssi == null) ? cur : (_smoothRssi! + _alphaDetail * (cur - _smoothRssi!));

      final s = _smoothRssi!;
      _trend.add(s);
      if (_trend.length > _trendWindow) _trend.removeAt(0);

      if (!mounted) return;
      setState(() {
        _latest = _BgDevice(
          id: id,
          name: (name == null || name.isEmpty) ? _latest.name : name,
          rssi: rssi,
          tsMs: ts,
        );
      });

      _schedulePulse(s.round());
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _pulseTimer?.cancel();
    _ringCtrl.dispose();
    super.dispose();
  }

  double _strength01(int rssi) {
    final v = (rssi + 100) / 65.0;
    return v.clamp(0.0, 1.0);
  }

  void _schedulePulse(int rssi) {
    _pulseTimer?.cancel();
    if (!_pulseEnabled) return;

    final s = _strength01(rssi);
    final ms = (1400 - (s * 1100)).clamp(240.0, 1400.0).toInt();

    _pulseTimer = Timer.periodic(Duration(milliseconds: ms), (_) async {
      if (!mounted) return;

      setState(() => _pulseTick = (_pulseTick + 1) % 1000000);

      // System "click" (no extra plugin, survives AGP namespace issues)
      try {
        SystemSound.play(SystemSoundType.click);
      } catch (_) {}

      // Haptics: heavier when closer
      try {
        if (s > 0.75) {
          await HapticFeedback.heavyImpact();
        } else if (s > 0.45) {
          await HapticFeedback.mediumImpact();
        } else {
          await HapticFeedback.lightImpact();
        }
      } catch (_) {}
    });
  }

  String _trendLabel() {
    if (_trend.length < 6) return 'Stable';

    final mid = (_trend.length / 2).floor();
    final early = _trend.take(mid).toList();
    final late = _trend.skip(mid).toList();

    double avg(List<double> a) => a.reduce((x, y) => x + y) / a.length;

    final d = avg(late) - avg(early);
    if (d > 2.0) return 'Getting closer';
    if (d < -2.0) return 'Getting farther';
    return 'Stable';
  }

  String _proximityLabel(double s) {
    if (s >= 0.80) return 'Very close';
    if (s >= 0.55) return 'Close';
    if (s >= 0.30) return 'Far';
    return 'Very far';
  }

  @override
  Widget build(BuildContext context) {
    final name = (_latest.name ?? '').trim().isEmpty ? 'Unknown device' : _latest.name!.trim();
    final id = _latest.id;

    final rssi = (_smoothRssi ?? _latest.rssi.toDouble()).round();
    final s = _strength01(rssi);

    final pulse = _pulseEnabled ? (1.0 + 0.06 * math.sin(_pulseTick / 2.0)) : 1.0;

    return Padding(
      padding: EdgeInsets.only(
        left: 14,
        right: 14,
        bottom: 14 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0B1220).withOpacity(0.92),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.20),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                                const SizedBox(height: 4),
                                Text(id, style: TextStyle(color: Colors.white.withOpacity(0.70))),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            value: _pulseEnabled,
                            onChanged: (v) {
                              setState(() => _pulseEnabled = v);
                              if (v) {
                                _schedulePulse(rssi);
                              } else {
                                _pulseTimer?.cancel();
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: AnimatedBuilder(
                          animation: _ringCtrl,
                          builder: (_, __) {
                            final t = _ringCtrl.value * math.pi * 2;
                            final ring = 0.6 + 0.4 * math.sin(t);
                            final glow = widget.accent.withOpacity(0.14 + 0.10 * ring);

                            return Transform.scale(
                              scale: pulse,
                              child: Container(
                                width: 210,
                                height: 210,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(color: glow, blurRadius: 40, spreadRadius: 2),
                                  ],
                                  border: Border.all(color: widget.accent.withOpacity(0.35), width: 2),
                                  gradient: RadialGradient(
                                    colors: [
                                      widget.accent.withOpacity(0.22),
                                      widget.accent.withOpacity(0.05),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('$rssi', style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900)),
                                      const SizedBox(height: 4),
                                      Text('RSSI', style: TextStyle(color: Colors.white.withOpacity(0.65))),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      _Glass(
                        borderGlow: widget.accent.withOpacity(0.26),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_proximityLabel(s), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 6),
                            Text(
                              'Trend: ${_trendLabel()}',
                              style: TextStyle(color: Colors.white.withOpacity(0.72)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _Glass(
                              borderGlow: widget.accent.withOpacity(0.18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Strength', style: TextStyle(color: Colors.white.withOpacity(0.70))),
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: LinearProgressIndicator(
                                      value: s,
                                      minHeight: 14,
                                      backgroundColor: Colors.white.withOpacity(0.06),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _Glass(
                              borderGlow: widget.accent.withOpacity(0.18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Last seen', style: TextStyle(color: Colors.white.withOpacity(0.70))),
                                  const SizedBox(height: 8),
                                  Text(
                                    _formatAge(_latest.tsMs),
                                    style: const TextStyle(fontWeight: FontWeight.w900),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatAge(int tsMs) {
    final diff = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(tsMs));
    if (diff.inSeconds < 5) return 'just now';
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    return '${diff.inHours}h ago';
  }
}


class _RingPainter extends CustomPainter {
  final double value;
  final Color accent;
  final double t;

  _RingPainter({required this.value, required this.accent, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2;

    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withOpacity(0.10);
    canvas.drawCircle(center, r - 8, base);

    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: (math.pi * 2 * value) - math.pi / 2,
        colors: [accent.withOpacity(0.2), accent.withOpacity(0.95)],
      ).createShader(Rect.fromCircle(center: center, radius: r));

    final rect = Rect.fromCircle(center: center, radius: r - 8);
    final start = -math.pi / 2;
    final sweep = (math.pi * 2) * value;
    canvas.drawArc(rect, start, sweep, false, glow);

    final a = start + (t * math.pi * 2);
    final dot = center + Offset(math.cos(a) * (r - 8), math.sin(a) * (r - 8));
    canvas.drawCircle(dot, 4.5, Paint()..color = accent.withOpacity(0.9));
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.accent != accent || oldDelegate.t != t;
}
