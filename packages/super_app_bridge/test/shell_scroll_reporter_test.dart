import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_bridge/super_app_bridge.dart';

class _FakeShell extends Fake implements ShellService {
  final offsets = <double>[];

  @override
  void reportScrollOffset(double pixels) => offsets.add(pixels);
}

Widget _page(String label) => Scaffold(
  body: ListView(
    children: [
      for (var i = 0; i < 50; i++) SizedBox(height: 80, child: Text('$label $i')),
    ],
  ),
);

void main() {
  testWidgets('reports scrolling and the visible page after push / pop', (
    tester,
  ) async {
    final shell = _FakeShell();
    final reporter = ShellScrollReporter(shell);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [reporter],
        builder: (context, child) => reporter.wrap(child!),
        home: _page('home'),
      ),
    );
    await tester.pumpAndSettle();
    expect(shell.offsets.last, 0);

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final homeOffset = shell.offsets.last;
    expect(homeOffset, greaterThan(0));

    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => _page('details')),
    );
    await tester.pumpAndSettle();
    expect(shell.offsets.last, 0);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(shell.offsets.last, homeOffset);
  });

  testWidgets('ignores horizontal scrolling', (tester) async {
    final shell = _FakeShell();
    final reporter = ShellScrollReporter(shell);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => reporter.wrap(child!),
        home: Scaffold(
          body: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < 20; i++) const SizedBox(width: 200),
            ],
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(shell.offsets, isEmpty);
  });
}
