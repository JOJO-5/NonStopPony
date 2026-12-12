import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'alarm_list_screen.dart';
import 'schedule_screen.dart';
import 'timer_screen.dart';
import 'stopwatch_screen.dart';
import 'settings_screen.dart';
import '../app.dart';
import '../widgets/glass_selection.dart';
import '../widgets/content_surface.dart';
import '../widgets/home_glass_background.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;
  double _dockFrom = 0;
  double _dockFlowFrom = 0;
  late final _dockMotion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  double get _dockPosition => lerpDouble(
    _dockFrom,
    _currentIndex.toDouble(),
    kCurveOut.transform(_dockMotion.value),
  )!;

  double get _dockFlow {
    final t = _dockMotion.value;
    final remaining = 1 - t;
    final direction = (_currentIndex - _dockFrom).sign;
    // The deformation peaks early in the travel and settles at the destination.
    return (remaining *
            remaining *
            (_dockFlowFrom * remaining + 6.75 * t * direction))
        .clamp(-1.0, 1.0);
  }

  void _selectTab(int index) {
    if (index == _currentIndex) return;
    final start = _dockPosition;
    final flow = _dockFlow;
    setState(() {
      _dockFrom = start;
      _dockFlowFrom = flow;
      _currentIndex = index;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _dockMotion.value = 1;
    } else {
      _dockMotion.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) && _dockMotion.isAnimating) {
      _dockMotion.value = 1;
    }
  }

  @override
  void dispose() {
    _dockMotion.dispose();
    super.dispose();
  }

  static const _tabs = <_TabEntry>[
    _TabEntry(
      label: '\u95f9\u949f',
      icon: Icons.alarm_rounded,
      activeIcon: Icons.alarm_on_rounded,
    ),
    _TabEntry(
      label: '\u65e5\u7a0b',
      icon: Icons.calendar_month_outlined,
      activeIcon: Icons.calendar_month_rounded,
    ),
    _TabEntry(
      label: '\u8ba1\u65f6',
      icon: Icons.timer_outlined,
      activeIcon: Icons.timer_rounded,
    ),
    _TabEntry(
      label: '\u79d2\u8868',
      icon: Icons.watch_later_outlined,
      activeIcon: Icons.watch_later_rounded,
    ),
    _TabEntry(
      label: '\u8bbe\u7f6e',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
    ),
  ];

  static const _screens = <Widget>[
    GlassScrollRegion(child: AlarmListScreen()),
    ScheduleScreen(),
    GlassScrollRegion(child: TimerScreen()),
    GlassScrollRegion(child: StopwatchScreen()),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    final viewport = MediaQuery.sizeOf(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom + kSpace2;
    final bottomDockSurface = BoxDecoration(
      color: contrast ? kBrandSurface : null,
      borderRadius: BorderRadius.circular(kRadiusPill),
      border: Border.all(
        color: contrast ? kBrandTextSecondary : const Color(0xE6FFFFFF),
      ),
      boxShadow: contrast ? null : kShadowSoft,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!contrast) const HomeGlassBackground(),
          Scaffold(
            // The alarm list reserves the dock inset at the end of its scroll.
            extendBody: _currentIndex == 0,
            backgroundColor: contrast ? kBrandWarmBg : Colors.transparent,
            body: Theme(
              data: Theme.of(context).copyWith(
                scaffoldBackgroundColor: Colors.transparent,
                appBarTheme: Theme.of(context).appBarTheme.copyWith(
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                ),
              ),
              child: IndexedStack(index: _currentIndex, children: _screens),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  kSpace3,
                  0,
                  kSpace3,
                  kSpace2,
                ),
                child: DecoratedBox(
                  decoration: bottomDockSurface,
                  child: Material(
                    type: MaterialType.transparency,
                    borderRadius: BorderRadius.circular(kRadiusPill),
                    clipBehavior: Clip.antiAlias,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final cellWidth = constraints.maxWidth / _tabs.length;
                        final rtl =
                            Directionality.of(context) == TextDirection.rtl;
                        return Stack(
                          children: [
                            if (!contrast)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      RepaintBoundary(
                                        child: AmbientGlassTexture(
                                          viewport: viewport,
                                          left: kSpace3,
                                          bottom: bottomInset,
                                        ),
                                      ),
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            kRadiusXl,
                                          ),
                                          border: Border.all(
                                            color: const Color(0xF5FFFFFF),
                                          ),
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Color.lerp(
                                                const Color(0x99FFFFFF),
                                                const Color(0xCDFFFFFF),
                                                moonlightOf(context),
                                              )!,
                                              Color.lerp(
                                                const Color(0x55F4FEFF),
                                                const Color(0xB5F4FEFF),
                                                moonlightOf(context),
                                              )!,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: AnimatedBuilder(
                                  animation: _dockMotion,
                                  builder: (context, _) {
                                    final position = rtl
                                        ? _tabs.length - 1 - _dockPosition
                                        : _dockPosition;
                                    final flow = contrast
                                        ? 0.0
                                        : rtl
                                        ? -_dockFlow
                                        : _dockFlow;
                                    final extension =
                                        cellWidth * 0.23 * flow.abs();
                                    final width =
                                        cellWidth - kSpace1 + extension;
                                    final center = (position + 0.5) * cellWidth;
                                    final left =
                                        (center -
                                                width / 2 +
                                                extension * 0.23 * flow.sign)
                                            .clamp(
                                              2.0,
                                              constraints.maxWidth - width - 2,
                                            );
                                    final inset = 2 + 1.5 * flow.abs();
                                    return Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        left,
                                        inset,
                                        constraints.maxWidth - left - width,
                                        inset,
                                      ),
                                      child: GlassSelection(flow: flow),
                                    );
                                  },
                                ),
                              ),
                            ),
                            Row(
                              children: List.generate(_tabs.length, (i) {
                                final tab = _tabs[i];
                                final isActive = i == _currentIndex;
                                return _NavItem(
                                  icon: isActive ? tab.activeIcon : tab.icon,
                                  label: tab.label,
                                  isActive: isActive,
                                  onTap: () => _selectTab(i),
                                );
                              }),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        selected: isActive,
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(kRadiusMd),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(
              horizontal: kSpace1,
              vertical: 6,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: isActive ? kBrandCopperDeep : kBrandTextSecondary,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isActive ? kBrandCopperDeep : kBrandTextSecondary,
                    fontSize: 12,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabEntry {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  const _TabEntry({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}
