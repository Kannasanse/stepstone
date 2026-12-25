// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_tracker/widgets/ai_response_content.dart';

void main() {
  testWidgets('renders Gemini markdown as readable styled content',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AiResponseContent(
            text: '''
### Spending Overview
* **12-Month Total:** 521.00 INR
* **Active Months:** 2 out of 12

---

### Month-to-Month Trends
* Spending increased by **121.00 INR**.
''',
          ),
        ),
      ),
    );

    expect(find.text('Spending Overview'), findsOneWidget);
    expect(find.text('Month-to-Month Trends'), findsOneWidget);
    final visibleText = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((widget) => widget.text.toPlainText())
        .join('\n');
    expect(visibleText, contains('12-Month Total: 521.00 INR'));
    expect(visibleText, contains('Spending increased by 121.00 INR.'));
    expect(visibleText, isNot(contains('###')));
    expect(visibleText, isNot(contains('**')));
    expect(visibleText, isNot(contains('---')));
  });
}
