import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/schedule_provider.dart';
import '../widgets/week_schedule_calendar.dart';
import '../widgets/content_surface.dart';
import '../widgets/dial_interface.dart';
import '../app.dart';

/// Schedule screen showing a monthly calendar with 单休/双休 week types.
///
/// Features:
/// - Month navigation with left/right arrows
/// - Weekly calendar grid showing week type badges
/// - Legend explaining color meanings
/// - Tap any week row to toggle its type
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late int _currentYear;
  late int _currentMonth;

  static const _orange = kBrandCopper;
  static const _green = kSemanticSuccess;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _currentYear = now.year;
    _currentMonth = now.month;
    // Load overrides once in initState so we never call loadOverrides()
    // inside the Consumer builder (which would cause re-entrant builds).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<ScheduleProvider>();
      if (!provider.loaded) {
        provider.loadOverrides();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Consumer<ScheduleProvider>(
        builder: (context, provider, _) {
          if (!provider.loaded) {
            return const Center(child: CircularProgressIndicator());
          }

          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.only(bottom: kSpace4),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    kSpace5,
                    kSpace3,
                    kSpace5,
                    kSpace3,
                  ),
                  child: DialHeading('工作与休息', detail: '日程概览'),
                ),
                _buildMonthNavigation(),
                const SizedBox(height: kSpace4),
                WeekScheduleCalendar(
                  year: _currentYear,
                  month: _currentMonth,
                  provider: provider,
                ),
                const SizedBox(height: kSpace3),
                _buildLegend(),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMonthNavigation() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kSpace5),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: kSpace2,
          vertical: kSpace1,
        ),
        decoration: contentSurfaceDecoration(
          context,
          radius: kRadiusLg,
          borderWidth: 1,
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: '上个月',
              onPressed: _goToPreviousMonth,
              icon: const Icon(Icons.chevron_left, size: 28),
              color: kDialLight,
            ),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.center,
                runSpacing: kSpace1,
                children: [
                  DialReadout('$_currentYear年', size: 23),
                  DialReadout('$_currentMonth月', size: 23),
                ],
              ),
            ),
            IconButton(
              tooltip: '下个月',
              onPressed: _goToNextMonth,
              icon: const Icon(Icons.chevron_right, size: 28),
              color: kDialLight,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegend() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kSpace5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: contentSurfaceDecoration(
          context,
          radius: kRadiusMd,
          borderWidth: 1,
        ),
        child: Column(
          children: [
            _legendItem(color: _orange, label: '单休：周六班，周日休'),
            const SizedBox(height: 6),
            _legendItem(color: _green, label: '双休：周六日都休'),
            const SizedBox(height: 8),
            const Text(
              '点击周行可切换单休/双休类型',
              style: TextStyle(fontSize: 12, color: kBrandTextSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendItem({required Color color, required String label}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: kBrandTextSecondary),
          ),
        ),
      ],
    );
  }

  void _goToPreviousMonth() {
    setState(() {
      if (_currentMonth == 1) {
        _currentMonth = 12;
        _currentYear--;
      } else {
        _currentMonth--;
      }
    });
  }

  void _goToNextMonth() {
    setState(() {
      if (_currentMonth == 12) {
        _currentMonth = 1;
        _currentYear++;
      } else {
        _currentMonth++;
      }
    });
  }
}
