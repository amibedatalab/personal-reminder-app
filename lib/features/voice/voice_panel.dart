import 'package:material_ui/material_ui.dart';

class VoiceMeter extends ChangeNotifier {
  bool active = false;
  String status = '', words = '';
  final levels = List<double>.filled(16, 0);
  void begin() {
    active = true;
    words = '';
    status = 'Getting ready…';
    levels.fillRange(0, 16, 0);
    notifyListeners();
  }

  void end() {
    active = false;
    notifyListeners();
  }

  void level(double db) {
    if (!active) return;
    for (var i = 15; i > 0; i--) {
      levels[i] = levels[i - 1];
    }
    levels[0] = ((db + 1) / 12).clamp(0.0, 1.0);
    notifyListeners();
  }

  void progress(String label, String text) {
    status = label;
    words = text;
    if (label != 'Listening…') levels.fillRange(0, 16, 0);
    notifyListeners();
  }
}

class VoicePanel extends StatefulWidget {
  const VoicePanel({
    super.key,
    required this.meter,
    required this.start,
    required this.stop,
    required this.cancel,
    required this.hint,
    this.compact = false,
  });
  final bool compact;
  final VoiceMeter meter;
  final VoidCallback start, stop, cancel;
  final String hint;
  @override
  State<VoicePanel> createState() => _VoicePanelState();
}

class _VoicePanelState extends State<VoicePanel>
    with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1550),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      pulse.stop();
      pulse.value = 0;
    } else if (!pulse.isAnimating) {
      pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  Widget wave(bool left) {
    const idle = [6, 11, 25, 39, 17, 30, 53, 34, 13, 22, 40, 26, 11, 18, 10, 5];
    final m = widget.meter;
    return Expanded(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        textDirection: left ? TextDirection.rtl : TextDirection.ltr,
        children: [
          for (int i = 0; i < 16; i++)
            Flexible(
              child: AnimatedContainer(
                key: ValueKey('wave-$left-$i'),
                duration: const Duration(milliseconds: 90),
                curve: Curves.easeOut,
                width: 3,
                height: m.active ? 5 + 64 * m.levels[i] : idle[i].toDouble(),
                decoration: BoxDecoration(
                  color: m.active
                      ? const Color(0xffdafa95)
                      : const Color(0xff78cbb3),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.meter,
    builder: (context, _) {
      final m = widget.meter;
      final active = m.active;
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: const LinearGradient(
            colors: [Color(0xff103d38), Color(0xff176857)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: EdgeInsets.symmetric(
          vertical: widget.compact ? 17 : 16,
          horizontal: 14,
        ),
        child: Column(
          children: [
            Row(
              children: [
                wave(true),
                SizedBox.square(
                  dimension: widget.compact ? 106 : 136,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: pulse,
                        builder: (context, _) {
                          final strength = active
                              ? m.levels.first
                              : Curves.easeInOut.transform(pulse.value);
                          return Container(
                            width: (widget.compact ? 88 : 114) + 18 * strength,
                            height: (widget.compact ? 88 : 114) + 18 * strength,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withAlpha(22),
                              border: Border.all(color: Colors.white30),
                            ),
                          );
                        },
                      ),
                      ScaleTransition(
                        scale: active
                            ? const AlwaysStoppedAnimation(1.0)
                            : Tween(begin: 1.0, end: 1.05).animate(
                                pulse.drive(
                                  CurveTween(curve: Curves.easeInOut),
                                ),
                              ),
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            shape: const CircleBorder(),
                            fixedSize: Size.square(widget.compact ? 76 : 98),
                            padding: EdgeInsets.zero,
                            backgroundColor: active
                                ? const Color(0xffffbaa6)
                                : const Color(0xffdafa95),
                            foregroundColor: const Color(0xff103d38),
                          ),
                          onPressed: active ? widget.stop : widget.start,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: Column(
                              key: ValueKey(active),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  active
                                      ? Icons.stop_rounded
                                      : Icons.mic_rounded,
                                  size: widget.compact ? 32 : 42,
                                ),
                                Text(
                                  active ? 'Stop' : 'Speak',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                wave(false),
              ],
            ),
            if (active) ...[
              if (m.words.isNotEmpty)
                Text(
                  m.words,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      m.status,
                      style: const TextStyle(color: Color(0xffdcf5ea)),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.cancel,
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ] else ...[
              SizedBox(height: widget.compact ? 12 : 6),
              Text(
                widget.hint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xffdcf5ea),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}
