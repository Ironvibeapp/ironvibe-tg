import 'package:fitness_app/l10n/app_localizations.dart';
import 'package:fitness_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('weekday labels start on Monday, weekends last', () {
    expect(
      ironVibeCalendarWeekdayLabels(const Locale('ru')),
      ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'],
    );
    expect(
      ironVibeCalendarWeekdayLabels(const Locale('en')),
      ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
    );
    expect(ironVibeCalendarWeekdayLabels(const Locale('ru')), hasLength(7));
  });

  test('calendar height follows the week rows', () {
    final february = DateTime(2021, 2);
    expect(ironVibeCalendarWeekRows(february), 4);
    final shortMonth = ironVibeCalendarMonthHeight(
      february,
      kIronVibeCalendarGridWidth,
    );
    expect(shortMonth, lessThan(230));

    final november = DateTime(2026, 11);
    expect(ironVibeCalendarWeekRows(november), 6);
    final tallMonth = ironVibeCalendarMonthHeight(
      november,
      kIronVibeCalendarGridWidth,
    );
    expect(tallMonth, lessThan(320));
    expect(tallMonth, greaterThan(shortMonth));
  });

  testWidgets('weekends and their labels are red, workout days keep a mark', (
    tester,
  ) async {
    final saved = List<WorkoutLog>.of(workoutHistory);
    addTearDown(() => workoutHistory = saved);

    final now = DateTime.now();
    var saturday = 1;
    while (
      DateTime(now.year, now.month, saturday).weekday != DateTime.saturday
    ) {
      saturday++;
    }
    var monday = 1;
    while (DateTime(now.year, now.month, monday).weekday != DateTime.monday) {
      monday++;
    }
    workoutHistory = [
      WorkoutLog(DateTime(now.year, now.month, saturday), []),
    ];

    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ironVibeBuildTheme(Brightness.light),
        home: const CalendarScreen(),
      ),
    );
    await tester.pumpAndSettle();

    final weekend = ironVibeCalendarWeekendColor(IronVibePalette.light);
    expect(tester.widget<Text>(find.text('Сб')).style?.color, weekend);
    expect(tester.widget<Text>(find.text('Вс')).style?.color, weekend);
    expect(
      tester.widget<Text>(find.text('Пн')).style?.color,
      IronVibePalette.light.textPrimary,
    );
    expect(
      tester.widget<Text>(find.text('Пт')).style?.color,
      IronVibePalette.light.textPrimary,
    );

    Text dayText(int day) {
      return tester.widget<Text>(
        find.descendant(
          of: find.byKey(ValueKey(DateTime(now.year, now.month, day))),
          matching: find.text('$day'),
        ),
      );
    }

    expect(dayText(saturday).style?.color, weekend);
    expect(dayText(monday).style?.color, isNot(weekend));

    final mark = find.descendant(
      of: find.byKey(ValueKey(DateTime(now.year, now.month, saturday))),
      matching: find.byWidgetPredicate((widget) {
        final decoration = widget is Container ? widget.decoration : null;
        return decoration is BoxDecoration &&
            decoration.shape == BoxShape.circle &&
            decoration.color == IronVibePalette.light.calendarMark;
      }),
    );
    expect(mark, findsOneWidget);

    final plainMonday = find.descendant(
      of: find.byKey(ValueKey(DateTime(now.year, now.month, monday))),
      matching: find.byWidgetPredicate((widget) {
        final decoration = widget is Container ? widget.decoration : null;
        return decoration is BoxDecoration &&
            decoration.color == IronVibePalette.light.calendarMark;
      }),
    );
    expect(plainMonday, findsNothing);
  });
}
