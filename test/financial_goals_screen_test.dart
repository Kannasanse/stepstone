// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/screens/financial_goals_screen.dart';
import 'package:finance_tracker/services/gemini_ai_service.dart';

void main() {
  testWidgets('creates a goal and tracks a manual savings contribution',
      (tester) async {
    var savedGoals = <FinancialGoal>[];
    await tester.pumpWidget(
      MaterialApp(
        home: FinancialGoalsScreen(
          goals: const [],
          data: FinanceData.initial(),
          service: GeminiAiService(),
          onChanged: (goals) async {
            savedGoals = goals;
            return true;
          },
        ),
      ),
    );

    await tester.tap(find.text('Create a goal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('goal-name')), 'New home');
    await tester.enterText(find.byKey(const ValueKey('goal-amount')), '120000');
    await tester.enterText(find.byKey(const ValueKey('goal-duration')), '12');
    await tester.ensureVisible(
      find.byKey(const ValueKey('save-financial-goal')),
    );
    await tester.tap(find.byKey(const ValueKey('save-financial-goal')));
    await tester.pumpAndSettle();

    expect(savedGoals, hasLength(1));
    expect(savedGoals.single.targetAmount, 120000);
    expect(find.text('New home'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);

    await tester.tap(
      find.byKey(ValueKey('add-goal-contribution-${savedGoals.single.id}')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, '2500');
    await tester.tap(find.text('Save contribution'));
    await tester.pumpAndSettle();

    expect(savedGoals.single.savedAmount, 2500);
    expect(savedGoals.single.progress, closeTo(2500 / 120000, 0.0001));
    expect(find.textContaining('2,500 saved'), findsOneWidget);
  });
}
