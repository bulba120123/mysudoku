import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../data/game_preferences_store.dart';
import '../data/game_save_store.dart';
import '../data/puzzle_repository.dart';
import '../game/game_history.dart';
import '../game/sudoku_logic.dart';
import '../ui/puzzle_difficulty_label.dart';
import '../ui/game_settings_sheet.dart';

class GamePage extends StatefulWidget {
  const GamePage({
    required this.puzzle,
    this.restoredGame,
    this.saveStore,
    this.darkMode = false,
    this.onToggleTheme,
    super.key,
  });

  final SudokuPuzzle puzzle;
  final SavedGame? restoredGame;
  final GameSaveStore? saveStore;
  final bool darkMode;
  final VoidCallback? onToggleTheme;
  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with WidgetsBindingObserver {
  late final List<int> givens;
  late final String solution;
  late List<int> values;
  late List<Set<int>> notes;
  late List<Set<int>> eliminated;
  final undo = <GameSnapshot>[];
  final redo = <GameSnapshot>[];
  Timer? timer;
  Timer? celebrationTimer;
  Timer? rejectionTimer;
  Timer? hapticTimer;
  Set<int> rejectedCells = {};
  bool gridKeypad = false;
  int? selected;
  final group = <int>{};
  Offset? lastPoint;

  void dragTo(Offset point, double width) {
    final previous = lastPoint ?? point;
    lastPoint = point;
    final steps = ((point - previous).distance * 27 / width).ceil().clamp(
      1,
      200,
    );
    for (var k = 0; k <= steps; k++) {
      final pos = Offset.lerp(previous, point, k / steps)!;
      if (!(Offset.zero & Size.square(width)).contains(pos)) continue;
      final i = (pos.dy * 9 / width).floor() * 9 + (pos.dx * 9 / width).floor();
      if (values[i] == 0 && group.add(i)) setState(() {});
    }
  }

  void batchNote(int n) {
    final valid = <int>{}, rejected = <int>{};
    for (final i in group) {
      if (values[i] != 0) continue;
      final conflicts = SudokuLogic.peers(
        i,
      ).where((p) => values[p] == n).toSet();
      if (conflicts.isEmpty || notes[i].contains(n)) {
        valid.add(i);
      } else {
        rejected.addAll({i, ...conflicts});
      }
    }
    if (rejected.isNotEmpty) _rejectNote(rejected);
    if (valid.isEmpty) return;
    final remove = valid.every((i) => notes[i].contains(n));
    remember();
    setState(() {
      for (final i in valid) {
        remove ? notes[i].remove(n) : notes[i].add(n);
      }
    });
    saveGame();
  }

  int seconds = 0, mistakes = 0;
  bool noteMode = false, paused = false, numberFirstMode = false;
  bool autoRemoveNotes = true;
  bool hapticsEnabled = true;
  bool showTimer = true;
  bool animationsEnabled = true;
  int? pickedNumber;
  final preferencesStore = GamePreferencesStore();
  HintStep? hint;
  Set<int> celebrationCells = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    givens = widget.puzzle.puzzle.split('').map(int.parse).toList();
    solution = widget.puzzle.solution;
    final restored = widget.restoredGame;
    values = restored == null ? [...givens] : [...restored.values];
    notes = restored == null
        ? List.generate(81, (_) => <int>{})
        : restored.notes.map((note) => {...note}).toList();
    eliminated = restored == null
        ? List.generate(81, (_) => <int>{})
        : restored.eliminated.map((values) => {...values}).toList();
    seconds = restored?.seconds ?? 0;
    mistakes = restored?.mistakes ?? 0;
    noteMode = restored?.noteMode ?? false;
    numberFirstMode = restored?.numberFirstMode ?? false;
    pickedNumber = restored?.pickedNumber;
    if (restored != null) {
      undo.addAll(restored.undo.map((snapshot) => snapshot.copy()));
      redo.addAll(restored.redo.map((snapshot) => snapshot.copy()));
    }
    if (widget.saveStore != null) {
      loadGamePreferences(preserveNumberFirst: restored != null);
    }
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !paused && !complete) {
        setState(() => seconds++);
        if (seconds % 5 == 0) saveGame();
      }
    });
    if (restored == null) saveGame();
  }

  Future<void> loadGamePreferences({required bool preserveNumberFirst}) async {
    final preferences = await preferencesStore.load();
    if (!mounted) return;
    setState(() {
      if (!preserveNumberFirst) numberFirstMode = preferences.numberFirstMode;
      autoRemoveNotes = preferences.autoRemoveNotes;
      hapticsEnabled = preferences.haptics;
      showTimer = preferences.showTimer;
      animationsEnabled = preferences.animations;
      gridKeypad = preferences.gridKeypad;
    });
  }

  Future<void> saveGamePreferences() {
    if (widget.saveStore == null) return Future.value();
    return preferencesStore.save(
      GamePreferences(
        numberFirstMode: numberFirstMode,
        autoRemoveNotes: autoRemoveNotes,
        haptics: hapticsEnabled,
        showTimer: showTimer,
        animations: animationsEnabled,
        gridKeypad: gridKeypad,
      ),
    );
  }

  @override
  void dispose() {
    saveGame();
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    celebrationTimer?.cancel();
    rejectionTimer?.cancel();
    hapticTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      saveGame();
    }
  }

  Future<void> saveGame() async {
    final store = widget.saveStore;
    if (store == null || complete) return;
    await store.save(
      SavedGame(
        puzzle: widget.puzzle,
        values: [...values],
        notes: notes.map((note) => {...note}).toList(),
        eliminated: eliminated.map((values) => {...values}).toList(),
        seconds: seconds,
        mistakes: mistakes,
        noteMode: noteMode,
        numberFirstMode: numberFirstMode,
        pickedNumber: pickedNumber,
        undo: undo.map((snapshot) => snapshot.copy()).toList(),
        redo: redo.map((snapshot) => snapshot.copy()).toList(),
      ),
    );
  }

  bool get complete => List.generate(
    81,
    (i) => values[i] == int.parse(solution[i]),
  ).every((x) => x);
  GameSnapshot get snap => GameSnapshot(
    [...values],
    notes.map((x) => {...x}).toList(),
    eliminated.map((x) => {...x}).toList(),
  );
  String get clock =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  void remember() {
    undo.add(snap);
    redo.clear();
  }

  void restore(GameSnapshot s) {
    group.clear();
    values = [...s.values];
    notes = s.notes.map((x) => {...x}).toList();
    eliminated = s.eliminated.map((x) => {...x}).toList();
    hint = null;
  }

  void undoMove() {
    if (undo.isEmpty) return;
    setState(() {
      redo.add(snap);
      restore(undo.removeLast());
    });
    saveGame();
  }

  void redoMove() {
    if (redo.isEmpty) return;
    setState(() {
      undo.add(snap);
      restore(redo.removeLast());
    });
    saveGame();
  }

  KeyEventResult handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    const numberKeys = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ];
    const numpadKeys = [
      LogicalKeyboardKey.numpad1,
      LogicalKeyboardKey.numpad2,
      LogicalKeyboardKey.numpad3,
      LogicalKeyboardKey.numpad4,
      LogicalKeyboardKey.numpad5,
      LogicalKeyboardKey.numpad6,
      LogicalKeyboardKey.numpad7,
      LogicalKeyboardKey.numpad8,
      LogicalKeyboardKey.numpad9,
    ];
    var index = numberKeys.indexOf(event.logicalKey);
    if (index < 0) index = numpadKeys.indexOf(event.logicalKey);
    if (index >= 0) {
      pressNumber(index + 1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace ||
        event.logicalKey == LogicalKeyboardKey.delete ||
        event.logicalKey == LogicalKeyboardKey.numpadDecimal) {
      erase();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyN) {
      setState(() => noteMode = !noteMode);
      saveGame();
      return KeyEventResult.handled;
    }
    if (HardwareKeyboard.instance.isControlPressed &&
        event.logicalKey == LogicalKeyboardKey.keyZ) {
      undoMove();
      return KeyEventResult.handled;
    }
    if (HardwareKeyboard.instance.isControlPressed &&
        event.logicalKey == LogicalKeyboardKey.keyY) {
      redoMove();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyH) {
      findHint();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => pickedNumber = null);
      return KeyEventResult.handled;
    }
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -9,
      LogicalKeyboardKey.arrowDown => 9,
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (direction != 0) {
      final current = selected ?? 0;
      var next = current + direction;
      if (direction == -1 && current % 9 == 0) next = current;
      if (direction == 1 && current % 9 == 8) next = current;
      setState(() {
        group.clear();
        selected = next.clamp(0, 80);
      });
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void pressNumber(int number) {
    if (paused) return;
    if (!numberFirstMode) {
      enter(number);
      return;
    }
    if (!noteMode && numberComplete(number)) return;
    setState(() {
      pickedNumber = pickedNumber == number ? null : number;
    });
    saveGame();
  }

  void enter(int n) {
    final cell = selected;
    if (cell == null || givens[cell] != 0 || paused) {
      return;
    }
    if (!noteMode && values[cell] == n) {
      erase();
      return;
    }
    if (noteMode) {
      if (values[cell] != 0) return;
      final conflicts = SudokuLogic.peers(
        cell,
      ).where((p) => values[p] == n).toSet();
      if (!notes[cell].contains(n) && conflicts.isNotEmpty) {
        _rejectNote({cell, ...conflicts});
        return;
      }
    } else if (numberComplete(n)) {
      return;
    }
    remember();
    setState(() {
      hint = null;
      if (noteMode && values[cell] == 0) {
        notes[cell].contains(n) ? notes[cell].remove(n) : notes[cell].add(n);
      } else if (!noteMode) {
        values[cell] = n;
        notes[cell].clear();
        eliminated[cell].clear();
        if (n != int.parse(solution[cell])) {
          mistakes++;
          if (hapticsEnabled) HapticFeedback.heavyImpact();
        }
        if (n == int.parse(solution[cell])) {
          if (autoRemoveNotes) {
            for (final p in SudokuLogic.peers(cell)) {
              notes[p].remove(n);
            }
          }
          if (numberFirstMode && numberComplete(n)) {
            pickedNumber = _nextIncompleteNumber(n);
          }
        }
      }
    });
    if (!noteMode && n == int.parse(solution[cell])) {
      final completedCells = _completedUnitCells(cell);
      if (numberComplete(n)) {
        completedCells.addAll([
          for (var i = 0; i < 81; i++)
            if (values[i] == n) i,
        ]);
      }
      _successHaptics(completedCells.isNotEmpty);
      if (completedCells.isNotEmpty) _celebrate(completedCells);
    }
    finishMove();
  }

  void finishMove() {
    saveGame();
    if (complete) {
      widget.saveStore?.clear();
      showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          icon: TweenAnimationBuilder<double>(
            duration: animationsEnabled
                ? const Duration(milliseconds: 500)
                : Duration.zero,
            tween: Tween(begin: .4, end: 1),
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: const Icon(Icons.auto_awesome, size: 42),
          ),
          title: const Text('완성했습니다!'),
          content: Text('기록 $clock · 실수 $mistakes회'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('보드 보기'),
            ),
          ],
        ),
      );
    }
  }

  Set<int> _completedUnitCells(int cell) {
    final units = SudokuLogic.units.where((unit) => unit.contains(cell));
    final completed = <int>{};
    for (final unit in units) {
      if (unit.every((index) => values[index] == int.parse(solution[index]))) {
        completed.addAll(unit);
      }
    }
    return completed;
  }

  void _celebrate(Set<int> cells) {
    if (!animationsEnabled) return;
    celebrationTimer?.cancel();
    setState(() => celebrationCells = cells);
    celebrationTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(celebrationCells.clear);
    });
  }

  void _successHaptics(bool completedGroup) {
    hapticTimer?.cancel();
    if (!hapticsEnabled) return;
    if (!completedGroup) {
      HapticFeedback.mediumImpact();
      return;
    }
    HapticFeedback.heavyImpact();
    var remaining = 2;
    hapticTimer = Timer.periodic(const Duration(milliseconds: 140), (timer) {
      if (!mounted || !hapticsEnabled || paused) {
        timer.cancel();
        return;
      }
      HapticFeedback.heavyImpact();
      if (--remaining == 0) timer.cancel();
    });
  }

  void _rejectNote(Set<int> cells) {
    if (hapticsEnabled) HapticFeedback.heavyImpact();
    if (!animationsEnabled) return;
    rejectionTimer?.cancel();
    setState(() => rejectedCells = cells);
    rejectionTimer = Timer(const Duration(milliseconds: 450), () {
      if (mounted) setState(rejectedCells.clear);
    });
  }

  void pressPad(int number, {required bool memo}) {
    if (paused) return;
    if (!memo && group.isNotEmpty) {
      setState(group.clear);
    }
    if (group.isNotEmpty && memo) {
      batchNote(number);
      return;
    }
    if (numberFirstMode && noteMode != memo) pickedNumber = null;
    setState(() => noteMode = memo);
    pressNumber(number);
  }

  int? _nextIncompleteNumber(int current) {
    for (var offset = 1; offset <= 9; offset++) {
      final candidate = (current + offset - 1) % 9 + 1;
      if (!numberComplete(candidate)) return candidate;
    }
    return null;
  }

  void tapCell(int cell) {
    setState(() {
      group.clear();
      selected = cell;
      hint = null;
    });
    final number = pickedNumber;
    if (numberFirstMode && number != null && givens[cell] == 0) {
      enter(number);
    }
  }

  void erase() {
    final cell = selected;
    if (cell == null ||
        givens[cell] != 0 ||
        (values[cell] == 0 && notes[cell].isEmpty)) {
      return;
    }
    remember();
    setState(() {
      values[cell] = 0;
      notes[cell].clear();
      eliminated[cell].clear();
      hint = null;
    });
    saveGame();
  }

  bool numberComplete(int number) {
    for (var cell = 0; cell < 81; cell++) {
      if (int.parse(solution[cell]) == number && values[cell] != number) {
        return false;
      }
    }
    return true;
  }

  void fillNotes() {
    if (paused) return;
    remember();
    final candidates = SudokuLogic.candidates(values, eliminated: eliminated);
    setState(() {
      for (var cell = 0; cell < 81; cell++) {
        if (values[cell] == 0) notes[cell] = {...?candidates[cell]};
      }
    });
    saveGame();
  }

  void findHint() {
    group.clear();
    for (var i = 0; i < 81; i++) {
      if (values[i] != 0 && values[i] != int.parse(solution[i])) {
        hint = HintStep('입력 확인', '빨간 숫자가 정답과 다릅니다. 먼저 수정해 주세요.', {i}, {});
        selected = i;
        setState(() {});
        showHint();
        return;
      }
    }
    final found = SudokuLogic.findForNotes(
      values,
      notes: notes,
      eliminated: eliminated,
      solution: solution,
    );
    if (found == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('지원되는 논리 기법으로 다음 단계를 찾지 못했습니다.')),
      );
      return;
    }
    setState(() {
      hint = found;
      selected = found.focus.firstOrNull;
    });
    showHint();
  }

  Future<void> showHint() {
    final step = hint!;
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              step.technique,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(step.text, style: const TextStyle(fontSize: 16, height: 1.5)),
            if (step.text.contains('→'))
              const Text('R은 행, C는 열입니다. ≠는 후보 제외, =는 숫자 확정을 뜻합니다.'),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('직접 풀기'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: step.canApply
                        ? () {
                            Navigator.pop(sheetContext);
                            applyHint();
                          }
                        : null,
                    child: const Text('적용'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void applyHint() {
    final h = hint!;
    remember();
    setState(() {
      if (h.cell != null) {
        values[h.cell!] = h.number!;
        notes[h.cell!].clear();
        eliminated[h.cell!].clear();
        for (final p in SudokuLogic.peers(h.cell!)) {
          notes[p].remove(h.number);
        }
      } else {
        for (final e in h.removals.entries) {
          notes[e.key].removeAll(e.value);
          eliminated[e.key].addAll(e.value);
        }
      }
      hint = null;
    });
    finishMove();
  }

  Future<void> showGameSettings() => showGameSettingsSheet(
    context: context,
    preferences: GamePreferences(
      numberFirstMode: numberFirstMode,
      autoRemoveNotes: autoRemoveNotes,
      haptics: hapticsEnabled,
      showTimer: showTimer,
      animations: animationsEnabled,
      gridKeypad: gridKeypad,
    ),
    onToggleTheme: widget.onToggleTheme,
    onChanged: (preferences) {
      setState(() {
        numberFirstMode = preferences.numberFirstMode;
        if (!numberFirstMode) pickedNumber = null;
        autoRemoveNotes = preferences.autoRemoveNotes;
        hapticsEnabled = preferences.haptics;
        showTimer = preferences.showTimer;
        animationsEnabled = preferences.animations;
        gridKeypad = preferences.gridKeypad;
      });
      saveGame();
      saveGamePreferences();
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Focus(
      autofocus: true,
      onKeyEvent: handleKey,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                children: [
                  header(),
                  const SizedBox(height: 12),
                  board(),
                  const SizedBox(height: 22),
                  toolbar(),
                  const SizedBox(height: 18),
                  numberPad(),
                  const SizedBox(height: 22),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Sudoku Exchange · 오프라인 문제',
                      style: TextStyle(color: Color(0xff8a8f94), fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget header() => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 480;
      final density = compact ? VisualDensity.compact : VisualDensity.standard;
      return Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Row(
          children: [
            IconButton(
              tooltip: '홈으로',
              visualDensity: density,
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '스도쿠',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 18 : 25,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    compact
                        ? widget.puzzle.difficulty.label
                        : '${widget.puzzle.difficulty.label} · ${widget.puzzle.id.substring(0, 6)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: compact ? 11 : 14,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  showTimer ? clock : '',
                  semanticsLabel: showTimer ? '경과 시간 $clock' : '타이머 숨김',
                  style: TextStyle(
                    fontSize: compact ? 14 : 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '실수 $mistakes회',
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xffff8f89)
                        : const Color(0xffb4514a),
                    fontSize: compact ? 10 : 13,
                  ),
                ),
              ],
            ),
            IconButton(
              tooltip: '게임 설정',
              visualDensity: density,
              onPressed: showGameSettings,
              icon: const Icon(Icons.tune_rounded),
            ),
            IconButton(
              tooltip: paused ? '계속하기' : '일시 정지',
              visualDensity: density,
              onPressed: () {
                setState(() => paused = !paused);
                saveGame();
              },
              icon: Icon(
                paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget board() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              color: dark ? const Color(0xff141e2b) : Colors.white,
              border: Border.all(
                color: dark ? const Color(0xff91a8ba) : const Color(0xff17324d),
                width: 2.5,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x16000000),
                  blurRadius: 16,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                gestureSettings: const DeviceGestureSettings(touchSlop: 6),
              ),
              child: LayoutBuilder(
                builder: (context, bounds) => GestureDetector(
                  dragStartBehavior: DragStartBehavior.down,
                  onPanStart: paused
                      ? null
                      : (d) {
                          setState(() {
                            group.clear();
                            selected = pickedNumber = null;
                            hint = null;
                            lastPoint = null;
                          });
                          dragTo(d.localPosition, bounds.maxWidth);
                        },
                  onPanUpdate: paused
                      ? null
                      : (d) => dragTo(d.localPosition, bounds.maxWidth),
                  child: GridView.builder(
                    padding: EdgeInsets.zero,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 9,
                        ),
                    itemCount: 81,
                    itemBuilder: (_, i) => cell(i),
                  ),
                ),
              ),
            ),
          ),
          if (paused)
            Positioned.fill(
              child: ColoredBox(
                color: dark ? const Color(0xff080c12) : const Color(0xfff7f5ef),
                child: Center(
                  child: FilledButton.icon(
                    onPressed: () => setState(() => paused = false),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('계속하기'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget cell(int i) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final r = i ~/ 9,
        c = i % 9,
        sr = selected == null ? -1 : selected! ~/ 9,
        sc = selected == null ? -1 : selected! % 9;
    final sameUnit =
        selected != null &&
        (r == sr || c == sc || (r ~/ 3 == sr ~/ 3 && c ~/ 3 == sc ~/ 3));
    final selectedValue = selected == null ? 0 : values[selected!];
    Color bg = sameUnit
        ? (dark ? const Color(0xff253b52) : const Color(0xffeaf0f4))
        : (dark ? const Color(0xff141e2b) : Colors.white);
    if (selectedValue != 0 && values[i] == selectedValue) {
      bg = dark ? const Color(0xff244e73) : const Color(0xffd6e5ee);
    }
    if (celebrationCells.contains(i)) {
      bg = dark ? const Color(0xff285c48) : const Color(0xffccebdc);
    }
    if (hint?.affected.contains(i) ?? false) {
      bg = dark ? const Color(0xff704d2b) : const Color(0xffffe4c4);
    }
    if (hint?.focus.contains(i) ?? false) {
      bg = dark ? const Color(0xff765f22) : const Color(0xffffd77a);
    }
    if (selected == i || group.contains(i)) {
      bg = dark ? const Color(0xff225f8a) : const Color(0xffaed0e3);
    }
    if (rejectedCells.contains(i)) {
      bg = dark ? const Color(0xff813b46) : const Color(0xffffb8b0);
    }
    final value = values[i],
        wrong = value != 0 && value != int.parse(solution[i]);
    final description = value != 0
        ? '${givens[i] != 0 ? '주어진 숫자' : '입력 숫자'} $value${wrong ? ', 오답' : ''}'
        : notes[i].isEmpty
        ? '빈칸'
        : '후보 ${notes[i].toList()..sort()}';
    return Semantics(
      key: ValueKey('semantics-cell-$i'),
      label: '${r + 1}행 ${c + 1}열, $description',
      button: true,
      selected: selected == i || group.contains(i),
      child: InkWell(
        key: ValueKey('cell-$i'),
        onTap: () => tapCell(i),
        child: AnimatedContainer(
          duration: animationsEnabled
              ? const Duration(milliseconds: 160)
              : Duration.zero,
          key: ValueKey('cell-background-$i'),
          decoration: BoxDecoration(
            color: bg,
            border: Border(
              right: BorderSide(
                color: dark ? const Color(0xff91a8bd) : const Color(0xff75818b),
                width: c == 2 || c == 5 ? 2 : (c == 8 ? 0 : .45),
              ),
              bottom: BorderSide(
                color: dark ? const Color(0xff91a8bd) : const Color(0xff75818b),
                width: r == 2 || r == 5 ? 2 : (r == 8 ? 0 : .45),
              ),
            ),
          ),
          child: value != 0
              ? Center(
                  child: Text(
                    key: ValueKey('value-$i'),
                    '$value',
                    style: TextStyle(
                      fontSize: 24,
                      decoration: wrong ? TextDecoration.underline : null,
                      decorationThickness: wrong ? 2.5 : null,
                      fontWeight: givens[i] != 0
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: wrong
                          ? (dark
                                ? const Color(0xffff8f89)
                                : const Color(0xffc43d36))
                          : (selectedValue != 0 && value == selectedValue
                                ? (dark
                                      ? const Color(0xff8ed6ff)
                                      : const Color(0xff005d91))
                                : givens[i] != 0
                                ? (dark
                                      ? const Color(0xffeef4f7)
                                      : const Color(0xff202a33))
                                : (dark
                                      ? const Color(0xff73c8f5)
                                      : const Color(0xff2073a5))),
                    ),
                  ),
                )
              : noteGrid(i, selectedValue, dark),
        ),
      ),
    );
  }

  Widget noteGrid(int cell, int selectedValue, bool dark) => Padding(
    padding: const EdgeInsets.all(1.5),
    child: Column(
      children: List.generate(
        3,
        (row) => Expanded(
          child: Row(
            children: List.generate(3, (column) {
              final number = row * 3 + column + 1;
              final visible = notes[cell].contains(number);
              final highlighted = visible && number == selectedValue;
              return Expanded(
                child: Container(
                  key: ValueKey('note-background-$cell-$number'),
                  decoration: BoxDecoration(
                    color: highlighted
                        ? (dark
                              ? const Color(0xff397a9d)
                              : const Color(0xff73b7dc))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    key: ValueKey('note-$cell-$number'),
                    visible ? '$number' : '',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: highlighted
                          ? FontWeight.w900
                          : FontWeight.w500,
                      color: highlighted
                          ? (dark
                                ? const Color(0xffd8f2ff)
                                : const Color(0xff073f62))
                          : (dark
                                ? const Color(0xffd0deea)
                                : const Color(0xff496477)),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    ),
  );

  Widget toolbar() => LayoutBuilder(
    builder: (context, constraints) {
      final children = <Widget>[
        tool(Icons.undo_rounded, '실행 취소', undo.isEmpty ? null : undoMove),
        tool(Icons.redo_rounded, '다시 실행', redo.isEmpty ? null : redoMove),
        tool(Icons.backspace_outlined, '지우기', erase),
        tool(Icons.auto_awesome_outlined, '후보 채우기', fillNotes),
        tool(Icons.lightbulb_outline, '힌트', paused ? null : findHint),
      ];
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final itemWidth = (constraints.maxWidth / children.length).clamp(
        54.0 * scale,
        double.infinity,
      );
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        ),
      );
    },
  );

  Widget tool(
    IconData icon,
    String label,
    VoidCallback? tap, {
    bool active = false,
  }) => InkWell(
    onTap: tap,
    borderRadius: BorderRadius.circular(14),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 40,
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xff2f8fbd)
                  : (Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xff263e55)
                        : const Color(0xffe8ecec)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              size: 21,
              color: active
                  ? Colors.white
                  : (Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xfff1f6fb)
                        : const Color(0xff334a5d)),
            ),
          ),
          const SizedBox(height: 5),
          Text(label, style: const TextStyle(fontSize: 10.5)),
        ],
      ),
    ),
  );

  Widget numberPad() {
    if (gridKeypad) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: keypad(memo: true, columns: 3)),
          const SizedBox(width: 16),
          Expanded(child: keypad(memo: false, columns: 3)),
        ],
      );
    }
    return Column(
      children: [
        keypad(memo: true, columns: 9),
        const SizedBox(height: 12),
        keypad(memo: false, columns: 9),
      ],
    );
  }

  Widget keypad({required bool memo, required int columns}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          memo ? '메모' : '숫자',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < 9 ~/ columns; row++) ...[
          if (row > 0) const SizedBox(height: 6),
          Row(
            children: [
              for (var col = 0; col < columns; col++) ...[
                if (col > 0) const SizedBox(width: 4),
                Expanded(
                  child: SizedBox(
                    height: 48 * scale.clamp(1.0, 1.6),
                    child: keypadButton(
                      row * columns + col + 1,
                      memo: memo,
                      dark: dark,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget keypadButton(int n, {required bool memo, required bool dark}) {
    final completed = numberComplete(n);
    final picked = numberFirstMode && pickedNumber == n && noteMode == memo;
    final canErase =
        !numberFirstMode &&
        selected != null &&
        givens[selected!] == 0 &&
        values[selected!] == n;
    return FilledButton(
      key: ValueKey('${memo ? 'note' : 'number'}-key-$n'),
      style: FilledButton.styleFrom(
        padding: EdgeInsets.zero,
        foregroundColor: memo && !picked
            ? (dark ? const Color(0xffd8efff) : const Color(0xff17324d))
            : Colors.white,
        backgroundColor: picked
            ? const Color(0xff236b96)
            : memo
            ? (dark ? const Color(0xff263e55) : const Color(0xffe0eaf0))
            : const Color(0xff17324d),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: paused || (!memo && completed && !canErase)
          ? null
          : () => pressPad(n, memo: memo),
      child: Text(
        '$n',
        style: TextStyle(fontSize: memo ? 17 : 21, fontWeight: FontWeight.w700),
      ),
    );
  }
}
