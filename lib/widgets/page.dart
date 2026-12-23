import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/app_events.dart';
import '../screens/advisor/advisor_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../theme/app_theme.dart';
import 'buttons.dart';
import 'motion.dart';

enum PageLead { none, back, close }

/// Every screen: the gradient that scrolls with the content, the header, the
/// scrolling body and an optional pinned footer.
///
/// * [AppPage.tab]: 28dp title, Ask and the gear. Lives inside the shell.
/// * [AppPage]: 24dp title with back or close.
/// * [AppPage.bare]: no header (sign in, lock, setup steps bring their own).
class AppPage extends StatefulWidget {
  final String? title;
  final PageLead lead;
  final bool _isTab;

  /// Right side of a pushed screen's header.
  final List<Widget> actions;

  /// The body. Build long lists with [slivers] instead.
  final List<Widget> children;

  /// Extra slivers after [children], with the side margins already applied.
  final List<Widget> slivers;

  /// Pinned at the bottom with a line above: usually a [PrimaryButton].
  final Widget? footer;

  /// Pinned at the bottom without a line (the Ask input).
  final Widget? bottomBar;
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;
  final VoidCallback? onLead;

  const AppPage({
    super.key,
    required String this.title,
    this.lead = PageLead.back,
    this.actions = const [],
    this.children = const [],
    this.slivers = const [],
    this.footer,
    this.bottomBar,
    this.onRefresh,
    this.controller,
    this.onLead,
  }) : _isTab = false;

  const AppPage.tab({
    super.key,
    required String this.title,
    this.children = const [],
    this.slivers = const [],
    this.onRefresh,
    this.controller,
  })  : _isTab = true,
        lead = PageLead.none,
        actions = const [],
        footer = null,
        bottomBar = null,
        onLead = null;

  const AppPage.bare({
    super.key,
    this.children = const [],
    this.footer,
    this.controller,
  })  : _isTab = false,
        title = null,
        slivers = const [],
        lead = PageLead.none,
        actions = const [],
        bottomBar = null,
        onRefresh = null,
        onLead = null;

  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> {
  final _offset = ValueNotifier<double>(0);

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final hasBottom = widget.footer != null || widget.bottomBar != null;
    final double bottomPad = widget._isTab
        // Clear of the raised Add button.
        ? 56
        : hasBottom
            ? 24
            : 32 + bottomInset;

    Widget scroll = CustomScrollView(
      controller: widget.controller,
      physics: widget.onRefresh == null
          ? null
          : const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: topInset)),
        if (widget.title != null) SliverToBoxAdapter(child: _header()),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.side, 12, AppSpace.side, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: widget.children,
            ),
          ),
        ),
        for (final s in widget.slivers)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.side),
            sliver: s,
          ),
        SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
      ],
    );
    if (widget.onRefresh != null) {
      scroll = RefreshIndicator(
        color: AppColors.accent,
        backgroundColor: AppColors.raised,
        elevation: 0,
        edgeOffset: topInset,
        onRefresh: widget.onRefresh!,
        child: scroll,
      );
    }

    final page = ColoredBox(
      color: AppColors.base,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical && n.depth == 0) {
            _offset.value = n.metrics.pixels;
          }
          return false;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
                child: CustomPaint(painter: _GradientPainter(_offset))),
            scroll,
            // Keeps the clock and icons readable over scrolled content.
            if (topInset > 0)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: topInset,
                child: IgnorePointer(
                    child: CustomPaint(painter: _StatusBarPainter(_offset))),
              ),
          ],
        ),
      ),
    );
    if (widget._isTab) return page;
    return Scaffold(
      backgroundColor: AppColors.base,
      body: page,
      // In this slot messages float above it; the padding lifts it over the
      // keyboard, which the slot alone would not.
      bottomNavigationBar: !hasBottom
          ? null
          : Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: widget.footer != null
                  ? PageFooter(child: widget.footer!)
                  : SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppSpace.side, 8, AppSpace.side, 20),
                        child: widget.bottomBar,
                      ),
                    ),
            ),
    );
  }

  Widget _header() {
    if (widget._isTab) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                  header: true,
                  child: Text(widget.title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.title)),
            ),
            Pressable(
              onTap: () => openPage(context, const AdvisorScreen()),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    const Icon(Icons.chat_bubble_outline_rounded,
                        size: 22, color: AppColors.text),
                    const SizedBox(width: 6),
                    Text('Ask',
                        style: AppText.link.copyWith(color: AppColors.text)),
                  ],
                ),
              ),
            ),
            AppIconButton(Icons.settings_outlined,
                label: 'Settings',
                size: 22,
                onTap: () => openPage(context, const SettingsScreen())),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 8, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            if (widget.lead == PageLead.none)
              const SizedBox(width: 16)
            else
              AppIconButton(
                widget.lead == PageLead.close
                    ? Icons.close_rounded
                    : Icons.arrow_back_rounded,
                label: widget.lead == PageLead.close ? 'Close' : 'Back',
                onTap: widget.onLead ?? () => Navigator.maybePop(context),
              ),
            Expanded(
              child: Semantics(
                  header: true,
                  child: Text(widget.title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.titleSmall)),
            ),
            ...widget.actions,
          ],
        ),
      ),
    );
  }
}

