import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/data/puzzle_repository.dart';
import 'package:sudoku/game/sudoku_logic.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('W-Wing은 두 날개를 모두 보는 칸에서만 공통 후보를 지운다', () {
    final c = {
      for (var i = 0; i < 81; i++) i: {1, 2, 3, 4, 5, 6, 7, 8, 9},
    };
    c[0] = {1, 2};
    c[40] = {1, 2};
    for (final i in [19, 20, 21, 23, 24, 25, 26]) {
      c[i]!.remove(1);
    }
    final step = AdvancedHintEngine.find(c)!;
    expect(step.technique, startsWith('W-Wing'));
    expect(step.removals, {4: {2}, 36: {2}});
  });

  test('연쇄 모순으로 두 후보 중 하나를 확정하고 막히면 한 칸 공개를 제안한다', () {
    const solution = '123456789';
    final hint = SudokuLogic.forcingHint({
      0: {1, 2},
      1: {2, 3},
      2: {2, 3},
    }, solution)!;
    expect(hint.technique, contains('모순'));
    expect(hint.number, 1);
    final fallback = SudokuLogic.forcingHint({
      0: {1, 2, 3},
    }, solution)!;
    expect(fallback.technique, contains('공개'));
    expect(fallback.number, 1);
  });

  test('직접 지운 메모는 반복하지 않고 남은 메모에서 다음 힌트를 찾는다', () async {
    final puzzles = (await PuzzleRepository().load(
      PuzzleDifficulty.master,
    )).take(5);
    var removalCount = 0;
    for (final puzzle in puzzles) {
      final board = puzzle.puzzle.split('').map(int.parse).toList();
      final solution = puzzle.solution.split('').map(int.parse).toList();
      final initial = SudokuLogic.candidates(board);
      final notes = List.generate(81, (i) => {...?initial[i]});
      final eliminated = List.generate(81, (_) => <int>{});
      for (var turn = 0; turn < 300 && board.contains(0); turn++) {
        final hint = SudokuLogic.findForNotes(
          board,
          notes: notes,
          eliminated: eliminated,
        );
        if (hint == null) break;
        expect(eliminated.every((set) => set.isEmpty), isTrue);
        if (hint.cell != null) {
          expect(hint.number, solution[hint.cell!]);
          board[hint.cell!] = hint.number!;
          notes[hint.cell!].clear();
          for (final peer in SudokuLogic.peers(hint.cell!)) {
            notes[peer].remove(hint.number);
          }
        } else {
          removalCount++;
          expect(hint.removals, isNotEmpty);
          for (final entry in hint.removals.entries) {
            expect(notes[entry.key].containsAll(entry.value), isTrue);
            expect(entry.value.contains(solution[entry.key]), isFalse);
            notes[entry.key].removeAll(entry.value);
          }
        }
      }
    }
    expect(removalCount, greaterThan(0));
  });

  test('불완전한 메모를 유일 후보로 오해하지 않고 빈 메모는 기존 힌트를 사용한다', () {
    final board = List.filled(81, 0);
    final notes = List.generate(81, (_) => <int>{});
    notes[0] = {2};
    expect(SudokuLogic.findForNotes(board, notes: notes), isNull);
    expect(notes[0], {2});
    board.setRange(1, 9, [2, 3, 4, 5, 6, 7, 8, 9]);
    notes[0].clear();
    final hint = SudokuLogic.findForNotes(board, notes: notes)!;
    expect(hint.cell, 0);
    expect(hint.number, 1);
  });

  test('전문가와 마스터 문제에서 힌트가 정답 후보를 제거하지 않는다', () async {
    final repository = PuzzleRepository();
    final puzzles = <SudokuPuzzle>[
      ...(await repository.load(PuzzleDifficulty.expert)).take(10),
      ...(await repository.load(PuzzleDifficulty.master)).take(10),
    ];
    var advancedHints = 0;
    final techniques = <String>{};

    for (final puzzle in puzzles) {
      final board = puzzle.puzzle.split('').map(int.parse).toList();
      final solution = puzzle.solution.split('').map(int.parse).toList();
      final eliminated = List.generate(81, (_) => <int>{});
      for (var step = 0; step < 500 && board.contains(0); step++) {
        final hint = SudokuLogic.find(board, eliminated: eliminated);
        if (hint == null) break;
        techniques.add(hint.technique);
        if (!hint.technique.contains('Single') &&
            !hint.technique.contains('Locked') &&
            !hint.technique.contains('Naked Pair') &&
            !hint.technique.contains('X-Wing')) {
          advancedHints++;
        }
        if (hint.cell != null) {
          expect(
            hint.number,
            solution[hint.cell!],
            reason: '${puzzle.id}: ${hint.technique}이 잘못된 숫자를 확정했습니다.',
          );
          board[hint.cell!] = hint.number!;
          eliminated[hint.cell!].clear();
        } else {
          var changed = false;
          for (final removal in hint.removals.entries) {
            for (final number in removal.value) {
              expect(
                number,
                isNot(solution[removal.key]),
                reason: '${puzzle.id}: ${hint.technique}이 정답 후보를 제거했습니다.',
              );
              changed = eliminated[removal.key].add(number) || changed;
            }
          }
          expect(changed, isTrue, reason: '같은 후보 제거 힌트가 반복되었습니다.');
        }
      }
    }

    expect(techniques.any((t) => t.startsWith('AIC')), isTrue);
    expect(advancedHints, greaterThan(0));
    expect(techniques.length, greaterThanOrEqualTo(5));
  });
}
