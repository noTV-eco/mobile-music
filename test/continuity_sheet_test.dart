import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noemt_music/l10n/app_strings.dart';
import 'package:noemt_music/models/music_models.dart';
import 'package:noemt_music/services/continuity_service.dart';
import 'package:noemt_music/theme.dart';
import 'package:noemt_music/ui/continuity_sheet.dart';

class _Devices extends Fake implements ContinuityService {
  int loads = 0;

  @override
  Future<List<ContinuitySession>> fetchOtherSessions() async {
    if (++loads == 1) throw TimeoutException('test');
    return const [
      ContinuitySession(
        deviceId: 'other',
        deviceName: 'Living room television',
        snapshot: PlaybackSnapshot(itemId: 'item', title: 'Track'),
      ),
    ];
  }
}

void main() {
  for (final lang in ['de', 'en', 'ru']) {
    for (final size in [const Size(320, 600), const Size(640, 280)]) {
      testWidgets('Device transfer recovers in $lang at $size', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final s = AppStrings(lang);
        final devices = _Devices();
        final pending = Completer<void>();
        var requests = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: size.width == 320 ? NoemtTheme.light() : NoemtTheme.dark(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.7)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => IconButton(
                  icon: const Icon(Icons.play_arrow),
                  onPressed: () => showContinuitySheet(
                    context: context,
                    continuity: devices,
                    strings: s,
                    currentState: const AppleState(
                      title: 'Current',
                      songId: 'current',
                    ),
                    onHandOff: (_) async => fail('Wrong direction'),
                    onTakeOver: (device) async {
                      expect(device.deviceId, 'other');
                      if (++requests == 1) throw TimeoutException('test');
                      await pending.future;
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        Future<void> tapLabel(String key) async {
          final label = find.text(s.tr(key));
          await tester.ensureVisible(label);
          await tester.pumpAndSettle();
          await tester.tap(label);
          await tester.pumpAndSettle();
        }

        await tester.tap(find.byIcon(Icons.play_arrow));
        await tester.pumpAndSettle();
        expect(find.text(s.tr('network_error')), findsOneWidget);
        expect(find.text(s.tr('no_devices_online')), findsNothing);
        await tapLabel('retry');
        expect(devices.loads, 2);
        expect(find.text(s.tr('hand_off_here')), findsOneWidget);
        await tapLabel('take_over');
        expect(find.text(s.tr('network_error')), findsOneWidget);
        expect(requests, 1);
        await tapLabel('take_over');
        await tapLabel('take_over');
        expect(requests, 2);
        pending.complete();
        await tester.pumpAndSettle();
        expect(find.text(s.tr('take_over')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
