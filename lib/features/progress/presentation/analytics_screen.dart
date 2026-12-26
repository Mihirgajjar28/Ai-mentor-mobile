import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/stitch_widgets.dart';
import '../../../../core/widgets/system_bars.dart';
import '../../../../l10n/safe_localizations.dart';
import '../models/progress_models.dart';
import '../providers/progress_provider.dart';

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  String _rangePreset = '7d';

  Future<void> _refresh() async {
    ref.invalidate(analyticsProvider);
    ref.invalidate(calendarTasksProvider);
    await Future.wait([
      ref.read(analyticsProvider.future),
      ref.read(calendarTasksProvider.future),
    ]);
  }

  Future<void> _openLogSessionSheet() async {
    final hoursController = TextEditingController(text: '1.0');
    await showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => Material3SheetScaffold(
        title: 'Log Study Session',
        subtitle: 'Track manual offline or review study hours',
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: TextField(
            controller: hoursController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Hours studied',
              hintText: 'e.g. 1.5',
            ),
          ),
        ),
        footer: Material3SheetFooter(
          cancelLabel: 'Cancel',
          onCancel: () => Navigator.pop(sheetCtx),
          confirmLabel: 'Save Session',
          onConfirm: () async {
            final hours = double.tryParse(hoursController.text.trim());
            if (hours == null || hours <= 0) return;
            Navigator.pop(sheetCtx);
            try {
              await ref
                  .read(progressRepositoryProvider)
                  .recordStudySession(hours: hours);
              ref.invalidate(analyticsProvider);
            } on ApiException catch (e) {
              if (!mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          },
        ),
      ),
    );
    hoursController.dispose();
  }

  Future<void> _openTaskSheet([CalendarTaskModel? existing]) async {
    final textController = TextEditingController(text: existing?.text ?? '');
    var selectedDate =
        existing?.date ?? DateFormat('yyyy-MM-dd').format(DateTime.now());
    var selectedStatus = existing?.status ?? 'Upcoming';

    await showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Material3SheetScaffold(
          title: existing == null
              ? context.l10n.addStudyTask
              : context.l10n.editStudyTask,
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                 _ControllerDisposer(
                  controller: textController,
                  child: TextField(
                    controller: textController,
                    decoration: const InputDecoration(
                      labelText: 'Task goal',
                      hintText: 'e.g. Finish Neural Networks Module 2',
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (existing == null) ...[
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate:
                            DateTime.tryParse(selectedDate) ?? DateTime.now(),
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 30),
                        ),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setSheetState(() {
                          selectedDate = DateFormat('yyyy-MM-dd')
                              .format(picked);
                        });
                      }
                    },
                    icon: const Icon(LucideIcons.calendar, size: 16),
                    label: Text('Date: $selectedDate'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                BottomSheetPickerField<String>(
                  label: 'Status',
                  value: selectedStatus,
                  options: const [
                    SheetPickerOption(value: 'Upcoming', label: 'Upcoming'),
                    SheetPickerOption(value: 'Ongoing', label: 'Ongoing'),
                    SheetPickerOption(value: 'Completed', label: 'Completed'),
                  ],
                  onChanged: (v) => setSheetState(() => selectedStatus = v),
                ),
              ],
            ),
          ),
          footer: Material3SheetFooter(
            cancelLabel: context.l10n.cancel,
            onCancel: () => Navigator.pop(sheetCtx),
            confirmLabel: existing == null
                ? context.l10n.addTask
                : context.l10n.saveChanges,
            onConfirm: () async {
              final text = textController.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(sheetCtx);
              final repo = ref.read(progressRepositoryProvider);
              try {
                if (existing == null) {
                  await repo.createCalendarTask(
                    date: selectedDate,
                    text: text,
                    status: selectedStatus,
                  );
                } else {
                  await repo.updateCalendarTask(
                    id: existing.id,
                    text: text,
                    status: selectedStatus,
                  );
                }
                ref.invalidate(calendarTasksProvider);
              } on ApiException catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ),
      ),
    );
   
  }
  Future<void> _toggleTaskStatus(CalendarTaskModel task) async {
    final next = task.status == 'Completed' ? 'Upcoming' : 'Completed';
    try {
      await ref
          .read(progressRepositoryProvider)
          .updateCalendarTask(id: task.id, status: next);
      if (!mounted) return;
      ref.invalidate(calendarTasksProvider);
    } on ApiException catch (e) {
      _showError(e.message);
    } catch (e, st) {
      debugPrint('Failed to update task: $e\n$st');
      _showError('Could not update the task. Please try again.');
    }
  }

  Future<void> _deleteTask(CalendarTaskModel task) async {
    try {
      await ref.read(progressRepositoryProvider).deleteCalendarTask(task.id);
      if (!mounted) return;
      ref.invalidate(calendarTasksProvider);
    } on ApiException catch (e) {
      _showError(e.message);
    } catch (e, st) {
      debugPrint('Failed to delete task: $e\n$st');
      _showError('Could not delete the task. Please try again.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
  @override
  Widget build(BuildContext context) {
    final analyticsAsync = ref.watch(analyticsProvider);
    final tasksAsync = ref.watch(calendarTasksProvider);
    final colors = context.appColors;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.lg,
        title: Text(context.l10n.progressTitle),
        actions: [
          IconButton(
            tooltip: 'Log study session',
            onPressed: _openLogSessionSheet,
            icon: const Icon(LucideIcons.clockPlus, size: 20),
          ),
          IconButton(
            tooltip: 'Watched videos',
            onPressed: () => context.push('/watched-videos'),
            icon: const Icon(LucideIcons.history, size: 20),
          ),
          IconButton(
            tooltip: 'Certificates',
            onPressed: () => context.push('/certificates'),
            icon: const Icon(LucideIcons.award, size: 20),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: ScreenInsets.tabListPadding(context),
            children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: '7d', label: Text(context.l10n.days7)),
                  ButtonSegment(value: '30d', label: Text(context.l10n.days30)),
                  ButtonSegment(
                    value: 'month',
                    label: Text(context.l10n.thisMonth),
                  ),
                ],
                selected: {_rangePreset},
                onSelectionChanged: (s) =>
                    setState(() => _rangePreset = s.first),
              ),
              const SizedBox(height: AppSpacing.lg),
              analyticsAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (err, _) => ErrorRetryView(
                  compact: true,
                  message: err.toString(),
                  onRetry: () => ref.invalidate(analyticsProvider),
                ),
                data: (analytics) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _MetricTile(
                            label: 'Total Hours',
                            value: analytics.totalHours.toStringAsFixed(1),
                            icon: LucideIcons.clock,
                            color: colors.brandTeal,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: _MetricTile(
                            label: 'Days Studied',
                            value: '${analytics.daysStudied}',
                            icon: LucideIcons.flame,
                            color: colors.streak,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricTile(
                            label: 'Avg Score',
                            value: '${analytics.avgMarks.toStringAsFixed(0)}%',
                            icon: LucideIcons.target,
                            color: colors.actionBlue,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: _MetricTile(
                            label: 'Attendance',
                            value:
                                '${analytics.attendance.toStringAsFixed(0)}%',
                            icon: LucideIcons.calendarCheck,
                            color: colors.success,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SessionsChartCard(
                      sessions: analytics.studySessions,
                      preset: _rangePreset,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Study Calendar Planner',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton.icon(
                    onPressed: () => _openTaskSheet(),
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: Text(context.l10n.addTask),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              tasksAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (err, _) => ErrorRetryView(
                  compact: true,
                  message: err.toString(),
                  onRetry: () => ref.invalidate(calendarTasksProvider),
                ),
                data: (tasks) {
                  if (tasks.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Text(
                          'No scheduled study tasks yet. Tap "Add Task" to plan your week.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colors.textMuted),
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: tasks.map((task) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: ListTile(
                          leading: IconButton(
                            onPressed: () => _toggleTaskStatus(task),
                            icon: Icon(
                              task.status == 'Completed'
                                  ? LucideIcons.circleCheck
                                  : LucideIcons.circle,
                              color: task.status == 'Completed'
                                  ? colors.success
                                  : colors.textMuted,
                            ),
                          ),
                          title: Text(
                            task.text,
                            style: TextStyle(
                              decoration: task.status == 'Completed'
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          subtitle: Text('${task.date} · ${task.status}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => _openTaskSheet(task),
                                icon: const Icon(LucideIcons.pencil, size: 18),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => _deleteTask(task),
                                icon: Icon(
                                  LucideIcons.trash2,
                                  size: 18,
                                  color: colors.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(value, style: Theme.of(context).textTheme.headlineMedium),
          ],
        ),
      ),
    );
  }
}

class _SessionsChartCard extends StatelessWidget {
  const _SessionsChartCard({required this.sessions, required this.preset});

  final List<StudySessionPoint> sessions;
  final String preset;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = switch (preset) {
      '7d' => 7,
      '30d' => 30,
      'month' => DateTime(now.year, now.month + 1, 0).day,
      _ => 7,
    };
    final barWidth = switch (preset) {
      '7d' => 18.0,
      '30d' || 'month' => 7.0,
      _ => 18.0,
    };
    final buckets = List<double>.filled(days, 0);

    for (final s in sessions) {
      if (preset == 'month') {
        if (s.date.year != now.year || s.date.month != now.month) {
          continue;
        }
        final dayIndex = s.date.day - 1;
        if (dayIndex >= 0 && dayIndex < days) {
          buckets[dayIndex] += s.hours;
        }
        continue;
      }
      final diff = today
          .difference(DateTime(s.date.year, s.date.month, s.date.day))
          .inDays;
      if (diff >= 0 && diff < days) {
        buckets[days - 1 - diff] += s.hours;
      }
    }

    final maxVal = buckets.reduce((a, b) => a > b ? a : b);
    final maxY = maxVal < 2 ? 2.0 : (maxVal + 1).ceilToDouble();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Study Consistency',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              height: 160,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (v, _) => Text(
                          '${v.toInt()}h',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                  ),
                  barGroups: List.generate(days, (i) {
                    return BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: buckets[i],
                          width: barWidth,
                          color: colors.actionBlue,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(5),
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
class _ControllerDisposer extends StatefulWidget {
  const _ControllerDisposer({required this.controller, required this.child});

  final TextEditingController controller;
  final Widget child;

  @override
  State<_ControllerDisposer> createState() => _ControllerDisposerState();
}

class _ControllerDisposerState extends State<_ControllerDisposer> {
  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}