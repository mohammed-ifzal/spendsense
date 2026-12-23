import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// All motion lives in the shared components and asks here first: none when
/// the system reduces motion, and none inside quick entry.
class Motion {
  Motion._();

  static bool on(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context) &&
      context.dependOnInheritedWidgetOfExactType<NoMotion>() == null;

  static const quick = Duration(milliseconds: 200);
  static const page = Duration(milliseconds: 250);
  static const draw = Duration(milliseconds: 300);

  static const press = SpringDescription(mass: 1, stiffness: 500, damping: 30);
  static final Curve sheet = _SpringCurve(
      const SpringDescription(mass: 1, stiffness: 380, damping: 34));
}

/// Quick entry, its confirmations and the entry form: nothing moves.
class NoMotion extends InheritedWidget {
  const NoMotion({super.key, required super.child});

  @override
  bool updateShouldNotify(NoMotion oldWidget) => false;
}

/// A spring over [Motion.draw], held at 1 so a sheet never lifts off the
/// bottom edge.
class _SpringCurve extends Curve {
  final SpringSimulation _spring;
  _SpringCurve(SpringDescription spring)
      : _spring = SpringSimulation(spring, 0, 1, 0);

  @override
  double transformInternal(double t) =>
      _spring.x(t * Motion.draw.inMilliseconds / 1000).clamp(0.0, 1.0);
}

/// Shrinks its child to 98% while pressed and springs back.
class PressScale extends StatefulWidget {
  final Widget child;
  final ValueNotifier<bool> pressed;
  const PressScale({super.key, required this.child, required this.pressed});

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final _scale = AnimationController.unbounded(vsync: this, value: 1);

  @override
  void initState() {
    super.initState();
    widget.pressed.addListener(_changed);
  }

  @override
  void dispose() {
    widget.pressed.removeListener(_changed);
    _scale.dispose();
    super.dispose();
  }

  void _changed() {
    if (!Motion.on(context)) return;
    _scale.animateWith(SpringSimulation(Motion.press, _scale.value,
        widget.pressed.value ? 0.98 : 1, _scale.velocity,
        snapToEnd: true));
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}

/// Runs 0 to 1 once each time the screen is visited: on first build, and when
/// its tab comes back.
class DrawIn extends StatefulWidget {
  final Widget Function(BuildContext context, double progress) builder;
  const DrawIn({super.key, required this.builder});

  @override
  State<DrawIn> createState() => _DrawInState();
}

class _DrawInState extends State<DrawIn> with SingleTickerProviderStateMixin {
  late final _controller =
      AnimationController(vsync: this, duration: Motion.draw);
  late final _progress =
      CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  bool _visible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The shell turns tickers off for tabs that aren't showing.
    final visible = TickerMode.valuesOf(context).enabled;
    if (!Motion.on(context)) {
      _controller.value = 1;
    } else if (visible && !_visible) {
      _controller.forward(from: 0);
    }
    _visible = visible;
  }

  @override
  void dispose() {
    _progress.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _progress,
        builder: (context, _) => widget.builder(context, _progress.value),
      );
}

/// The incoming tab fades in and rises 8dp.
class TabFade extends StatefulWidget {
  final Object tab;
  final Widget child;
  const TabFade({super.key, required this.tab, required this.child});

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade>
    with SingleTickerProviderStateMixin {
  late final _controller =
      AnimationController(vsync: this, duration: Motion.quick, value: 1);
  late final _t =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(TabFade old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab && Motion.on(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _t.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _t,
        child: AnimatedBuilder(
          animation: _t,
          child: widget.child,
          builder: (context, child) => Transform.translate(
              offset: Offset(0, 8 * (1 - _t.value)), child: child),
        ),
      );
}

/// Loading blocks breathe between 60% and full, 1.2 s a cycle.
class Breathe extends StatefulWidget {
  final Widget child;
  const Breathe({super.key, required this.child});

  @override
  State<Breathe> createState() => _BreatheState();
}

class _BreatheState extends State<Breathe>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
      lowerBound: 0.6,
      value: 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.on(context)) {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
    } else {
      _controller
        ..stop()
        ..value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _controller, child: widget.child);
}

/// One line of text whose changed digits roll to the new ones, matched from
/// the right. Unchanged characters stay put.
class RollingText extends StatefulWidget {
  final String text;
  final TextStyle style;
  const RollingText(this.text, {super.key, required this.style});

  @override
  State<RollingText> createState() => _RollingTextState();
}

class _RollingTextState extends State<RollingText>
    with SingleTickerProviderStateMixin {
  late final _controller =
      AnimationController(vsync: this, duration: Motion.draw, value: 1);
  late final _t = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  String _from = '';

  @override
  void didUpdateWidget(RollingText old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    _from = old.text;
    if (Motion.on(context)) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _t.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          if (_controller.isCompleted) {
            return Text(widget.text,
                maxLines: 1, softWrap: false, style: widget.style);
          }
          final to = widget.text;
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              for (var i = 0; i < to.length; i++)
                _char(_before(to.length - i), to[i]),
            ],
          );
        },
      );

  String _before(int fromRight) => fromRight <= _from.length
      ? _from[_from.length - fromRight]
      : '';

  Widget _char(String before, String after) {
    final text = Text(after, style: widget.style);
    if (before == after) return text;
    return ClipRect(
      child: Stack(
        children: [
          FractionalTranslation(
              translation: Offset(0, 1 - _t.value), child: text),
          if (before.isNotEmpty)
            Positioned.fill(
              child: FractionalTranslation(
                translation: Offset(0, -_t.value),
                child: Text(before,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: widget.style),
              ),
            ),
        ],
      ),
    );
  }
}

/// The app's page transition, inside 150 to 300 ms.
class AppRoute<T> extends MaterialPageRoute<T> {
  final bool _still;
  AppRoute({required super.builder, bool still = false}) : _still = still;

  @override
  Duration get transitionDuration => _still ? Duration.zero : Motion.page;

  @override
  Duration get reverseTransitionDuration => transitionDuration;
}
