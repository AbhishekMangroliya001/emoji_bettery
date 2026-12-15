import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------- Colors ----------
const Color kPaper = Color(0xFFFFF6EC);
const Color kInk = Color(0xFF2B1B3D);
const Color kBubblegum = Color(0xFFFF5C8A);
const Color kMint = Color(0xFF3DDC97);
const Color kSun = Color(0xFFFFC145);
const Color kTrack = Color(0xFFF1E4D6);

// ---------- Mood logic ----------
class Mood {
  final String emoji;
  final String label;
  final Color color;
  const Mood(this.emoji, this.label, this.color);
}

/// Battery % (and charging state) -> mood.
Mood moodFor(int level, {bool charging = false}) {
  if (charging) {
    if (level >= 100) return const Mood('🥳', 'Full! Party time', kMint);
    if (level >= 60) return const Mood('🤩', 'Charging fast', kMint);
    if (level >= 20) return const Mood('😋', 'Eating power', kMint);
    return const Mood('🥹', 'Thanks for the juice', kMint);
  }
  if (level >= 90) return const Mood('😎', 'Feeling unstoppable', kMint);
  if (level >= 70) return const Mood('😄', 'Happy', kMint);
  if (level >= 50) return const Mood('🙂', 'All good', kMint);
  if (level >= 30) return const Mood('😐', 'Getting tired', kSun);
  if (level >= 15) return const Mood('😰', 'Need a charger', kSun);
  if (level >= 5) return const Mood('😱', 'Please charge me', kBubblegum);
  return const Mood('💀', 'Goodbye world', kBubblegum);
}

// ---------- App ----------
void main() {
  runApp(const EmojiBatteryApp());
}

class EmojiBatteryApp extends StatelessWidget {
  const EmojiBatteryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Emoji Battery',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: kPaper,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kBubblegum,
          surface: kPaper,
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  final Battery _battery = Battery();
  late final AnimationController _anim;
  StreamSubscription<BatteryState>? _sub;
  Timer? _timer;

  int _realLevel = 0;
  BatteryState _realState = BatteryState.unknown;

  bool _useFace = false;
  String? _facePath;

  // Preview (test) mode so you can see every mood without draining the phone.
  bool _preview = false;
  double _previewLevel = 50;
  bool _previewCharging = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString('face_path');
    if (!mounted) return;
    setState(() {
      _useFace = prefs.getBool('use_face') ?? false;
      _facePath = (path != null && File(path).existsSync()) ? path : null;
    });