/// Pushes [page] with the app's normal transition.
Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(
        AppRoute(builder: (_) => page, still: !Motion.on(context)));

/// Quick entry, its confirmations and the entry form appear at once.
PageRoute<T> instantRoute<T>(Widget page) => PageRouteBuilder<T>(
      pageBuilder: (_, _, _) => NoMotion(child: page),
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
    );

class PageFooter extends StatelessWidget {
  final Widget child;
  const PageFooter({super.key, required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.base,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: child,
          ),
        ),
      );
}

class _GradientPainter extends CustomPainter {
  final ValueNotifier<double> offset;
  _GradientPainter(this.offset) : super(repaint: offset);

  @override
  void paint(Canvas canvas, Size size) {
    final y = -math.max(0.0, offset.value);
    if (y <= -AppSurface.screenHeight) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, y),
          Offset(0, y + AppSurface.screenHeight),
          AppSurface.screenColors,
          AppSurface.screenStops,
        ),
    );
  }

  @override
  bool shouldRepaint(_GradientPainter old) => old.offset != offset;
}

class _StatusBarPainter extends CustomPainter {
  final ValueNotifier<double> offset;
  _StatusBarPainter(this.offset) : super(repaint: offset);

  @override
  void paint(Canvas canvas, Size size) {
    final t = (offset.value / 16).clamp(0.0, 1.0);
    if (t == 0) return;
    canvas.drawRect(Offset.zero & size,
        Paint()..color = AppColors.base.withValues(alpha: t));
  }

  @override
  bool shouldRepaint(_StatusBarPainter old) => old.offset != offset;
}

/// Home, Insights, the raised Add button, Plan, People.
class AppNavBar extends StatelessWidget {
  final AppTab current;
  final ValueChanged<AppTab> onTab;
  final VoidCallback onAdd;

  const AppNavBar({
    super.key,
    required this.current,
    required this.onTab,
    required this.onAdd,
  });

  static const height = 73.0;

  @override
  Widget build(BuildContext context) {
    Widget tab(AppTab tab, IconData icon, String label) {
      final on = tab == current;
      final color = on ? AppColors.accent : AppColors.muted;
      return Expanded(
        child: Pressable(
          onTap: () => onTab(tab),
          selected: on,
          child: SizedBox(
            height: 56,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(icon, size: 24, color: color),
                const SizedBox(height: 4),
                Text(label,
                    textScaler: _navScale(context),
                    style: AppText.tiny.copyWith(
                        color: color,
                        fontWeight: on ? FontWeight.w500 : null,
                        fontVariations: on
                            ? const [ui.FontVariation('wght', 500)]
                            : null)),
              ],
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: height + MediaQuery.paddingOf(context).bottom,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.base,
                border: Border(top: BorderSide(color: AppColors.line)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 7, 8, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    tab(AppTab.home, Icons.home_outlined, 'Home'),
                    tab(AppTab.insights, Icons.donut_large_outlined,
                        'Insights'),
                    const Spacer(),
                    tab(AppTab.plan, Icons.event_note_outlined, 'Plan'),
                    tab(AppTab.people, Icons.group_outlined, 'People'),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: -21,
            left: 0,
            right: 0,
            child: Center(
              child: Pressable(
                onTap: onAdd,
                label: 'Add',
                child: SizedBox(
                  width: 68,
                  child: Column(
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: const BoxDecoration(
                            color: AppColors.base, shape: BoxShape.circle),
                        padding: const EdgeInsets.all(6),
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                              color: AppColors.accent, shape: BoxShape.circle),
                          child: Icon(Icons.add_rounded,
                              size: 28, color: AppColors.onAccent),
                        ),
                      ),
                      Text('Add',
                          textScaler: _navScale(context),
                          style: AppText.tiny.copyWith(
                              color: AppColors.text,
                              fontWeight: FontWeight.w500,
                              fontVariations: const [
                                ui.FontVariation('wght', 500)
                              ])),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The bar has a fixed height, so its labels grow less.
  static TextScaler _navScale(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15);
}
