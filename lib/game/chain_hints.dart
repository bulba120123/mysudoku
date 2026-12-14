part of 'sudoku_logic.dart';

class _Chains {
  _Chains(this.c);
  final Map<int, Set<int>> c;
  static final peers = List.generate(81, SudokuLogic.peers);
  // A node represents one assertion: cell × 10 + digit, signed by truth.
  final edges = <int, Set<int>>{};
  void link(int a, int b) {
    (edges[-a] ??= {}).add(b);
    (edges[-b] ??= {}).add(a);
  }

  HintStep? find() {
    final pairs = c.keys.where((i) => c[i]!.length == 2).toList();
    final strong = <(int, int, int)>[];
    void group(List<int> nodes) {
      for (var a = 0; a < nodes.length; a++) {
        for (var b = a + 1; b < nodes.length; b++) {
          final x = nodes[a], y = nodes[b];
          link(-x, -y);
          if (nodes.length == 2) link(x, y);
        }
      }
    }

    for (final i in c.keys) {
      group([for (final n in c[i]!) i * 10 + n]);
    }
    for (final u in SudokuLogic.units) {
      for (var n = 1; n <= 9; n++) {
        final cells = u.where((i) => c[i]?.contains(n) ?? false).toList();
        if (cells.length == 2) strong.add((cells.first, cells.last, n));
        group([for (final i in cells) i * 10 + n]);
      }
    }
    for (final a in pairs) {
      for (final b in pairs) {
        if (b <= a || peers[a].contains(b) || !c[a]!.containsAll(c[b]!)) {
          continue;
        }
        for (final (x, y, n) in strong) {
          if (!c[a]!.contains(n)) continue;
          if (!(peers[a].contains(x) && peers[b].contains(y) ||
              peers[a].contains(y) && peers[b].contains(x))) {
            continue;
          }
          final z = c[a]!.firstWhere((v) => v != n);
          final targets = peers[a]
              .intersection(peers[b])
              .where((i) => c[i]?.contains(z) ?? false)
              .toSet();
          if (targets.isNotEmpty) {
            return remove(
              'W-Wing · W 윙',
              '${name(x)}와 ${name(y)} 중 한 칸은 반드시 $n입니다. 따라서 ${name(a)}와 ${name(b)} 중 적어도 하나는 $z입니다.',
              {a, b, x, y},
              targets,
              z,
            );
          }
        }
      }
    }
    return chains() ?? als() ?? branches();
  }

  static String name(int i) => SudokuLogic.name(i);
  HintStep remove(
    String title,
    String why,
    Set<int> focus,
    Set<int> targets,
    int n,
  ) => HintStep(
    title,
    '$why\n주황색 칸에서 $n 후보를 지우세요.',
    focus,
    targets,
    removals: {
      for (final i in targets) i: {n},
    },
  );
  HintStep? chains() {
    for (final start in edges.keys.where((v) => v < 0)) {
      final prev = {start: 0}, queue = [start];
      for (var j = 0; j < queue.length; j++) {
        final v = queue[j];
        for (final w in edges[v] ?? const <int>{}) {
          if (prev.containsKey(w)) continue;
          prev[w] = v;
          queue.add(w);
          if (w <= 0 || w % 10 != (-start) % 10) continue;
          final a = (-start) ~/ 10, b = w ~/ 10, n = w % 10;
          final targets = peers[a]
              .intersection(peers[b])
              .where((i) => c[i]?.contains(n) ?? false)
              .toSet();
          if (a != b && targets.isEmpty) continue;
          final path = <int>[];
          for (int k = w; k != 0; k = prev[k]!) {
            path.add(k);
          }
          final focus = path.map((k) => k.abs() ~/ 10).toSet();
          final trace = path.reversed
              .map(
                (k) =>
                    'R${k.abs() ~/ 90 + 1}C${(k.abs() ~/ 10) % 9 + 1}${k < 0 ? "≠" : "="}${k.abs() % 10}',
              )
              .join(' → ');
          final title = path.every((k) => k.abs() % 10 == n)
              ? 'X-Chain · 단일 숫자 체인'
              : focus.every((i) => c[i]!.length == 2) && _alternatesCells(path)
              ? 'XY-Chain · 두 후보 체인'
              : 'AIC · 교대 추론 체인';
          if (a == b) {
            return HintStep(
              title,
              '${name(a)}에서 $n을 제외하면 같은 칸에 다시 $n이 확정됩니다. 따라서 $n을 넣으세요.\n$trace',
              focus,
              {a},
              cell: a,
              number: n,
            );
          }
          return remove(
            title,
            '${name(a)}이 $n이 아니면 ${name(b)}이 $n입니다. 두 칸을 모두 보는 칸에는 $n이 올 수 없습니다.\n$trace',
            focus,
            targets,
            n,
          );
        }
      }
    }
    return null;
  }

