import 'package:ai_mentor/core/theme/app_theme.dart';
import 'package:ai_mentor/features/progress/models/progress_models.dart';
import 'package:ai_mentor/features/progress/presentation/analytics_screen.dart';
import 'package:ai_mentor/features/progress/providers/progress_provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'AnalyticsScreen renders 7d, 30d, and month bar counts without overflow on 360px viewport',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final firstOfMonth = DateTime(now.year, now.month, 1);
      final lastOfPrevMonth = DateTime(now.year, now.month, 0);
      final totalDaysInMonth = DateTime(now.year, now.month + 1, 0).day;

      final sessions = [
        StudySessionPoint(date: today, hours: 2.5),
        StudySessionPoint(
          date: today.subtract(const Duration(days: 6)),
          hours: 1.0,
        ),
        StudySessionPoint(
          date: today.subtract(const Duration(days: 14)),
          hours: 1.5,
        ),
        StudySessionPoint(
          date: today.subtract(const Duration(days: 29)),
          hours: 3.0,
        ),
        StudySessionPoint(
          date: today.subtract(const Duration(days: 30)),
          hours: 4.0,
        ),
        StudySessionPoint(date: firstOfMonth, hours: 0.5),
        StudySessionPoint(date: lastOfPrevMonth, hours: 5.0),
      ];

      List<double> expectedRollingBuckets(int days) {
        final expected = List<double>.filled(days, 0);
        for (final s in sessions) {
          final diff = today
              .difference(DateTime(s.date.year, s.date.month, s.date.day))
              .inDays;
          if (diff >= 0 && diff < days) {
            expected[days - 1 - diff] += s.hours;
          }
        }
        return expected;
      }

      List<double> expectedMonthBuckets() {
        final expected = List<double>.filled(totalDaysInMonth, 0);
        for (final s in sessions) {
          if (s.date.year == now.year && s.date.month == now.month) {
            expected[s.date.day - 1] += s.hours;
          }
        }
        return expected;
      }

      final analytics = AnalyticsSummary(
        attendance: 90,
        avgMarks: 85,
        dailyHours: 2.5,
        totalCourses: 3,
        completedCourses: 1,
        totalHours: 17.5,
        daysStudied: 6,
        studySessions: sessions,
        certificatesCount: 1,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsProvider.overrideWith((_) async => analytics),
            calendarTasksProvider.overrideWith((_) async => const []),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const AnalyticsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      void expectChartMatches({
        required int expectedCount,
        required double expectedWidth,
        required List<double> expectedBuckets,
      }) {
        expect(tester.takeException(), isNull);

        final chartFinder = find.byType(BarChart);
        expect(chartFinder, findsOneWidget);

        final chart = tester.widget<BarChart>(chartFinder);
        final groups = chart.data.barGroups;
        expect(groups.length, expectedCount);

        for (var i = 0; i < expectedCount; i++) {
          final rod = groups[i].barRods.single;
          expect(rod.width, expectedWidth);
          expect(rod.toY, closeTo(expectedBuckets[i], 0.001));
        }

        final chartWidth = tester.getSize(chartFinder).width;
        const leftAxisReservedSize = 28.0;
        expect(
          expectedCount * expectedWidth,
          lessThanOrEqualTo(chartWidth - leftAxisReservedSize),
        );
      }

      // Default preset: 7 Days
      expectChartMatches(
        expectedCount: 7,
        expectedWidth: 18.0,
        expectedBuckets: expectedRollingBuckets(7),
      );

      // 30 Days preset
      await tester.tap(find.text('30 Days'));
      await tester.pumpAndSettle();
      expectChartMatches(
        expectedCount: 30,
        expectedWidth: 7.0,
        expectedBuckets: expectedRollingBuckets(30),
      );

      // This Month preset
      await tester.tap(find.text('This Month'));
      await tester.pumpAndSettle();
      expectChartMatches(
        expectedCount: totalDaysInMonth,
        expectedWidth: 7.0,
        expectedBuckets: expectedMonthBuckets(),
      );
    },
  );
}
