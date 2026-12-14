import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/data/puzzle_repository.dart';
import 'package:sudoku/screens/game_page.dart';

final solution = List.generate(
  81,
  (i) => (i ~/ 9 * 3 + i ~/ 27 + i % 9) % 9 + 1,
);

Future<void> game(WidgetTester tester, List<int> givens) async {
  await tester.pumpWidget(
    MaterialApp(
      home: GamePage(
        puzzle: SudokuPuzzle(
          id: 'feedback-test',
          difficulty: PuzzleDifficulty.easy,
          rating: 1,
          puzzle: givens.join(),
          solution: solution.join(),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('cell-0')));
}

Future<void> press(WidgetTester tester, String key) async {
  final button = find.byKey(ValueKey(key));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
}

void main() {
  testWidgets('아이폰 안전 영역에서도 첫 행과 끝 행 및 드래그 위치가 일치한다', (tester) async {
    final view = tester.view;
    view.devicePixelRatio = 3;
    view.physicalSize = const Size(1284, 2778);
    view.padding = const FakeViewPadding(top: 141, bottom: 102);
    addTearDown(view.reset);
    await game(tester, List.filled(81, 0));
    final grid = tester.getRect(find.byType(GridView));
    Rect rect(int i) => tester.getRect(find.byKey(ValueKey('cell-$i')));
    expect(rect(0).top, closeTo(grid.top, 0.01));
    expect(rect(80).bottom, closeTo(grid.bottom, 0.01));
    for (final row in [0, 4, 8]) {
      final first = row * 9;
      await tester.dragFrom(
        rect(first).center,
        rect(first + 2).center - rect(first).center,
      );
      await press(tester, 'note-key-5');
      for (var i = 0; i < 9; i++) {
        final note = tester.widget<Text>(
          find.byKey(ValueKey('note-${i * 9 + 1}-5')),
        );
        expect(note.data, [0, 4, 8].contains(i) && i <= row ? '5' : '');
      }
    }
  });

  testWidgets('작은 화면에서 천천히 세로로 드래그해도 메모할 칸이 선택된다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 667));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await game(tester, List.filled(81, 0));
    final start = tester.getCenter(find.byKey(const ValueKey('cell-0')));
    final gesture = await tester.startGesture(start);
    for (var i = 0; i < 24; i++) {
      await gesture.moveBy(const Offset(0, 5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await press(tester, 'note-key-5');
    for (final i in [0, 9, 18, 27]) {
      expect(tester.widget<Text>(find.byKey(ValueKey('note-$i-5'))).data, '5');
    }
  });

  testWidgets('드래그 메모는 중간 빈칸을 포함하고 충돌과 주어진 칸은 건너뛴다', (tester) async {
    await game(
      tester,
      List.filled(81, 0)
        ..[1] = 2
        ..[9] = 4,
    );
    final start = tester.getCenter(find.byKey(const ValueKey('cell-0')));
    final end = tester.getCenter(find.byKey(const ValueKey('cell-4')));
    await tester.dragFrom(start, end - start);
    await tester.pump();
    String? note(int i, int n) =>
        tester.widget<Text>(find.byKey(ValueKey('note-$i-$n'))).data;
    await press(tester, 'note-key-3');
    for (final i in [0, 2, 3, 4]) {
      expect(note(i, 3), '3');
    }
    await press(tester, 'note-key-4');
    expect(note(0, 4), '');
    expect(note(3, 4), '4');
    await press(tester, 'note-key-3');
    expect(note(2, 3), '');
    expect(note(4, 3), '');
    await tester.pump(const Duration(milliseconds: 500));
  });

  for (final peer in [1, 9, 10]) {
    testWidgets('메모 충돌 차단: 인접 칸 $peer', (tester) async {
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add(call.arguments as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final givens = List.filled(81, 0)..[peer] = solution[peer];
      await game(tester, givens);
      await press(tester, 'note-key-${solution[peer]}');
      expect(
        tester
            .widget<Text>(find.byKey(ValueKey('note-0-${solution[peer]}')))
            .data,
        '',
      );
      expect(find.text('실수 0회'), findsOneWidget);
      expect(calls, ['HapticFeedbackType.heavyImpact']);
      final bg = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('cell-background-0')),
      );
      expect((bg.decoration as BoxDecoration).color, const Color(0xffffb8b0));
      await tester.pump(const Duration(milliseconds: 500));
      final restored = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('cell-background-0')),
      );
      expect(
        (restored.decoration as BoxDecoration).color,
        const Color(0xffaed0e3),
      );
    });
  }

  testWidgets('메모 패드 토글과 숫자 패드는 독립적으로 작동한다', (tester) async {
    await game(tester, List.filled(81, 0));
    await press(tester, 'note-key-2');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('note-0-2'))).data,
      '2',
    );
    await press(tester, 'note-key-2');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('note-0-2'))).data,
      '',
    );
    await press(tester, 'number-key-1');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('value-0'))).data,
      '1',
    );
    expect(find.text('실수 0회'), findsOneWidget);
  });

  for (final kind in ['single', 'row', 'column', 'box', 'number']) {
    testWidgets('$kind 완성 햅틱 횟수', (tester) async {
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add(call.arguments as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final givens = List.generate(81, (i) {
        final include = switch (kind) {
          'row' => i < 9,
          'column' => i % 9 == 0,
          'box' => i ~/ 9 < 3 && i % 9 < 3,
          'number' => solution[i] == 1,
          _ => false,
        };
        return i != 0 && include ? solution[i] : 0;
      });
      await game(tester, givens);
      await press(tester, 'number-key-1');
      await tester.pump(const Duration(milliseconds: 420));
      expect(calls.length, kind == 'single' ? 1 : 3);
      await tester.pump(const Duration(milliseconds: 300));
    });
  }

  testWidgets('작은 화면 큰 글자에서 두 배치 전환 및 메모 입력', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 667);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await game(tester, List.filled(81, 0));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('number-key-1'))).dy,
      greaterThan(tester.getTopLeft(find.byKey(const ValueKey('note-key-1'))).dy),
    );
    await tester.tap(find.byTooltip('게임 설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3×3 나란히'));
    await tester.pump();
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    final note = tester.getTopLeft(find.byKey(const ValueKey('note-key-1')));
    final number = tester.getTopLeft(
      find.byKey(const ValueKey('number-key-1')),
    );
    expect(note.dy, number.dy);
    expect(note.dx, lessThan(number.dx));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('note-key-4'))).dy,
      greaterThan(note.dy),
    );
    await press(tester, 'note-key-2');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('note-0-2'))).data,
      '2',
    );
    expect(tester.takeException(), isNull);
  });
}
