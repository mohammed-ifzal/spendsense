import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../core/format.dart';
import '../theme/app_theme.dart';
import '../theme/categories.dart';
import 'amounts.dart';
import 'motion.dart';
import 'states.dart';

/// One slice of the wheel.
class WheelSlice {
  final String category;
  final int paise;
  const WheelSlice(this.category, this.paise);
}

/// 296dp ring, 24 thick. Slices keep the category order; no labels around it.
/// With no [slices] it shows the empty ring.
class CategoryWheel extends StatelessWidget {
  final List<WheelSlice> slices;
  final String label;
  final int totalPaise;
  final ValueChanged<String>? onSlice;

  /// Grey blocks instead of the numbers.
  final bool loading;

  const CategoryWheel({
    super.key,
    required this.slices,
    required this.label,
    required this.totalPaise,
    this.onSlice,
    this.loading = false,
  });

  static const size = 296.0;
  static const _ring = 24.0;
  static const _radius = size / 2 - _ring / 2 - 2;

  List<WheelSlice> get _ordered => [...slices]
    ..sort((a, b) {
      final o = categoryOrder(a.category).compareTo(categoryOrder(b.category));
      return o != 0 ? o : a.category.compareTo(b.category);
    });

  void _tap(TapUpDetails details) {
    final d = details.localPosition - const Offset(size / 2, size / 2);
    if ((d.distance - _radius).abs() > 24) return;
    var angle = math.atan2(d.dy, d.dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;
    final ordered = _ordered;
    final total = ordered.fold(0, (s, e) => s + e.paise);
    var at = 0.0;
    for (final s in ordered) {
      at += 2 * math.pi * s.paise / total;
      if (angle <= at) return onSlice!(s.category);
    }
  }

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      label: loading
          ? 'Loading'
          : slices.isEmpty
          ? 'No spending'
          : 'Spending by category: ${_ordered.map((s) => '${categoryStyle(s.category).label} ${money(s.paise)}').join(', ')}',
      image: true,
      child: GestureDetector(
        onTapUp: onSlice == null || slices.isEmpty ? null : _tap,
        child: SizedBox.square(
          dimension: size,
          child: DrawIn(
            builder: (context, t) => CustomPaint(
              painter: _WheelPainter(_ordered, t),
              child: Padding(
                padding: const EdgeInsets.all(_ring + 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: loading
                      ? const [
                          Skeleton(width: 110, height: 12),
                          SizedBox(height: 14),
                          Skeleton(width: 150, height: 32, radius: 8),
                        ]
                      : [
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: AppText.support,
                          ),
                          const SizedBox(height: 2),
                          HeroAmount(totalPaise, small: true),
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

class _WheelPainter extends CustomPainter {
  final List<WheelSlice> slices;

  /// How far around the ring is drawn, 0 to 1.
  final double progress;
  const _WheelPainter(this.slices, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    const ring = CategoryWheel._ring;
    const r = CategoryWheel._radius;
    final c = size.center(Offset.zero);
    final arcRect = Rect.fromCircle(center: c, radius: r);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ring;

    if (slices.isEmpty) {
      canvas.drawCircle(c, r, stroke..color = AppColors.skeleton);
    } else {
      final total = slices.fold(0, (s, e) => s + e.paise);
      final gap = slices.length == 1 ? 0.0 : 3.2 / r;
      var at = -math.pi / 2;
      final end = at + 2 * math.pi * progress;
      for (final s in slices) {
        if (at >= end) break;
        final sweep = 2 * math.pi * s.paise / total;
        final color = categoryStyle(s.category).fill;
        final dark = Color.lerp(Colors.black, color, 0.48)!;
        stroke.shader = ui.Gradient.radial(
          c,
          r + ring / 2,
          [dark, color],
          [(r - ring / 2) / (r + ring / 2), 1],
        );
        canvas.drawArc(
          arcRect,
          at + gap / 2,
          math.min(math.max(sweep - gap, 0.012), end - at),
          false,
          stroke,
        );
        at += sweep;
      }
    }

    const inner = r - ring / 2 - 9;
    final disc = Rect.fromCircle(center: c, radius: inner);
    canvas.drawCircle(
      c,
      inner,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.discTop, AppColors.base],
        ).createShader(disc),
    );
    canvas.drawCircle(
      c,
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = AppColors.line,
    );
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.slices != slices || old.progress != progress;
}

/// Reports which of [count] equal columns the finger is on, with a light
/// haptic on each change; null when it lifts.
class _Scrub extends StatelessWidget {
  final int count;
  final int? index;
  final ValueChanged<int?> onChanged;
  final Widget child;

  const _Scrub({
    required this.count,
    required this.index,
    required this.onChanged,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      void at(double x) {
        final i = (x / box.maxWidth * count).floor().clamp(0, count - 1);
        if (i == index) return;
        HapticFeedback.selectionClick();
        onChanged(i);
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (d) => at(d.localPosition.dx),
        onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
        onHorizontalDragEnd: (_) => onChanged(null),
        onHorizontalDragCancel: () => onChanged(null),
        child: child,
      );
    },
  );
}

/// Seven bars, today in the accent. [days] comes from lastSevenDays().
class WeekBars extends StatefulWidget {
  final List<(DateTime, int)> days;
  const WeekBars(this.days, {super.key});

  @override
  State<WeekBars> createState() => _WeekBarsState();
}

class _WeekBarsState extends State<WeekBars> {
  int? _active;

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    final max = days.fold(0, (m, d) => math.max(m, d.$2));
    final scale = MediaQuery.textScalerOf(context);
    return Semantics(
      image: true,
      label:
          'Spending over the last 7 days: '
          '${days.map((d) => '${dayHeading(d.$1)} ${chartMoney(d.$2)}').join(', ')}',
      excludeSemantics: true,
      child: _Scrub(
        count: days.length,
        index: _active,
        onChanged: (i) => setState(() => _active = i),
        child: SizedBox(
          height: 76 + 14 + 2 * scale.scale(16) + 10,
          child: DrawIn(
            builder: (context, t) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, (date, paise)) in days.indexed)
                  Expanded(
                    child: _bar(
                      label: i == days.length - 1
                          ? 'Today'
                          : DateFormat('E').format(date),
                      paise: paise,
                      height: max == 0 ? 0 : paise / max * 76 * t,
                      today: i == days.length - 1,
                      active: i == _active,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar({
    required String label,
    required int paise,
    required double height,
    required bool today,
    required bool active,
  }) {
    final dim = _active != null && !active;
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            chartMoney(paise),
            style: AppText.tiny.copyWith(
              color: paise == 0 || dim ? AppColors.muted : AppColors.text,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: 20,
          height: math.max(2, height),
          decoration: BoxDecoration(
            color: today ? AppColors.accent : AppColors.bar,
            borderRadius: height < 4
                ? null
                : const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: AppText.tiny.copyWith(
            color: today
                ? AppColors.accent
                : active
                ? AppColors.text
                : AppColors.muted,
          ),
        ),
      ],
    );
    if (!active) return column;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        const Positioned.fill(
          child: Center(
            child: SizedBox(width: 1, child: ColoredBox(color: AppColors.edge)),
          ),
        ),
        column,
      ],
    );
  }
}

/// Total spent in one month.
class MonthPoint {
  final DateTime month;
  final int paise;
  const MonthPoint(this.month, this.paise);
}

/// Line over the last months, the current one in the accent.
class MonthLine extends StatefulWidget {
  final List<MonthPoint> points;
  const MonthLine(this.points, {super.key});

  @override
  State<MonthLine> createState() => _MonthLineState();
}

class _MonthLineState extends State<MonthLine> {
  int? _active;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label:
        'Total spent each month: '
        '${widget.points.map((p) => '${DateFormat('MMMM').format(p.month)} ${chartMoney(p.paise)}').join(', ')}',
    child: _Scrub(
      count: widget.points.length,
      index: _active,
      onChanged: (i) => setState(() => _active = i),
      child: SizedBox(
        height: 164,
        width: double.infinity,
        child: DrawIn(
          builder: (context, t) => CustomPaint(
            painter: _LinePainter(
              widget.points,
              _active,
              MediaQuery.textScalerOf(context),
              t,
            ),
          ),
        ),
      ),
    ),
  );
}

class _LinePainter extends CustomPainter {
  final List<MonthPoint> points;
  final int? active;
  final TextScaler scaler;

  /// How much of the width is drawn, 0 to 1.
  final double progress;
  const _LinePainter(this.points, this.active, this.scaler, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const baseline = 136.0;
    final values = points.map((p) => p.paise);
    final low = values.reduce(math.min), high = values.reduce(math.max);
    double yFor(int v) =>
        high == low ? 70 : 100 - (v - low) / (high - low) * 65;
    final step = size.width / points.length;
    final at = [
      for (final (i, p) in points.indexed)
        Offset(step * (i + 0.5), yFor(p.paise)),
    ];

    canvas.drawLine(
      const Offset(0, baseline),
      Offset(size.width, baseline),
      Paint()..color = AppColors.line,
    );
    if (active != null) {
      canvas.drawLine(
        Offset(at[active!].dx, 0),
        Offset(at[active!].dx, baseline),
        Paint()..color = AppColors.edge,
      );
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, baseline - 1));
    canvas.drawPath(
      Path()..addPolygon(at, false),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.chartLine,
    );
    canvas.restore();
    for (final (i, p) in points.indexed) {
      final last = i == points.length - 1;
      final o = at[i];
      _text(
        canvas,
        DateFormat('MMM').format(p.month),
        Offset(o.dx, 144),
        last ? AppColors.accent : AppColors.muted,
        maxX: size.width,
      );
      // Each month appears as the line reaches it.
      if (progress < 1 && o.dx > size.width * progress) continue;
      final r = last ? 5.0 : 4.0;
      canvas.drawCircle(o, r + 1, Paint()..color = AppColors.base);
      canvas.drawCircle(
        o,
        r - 1,
        Paint()..color = last ? AppColors.accent : AppColors.chartLine,
      );
      // Below a dip or the end of a fall, above otherwise: off the line.
      final before = i == 0 ? null : points[i - 1].paise;
      final after = last ? null : points[i + 1].paise;
      final below =
          (before == null || before > p.paise) &&
          (after == null || after > p.paise);
      final dim = active != null && active != i;
      _text(
        canvas,
        chartMoneyShort(p.paise),
        Offset(o.dx, below ? o.dy + 10 : o.dy - 10),
        dim
            ? AppColors.muted
            : last
            ? AppColors.accent
            : AppColors.text,
        above: !below,
        maxX: size.width,
      );
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset at,
    Color color, {
    bool above = false,
    required double maxX,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: AppText.tiny.copyWith(color: color),
      ),
      textDirection: ui.TextDirection.ltr,
      textScaler: scaler.clamp(maxScaleFactor: 1.3),
    )..layout();
    final x = (at.dx - painter.width / 2).clamp(0.0, maxX - painter.width);
    painter.paint(canvas, Offset(x, above ? at.dy - painter.height : at.dy));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.points != points ||
      old.active != active ||
      old.scaler != scaler ||
      old.progress != progress;
}

/// The month as 36dp cells from Monday, no-spend days filled in the accent,
/// with the key below.
class NoSpendCalendar extends StatelessWidget {
  final DateTime month;
  final DateTime today;
  final Set<int> noSpendDays;

  const NoSpendCalendar({
    super.key,
    required this.month,
    required this.today,
    required this.noSpendDays,
  });

  @override
  Widget build(BuildContext context) {
    final length = DateTime(month.year, month.month + 1, 0).day;
    final offset = DateTime(month.year, month.month).weekday - 1;
    final cells = <Widget>[
      for (var i = 0; i < offset; i++) const SizedBox.square(dimension: 36),
      for (var d = 1; d <= length; d++) _cell(d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox.square(dimension: 36));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          image: true,
          label:
              'No-spend days in ${DateFormat('MMMM').format(month)}: '
              '${noSpendDays.isEmpty ? 'none' : (noSpendDays.toList()..sort()).join(', ')}',
          excludeSemantics: true,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                    SizedBox(
                      width: 36,
                      child: Text(
                        d,
                        textAlign: TextAlign.center,
                        style: AppText.small,
                      ),
                    ),
                ],
              ),
              for (var row = 0; row < cells.length; row += 7)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: cells.sublist(row, row + 7),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 20,
          runSpacing: 8,
          children: [
            _key('No spending', fill: AppColors.accent),
            _key('Spent', fill: AppColors.dayCell, line: AppColors.line),
            _key('Today', line: AppColors.accent, width: 1.5),
          ],
        ),
      ],
    );
  }

  Widget _cell(int day) {
    final date = DateTime(month.year, month.month, day);
    final diff = daysBetween(today, date);
    final lit = noSpendDays.contains(day);
    final (Color? fill, Color text, Border? border) = lit
        ? (AppColors.accent, AppColors.onAccent, null)
        : diff == 0
        ? (
            AppColors.dayCell,
            AppColors.text,
            Border.all(color: AppColors.accent, width: 1.5),
          )
        : diff < 0
        ? (AppColors.dayCell, AppColors.muted, null)
        : (null, AppColors.future, Border.all(color: AppColors.line));
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        border: border,
        borderRadius: BorderRadius.circular(AppRadius.cell),
      ),
      child: Text(
        '$day',
        textScaler: TextScaler.noScaling,
        style: AppText.small.copyWith(
          color: text,
          fontWeight: lit ? FontWeight.w600 : null,
          fontVariations: lit ? const [ui.FontVariation('wght', 600)] : null,
        ),
      ),
    );
  }

  Widget _key(String label, {Color? fill, Color? line, double width = 1}) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: fill,
              border: line == null
                  ? null
                  : Border.all(color: line, width: width),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          Text(label, style: AppText.small),
        ],
      );
}

/// 6dp progress track; [over] fills it in the over colour.
class ProgressTrack extends StatelessWidget {
  final double value;
  final Color color;
  final bool over;

  const ProgressTrack({
    super.key,
    required this.value,
    required this.color,
    this.over = false,
  });

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: SizedBox(
      height: 6,
      child: ColoredBox(
        color: AppColors.track,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: over ? 1 : value.clamp(0.0, 1.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: over ? AppColors.over : color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Two-part bar on People: mint to collect, grey to pay.
class BalanceBar extends StatelessWidget {
  final int collectPaise;
  final int payPaise;
  const BalanceBar({
    super.key,
    required this.collectPaise,
    required this.payPaise,
  });

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: SizedBox(
      height: 8,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (collectPaise > 0)
            Expanded(
              flex: collectPaise,
              child: const ColoredBox(color: AppColors.income),
            ),
          if (collectPaise > 0 && payPaise > 0) const SizedBox(width: 3),
          if (payPaise > 0)
            Expanded(
              flex: payPaise,
              child: const ColoredBox(color: AppColors.chartLine),
            ),
        ],
      ),
    ),
  );
}
