import '../widgets/content_surface.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/stopwatch_provider.dart';
import '../app.dart';
import '../widgets/dial_interface.dart';

class StopwatchScreen extends StatefulWidget {
  const StopwatchScreen({super.key});

  @override
  State<StopwatchScreen> createState() => _StopwatchScreenState();
}

class _StopwatchScreenState extends State<StopwatchScreen> {
  final ScrollController _scrollController = ScrollController();

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        final bottom = _scrollController.position.maxScrollExtent;
        if (MediaQuery.disableAnimationsOf(context)) {
          _scrollController.jumpTo(bottom);
        } else {
          _scrollController.animateTo(
            bottom,
            duration: kMotionFast,
            curve: kCurveOut,
          );
        }
      }
    });
  }

  String _formatDuration(Duration d) {
    final cents = (d.inMilliseconds ~/ 10) % 100;
    final seconds = d.inSeconds % 60;
    final minutes = d.inMinutes % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}.${cents.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<StopwatchProvider>(
      builder: (context, provider, _) {
        final laps = provider.laps;
        final displayLaps = laps.length > 10
            ? laps.sublist(laps.length - 10)
            : laps;
        final bestIndex = provider.bestLapIndex;

        return Scaffold(
          bottomNavigationBar: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(
              kSpace5,
              kSpace2,
              kSpace5,
              kSpace3,
            ),
            child: _ControlButtons(provider: provider, onLap: _scrollToBottom),
          ),
          body: SafeArea(
            child: ListView(
              controller: _scrollController,
              padding: kDialScreenPadding,
              children: [
                const DialHeading('秒表计次'),
                const SizedBox(height: kSpace4),
                DialPlate(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        switch (provider.state) {
                          StopwatchState.idle => '待开始',
                          StopwatchState.running => '计时中',
                          StopwatchState.paused => '已停止',
                        },
                        style: const TextStyle(
                          color: kDialMark,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      DialReadout(provider.formattedTime, size: 37),
                    ],
                  ),
                ),
                const SizedBox(height: kSpace5),
                const DialHeading('计次记录'),
                const SizedBox(height: kSpace2),
                _LapList(
                  laps: displayLaps,
                  bestIndex: bestIndex,
                  totalLapCount: laps.length,
                  formatDuration: _formatDuration,
                  isIdle: provider.state == StopwatchState.idle,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LapList extends StatelessWidget {
  final List<Lap> laps;
  final int bestIndex;
  final int totalLapCount;
  final String Function(Duration) formatDuration;
  final bool isIdle;

  const _LapList({
    required this.laps,
    required this.bestIndex,
    required this.totalLapCount,
    required this.formatDuration,
    required this.isIdle,
  });

  @override
  Widget build(BuildContext context) {
    if (laps.isEmpty) {
      return Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.all(kSpace4),
        decoration: contentSurfaceDecoration(context, radius: kRadiusLg, borderWidth: 1),
        child: Text(
          isIdle ? '点击「开始」开始计时' : '计次记录将显示在这里',
          style: const TextStyle(fontSize: 14, color: kBrandTextSecondary),
        ),
      );
    }

    return Container(
      decoration: contentSurfaceDecoration(
        context, radius: kRadiusLg, borderWidth: 1,
      ),
      child: ListView.separated(
        primary: false,
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: laps.length,
        separatorBuilder: (_, i) =>
            const Divider(height: 1, color: kBrandOutlineVariant),
        itemBuilder: (context, index) {
          final lap = laps[index];
          final isEven = index.isEven;
          final isBest = lap.index - 1 == bestIndex && laps.length > 1;

          return Container(
            color: isEven ? Colors.white : kBrandSurfaceAlt,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Wrap(
              spacing: kSpace3,
              runSpacing: kSpace1,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  isBest ? '计次 ${lap.index} · 最快' : '计次 ${lap.index}',
                  style: const TextStyle(color: kBrandTextSecondary),
                ),
                DialReadout(
                  formatDuration(lap.lapTime),
                  size: 16,
                  color: kBrandTextPrimary,
                ),
                Text(
                  '累计 ${formatDuration(lap.elapsed)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: kBrandTextSecondary,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ControlButtons extends StatelessWidget {
  final StopwatchProvider provider;
  final VoidCallback onLap;

  const _ControlButtons({required this.provider, required this.onLap});

  @override
  Widget build(BuildContext context) {
    final actions = switch (provider.state) {
      StopwatchState.idle => [
        DialAction(
          label: '开始',
          icon: Icons.play_arrow_rounded,
          onPressed: provider.start,
        ),
      ],
      StopwatchState.running => [
        DialAction(
          label: '计次',
          icon: Icons.flag_outlined,
          secondary: true,
          onPressed: () {
            provider.lap();
            onLap();
          },
        ),
        DialAction(
          label: '停止',
          icon: Icons.stop_rounded,
          onPressed: provider.pause,
        ),
      ],
      StopwatchState.paused => [
        DialAction(
          label: '重置',
          icon: Icons.refresh,
          secondary: true,
          onPressed: provider.reset,
        ),
        DialAction(
          label: '继续',
          icon: Icons.play_arrow_rounded,
          onPressed: provider.start,
        ),
      ],
    };
    if (actions.length == 1) {
      return SizedBox(width: double.infinity, child: actions.single);
    }
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: kSpace3,
      runSpacing: kSpace3,
      children: actions,
    );
  }
}
