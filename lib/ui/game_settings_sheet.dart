import 'package:flutter/material.dart';
import '../data/game_preferences_store.dart';

Future<void> showGameSettingsSheet({
  required BuildContext context,
  required GamePreferences preferences,
  required ValueChanged<GamePreferences> onChanged,
  VoidCallback? onToggleTheme,
}) {
  var current = preferences;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => FractionallySizedBox(
      heightFactor: .85,
      child: StatefulBuilder(
        builder: (context, update) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '게임 설정',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                const Text('키패드 배치'),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('9×1 두 줄')),
                    ButtonSegment(value: true, label: Text('3×3 나란히')),
                  ],
                  selected: {current.gridKeypad},
                  onSelectionChanged: (values) {
                    update(
                      () =>
                          current = current.copyWith(gridKeypad: values.single),
                    );
                    onChanged(current);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('숫자 우선 입력'),
                  subtitle: const Text('숫자를 먼저 고른 뒤 여러 칸에 연속으로 입력합니다.'),
                  value: current.numberFirstMode,
                  onChanged: (enabled) {
                    update(
                      () =>
                          current = current.copyWith(numberFirstMode: enabled),
                    );
                    onChanged(current);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('후보 자동 제거'),
                  subtitle: const Text('숫자를 확정하면 관련 칸의 같은 후보를 지웁니다.'),
                  value: current.autoRemoveNotes,
                  onChanged: (enabled) {
                    update(
                      () =>
                          current = current.copyWith(autoRemoveNotes: enabled),
                    );
                    onChanged(current);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('햅틱'),
                  value: current.haptics,
                  onChanged: (enabled) {
                    update(() => current = current.copyWith(haptics: enabled));
                    onChanged(current);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('타이머 표시'),
                  value: current.showTimer,
                  onChanged: (enabled) {
                    update(
                      () => current = current.copyWith(showTimer: enabled),
                    );
                    onChanged(current);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('애니메이션'),
                  value: current.animations,
                  onChanged: (enabled) {
                    update(
                      () => current = current.copyWith(animations: enabled),
                    );
                    onChanged(current);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('다크 모드'),
                  value: Theme.of(context).brightness == Brightness.dark,
                  onChanged: onToggleTheme == null
                      ? null
                      : (_) {
                          onToggleTheme();
                          update(() {});
                        },
                ),
                const Divider(height: 28),
                const Text(
                  '키보드: 숫자 1–9 · 방향키 이동 · N 메모 · H 힌트\n'
                  'Ctrl+Z 실행 취소 · Ctrl+Y 다시 실행 · Esc 숫자 해제',
                  style: TextStyle(height: 1.6),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