    await _readBattery();
    try {
      _sub = _battery.onBatteryStateChanged.listen((s) {
        if (!mounted) return;
        setState(() => _realState = s);
        _readBattery();
      });
    } catch (_) {}
    // Level has no stream, so check every few seconds.
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _readBattery());
  }

  Future<void> _readBattery() async {
    try {
      final level = await _battery.batteryLevel;
      final state = await _battery.batteryState;
      if (!mounted) return;
      setState(() {
        _realLevel = level;
        _realState = state;
      });
    } catch (_) {
      // Emulator / unsupported platform: keep old values.
    }
  }

  Future<void> _pickFace() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (picked == null) return;

    // Copy into app storage so the photo survives cache clearing.
    final dir = await getApplicationDocumentsDirectory();
    final dest = '${dir.path}/face_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(picked.path).copy(dest);

    final prefs = await SharedPreferences.getInstance();
    final old = prefs.getString('face_path');
    await prefs.setString('face_path', dest);
    await prefs.setBool('use_face', true);
    if (old != null && old != dest) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _facePath = dest;
      _useFace = true;
    });
  }

  Future<void> _setUseFace(bool value) async {
    if (value && _facePath == null) {
      await _pickFace();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('use_face', value);
    setState(() => _useFace = value);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final level = _preview ? _previewLevel.round() : _realLevel;
    final charging = _preview
        ? _previewCharging
        : (_realState == BatteryState.charging ||
            _realState == BatteryState.full);
    final mood = moodFor(level, charging: charging);
    final faceFile =
        (_useFace && _facePath != null) ? File(_facePath!) : null;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const Text(
              'Emoji Battery',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                color: kInk,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _preview ? 'Preview mode' : 'Live from your phone',
              style: TextStyle(color: kInk.withValues(alpha: 0.6)),
            ),
            const SizedBox(height: 28),

            // Hero: the battery
            Center(
              child: BatteryView(
                level: level,
                charging: charging,
                emoji: mood.emoji,
                face: faceFile,
                color: mood.color,
                animation: _anim,
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Text(
                '$level%',
                style: const TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.w900,
                  color: kInk,
                  height: 1,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                charging ? '⚡ ${mood.label}' : mood.label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: kInk,
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Icon style
            _Section(
              title: 'Battery face',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('Mood emoji')),
                        ButtonSegment(value: true, label: Text('My photo')),
                      ],
                      selected: {_useFace},
                      onSelectionChanged: (s) => _setUseFace(s.first),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _pickFace,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(
                      _facePath == null ? 'Choose a photo' : 'Change photo',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Preview
            _Section(
              title: 'Try every mood',
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Preview mode'),
                    subtitle: const Text('Ignore the real battery'),
                    value: _preview,
                    onChanged: (v) => setState(() => _preview = v),
                  ),
                  if (_preview) ...[
                    Slider(
                      value: _previewLevel,
                      min: 0,
                      max: 100,
                      divisions: 100,
                      label: '${_previewLevel.round()}%',
                      onChanged: (v) => setState(() => _previewLevel = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Charging'),
                      value: _previewCharging,
                      onChanged: (v) => setState(() => _previewCharging = v),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Mood table
            _Section(
              title: 'Moods',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in const [100, 80, 60, 40, 20, 10, 2])
                    Chip(
                      backgroundColor: kTrack,
                      side: BorderSide.none,
                      label: Text('${moodFor(l).emoji}  ${l >= 100 ? 90 : l}%+'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kTrack, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: kInk,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

// ---------- The battery widget ----------
class BatteryView extends StatelessWidget {
  final int level;
  final bool charging;
  final String emoji;
  final File? face;
  final Color color;
  final Animation<double> animation;

  const BatteryView({
    super.key,
    required this.level,
    required this.charging,
    required this.emoji,
    required this.face,
    required this.color,
    required this.animation,
  });

  @override
  Widget build(BuildContext context) {
    const double bodyW = 270;
    const double bodyH = 130;
    const double faceSize = 70;
    final double frac = (level.clamp(0, 100)) / 100;

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value; // 0..1 repeating

        // Charging: the emoji runs from left to right and hops.
        final double runX = charging ? -0.75 + 1.5 * t : 0;
        final double hop = charging ? -12 * math.sin(t * math.pi * 6).abs() : 0;
        // Idle: gentle breathing.
        final double breathe =
            charging ? 1 : 1 + 0.04 * math.sin(t * math.pi * 2);
        final double boltOpacity =
            0.55 + 0.45 * math.sin(t * math.pi * 2).abs();

        final Widget character = face != null
            ? Container(
                width: faceSize,
                height: faceSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                  image: DecorationImage(
                    image: FileImage(face!),
                    fit: BoxFit.cover,
                  ),
                ),
              )
            : Text(emoji, style: const TextStyle(fontSize: 58));

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: bodyW,
              height: bodyH,
              decoration: BoxDecoration(
                color: kTrack,
                borderRadius: BorderRadius.circular(34),
                border: Border.all(color: kInk, width: 6),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Stack(
                  children: [
                    // Fill
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: frac,
                        heightFactor: 1,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(color: color),
                              ),
                            ),
                            if (charging)
                              Positioned.fill(
                                child: Align(
                                  alignment: Alignment(-1.4 + 2.8 * t, 0),
                                  child: Container(
                                    width: 46,
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    // Character
                    Align(
                      alignment: Alignment(runX, 0),
                      child: Transform.translate(
                        offset: Offset(0, hop),
                        child: Transform.scale(
                          scale: breathe,
                          child: character,
                        ),
                      ),
                    ),
                    // Bolt
                    if (charging)
                      Positioned(
                        top: 6,
                        right: 14,
                        child: Opacity(
                          opacity: boltOpacity,
                          child: const Text('⚡', style: TextStyle(fontSize: 26)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // Battery tip
            Container(
              width: 12,
              height: 48,
              decoration: const BoxDecoration(
                color: kInk,
                borderRadius: BorderRadius.only(
                  topRight: Radius.circular(8),
                  bottomRight: Radius.circular(8),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