  bool _alternatesCells(List<int> path) {
    for (var i = 0; i < path.length; i += 2) {
      if (path[i].abs() ~/ 10 != path[i + 1].abs() ~/ 10) return false;
    }
    return true;
  }

  // A cell must take one of its candidates. Intersect the consequences
  // of all branches, propagating both cell and unit singles.
  HintStep? branches() {
    final houses = <List<int>>[];
    for (final u in SudokuLogic.units) {
      for (var n = 1; n <= 9; n++) {
        final spots = [
          for (final i in u)
            if (c[i]?.contains(n) ?? false) i * 10 + n,
        ];
        if (spots.isNotEmpty) houses.add(spots);
      }
    }
    for (final e in c.entries) {
      if (e.value.length < 2 || e.value.length > 3) continue;
      final outcomes = <Set<int>>[];
      for (final digit in e.value) {
        final left = {
          for (final entry in c.entries) entry.key: {...entry.value},
        };
        left[e.key] = {digit};
        final fixed = <int>{};
        var valid = true;
        while (valid) {
          final single = left.keys
              .where((i) => left[i]!.length == 1)
              .firstOrNull;
          if (single != null) {
            final n = left.remove(single)!.single;
            fixed.add(single * 10 + n);
            for (final i in peers[single]) {
              left[i]?.remove(n);
              if (left[i]?.isEmpty ?? false) valid = false;
            }
            continue;
          }
          var progress = false;
          for (final h in houses) {
            if (h.any(fixed.contains)) continue;
            final spots = h
                .where((v) => left[v ~/ 10]?.contains(v % 10) ?? false)
                .toList();
            if (spots.isEmpty) {
              valid = false;
              break;
            }
            if (spots.length == 1) {
              left[spots.single ~/ 10] = {spots.single % 10};
              progress = true;
              break;
            }
          }
          if (!progress) break;
        }
        if (!valid) break;
        outcomes.add(fixed);
      }
      if (outcomes.length != e.value.length) continue;
      final shared = outcomes.reduce((a, b) => a.intersection(b));
      if (shared.isEmpty) continue;
      final i = shared.first ~/ 10, n = shared.first % 10;
      return HintStep(
        'Cell Forcing Chain · 공통 결론',
        '${name(e.key)}의 후보 ${e.value.join(", ")}을 하나씩 가정해 보세요. 각 경우에 유일 후보와 숨은 단일 후보를 차례로 채우면 모두 ${name(i)}에 $n이 들어갑니다.',
        {e.key},
        {i},
        cell: i,
        number: n,
      );
    }
    return null;
  }

  HintStep? als() {
    final sets = <(Set<int>, Set<int>)>[];
    for (final u in SudokuLogic.units) {
      final cells = u
          .where((i) => c.containsKey(i) && c[i]!.length <= 5)
          .toList();
      for (var size = 1; size <= 4; size++) {
        for (final s in AdvancedHintEngine._combinations(cells, size)) {
          final nums = {for (final i in s) ...c[i]!};
          if (nums.length == size + 1) sets.add((s.toSet(), nums));
        }
      }
    }
    for (var j = 0; j < sets.length; j++) {
      final (a, na) = sets[j];
      for (var k = 0; k < j; k++) {
        final (b, nb) = sets[k];
        if (a.any(b.contains)) continue;
        final shared = na.intersection(nb);
        if (shared.length < 2) continue;
        final both = {...a, ...b};
        for (final x in shared) {
          if (!a
              .where((i) => c[i]!.contains(x))
              .every(
                (i) =>
                    b.where((p) => c[p]!.contains(x)).every(peers[i].contains),
              )) {
            continue;
          }
          for (final z in shared.where((n) => n != x)) {
            final spots = both.where((i) => c[i]!.contains(z));
            final targets = c.keys
                .where(
                  (i) =>
                      !both.contains(i) &&
                      c[i]!.contains(z) &&
                      spots.every(peers[i].contains),
                )
                .toSet();
            if (targets.isNotEmpty) {
              return remove(
                'ALS-XZ · 거의 잠긴 집합',
                '① ${a.map(name).join(", ")}\n② ${b.map(name).join(", ")}\n각 묶음은 칸 수보다 후보가 하나 많습니다. 두 묶음이 동시에 $x을 쓸 수 없으므로 적어도 한 묶음은 $z을 써야 합니다.',
                both,
                targets,
                z,
              );
            }
          }
        }
      }
    }
    return null;
  }
}
