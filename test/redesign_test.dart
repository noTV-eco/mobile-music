import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:noemt_music/l10n/app_strings.dart';
import 'package:noemt_music/models/music_models.dart';
import 'package:noemt_music/theme.dart';
import 'package:noemt_music/ui/artwork_image.dart';
import 'package:noemt_music/ui/artwork_palette.dart';
import 'package:noemt_music/ui/home_tab.dart';
import 'package:noemt_music/ui/mini_player.dart';
import 'package:noemt_music/ui/music_widgets.dart';

const en = AppStrings('en');

Uint8List _pixels(List<(int, int, int, int)> colors, {int each = 100}) {
  final out = BytesBuilder();
  for (final (r, g, b, a) in colors) {
    for (var i = 0; i < each; i++) {
      out.add([r, g, b, a]);
    }
  }
  return out.toBytes();
}

void main() {
  group('dominantColorFromRgba', () {
    test('a vivid accent wins over large neutral areas', () {
      final c = dominantColorFromRgba(
        Uint8List.fromList([
          ..._pixels([(250, 250, 250, 255)], each: 600), // white
          ..._pixels([(10, 10, 10, 255)], each: 300), // black
          ..._pixels([(220, 40, 60, 255)], each: 100), // red accent
        ]),
      )!;
      final hsl = HSLColor.fromColor(c);
      expect(hsl.hue, anyOf(lessThan(15), greaterThan(345)));
      expect(hsl.saturation, greaterThan(0.5));
    });

    test('greyscale art falls back to the average colour', () {
      final c = dominantColorFromRgba(
        _pixels([(100, 100, 100, 255), (140, 140, 140, 255)]),
      )!;
      expect(HSLColor.fromColor(c).saturation, lessThan(0.05));
      expect((c.r * 255).round(), closeTo(120, 2));
    });

    test('transparent or empty input yields null', () {
      expect(dominantColorFromRgba(Uint8List(0)), isNull);
      expect(dominantColorFromRgba(_pixels([(255, 0, 0, 0)])), isNull);
    });
  });

  test('player accent stays bright and backdrop stays deep', () {
    const navy = Color(0xFF102040);
    expect(
      HSLColor.fromColor(NoemtTheme.playerAccent(navy)).lightness,
      closeTo(0.72, 0.01),
    );
    expect(
      HSLColor.fromColor(NoemtTheme.backdropFrom(navy)).lightness,
      closeTo(0.2, 0.01),
    );
    // Grey artwork gets the warm brand accent instead of a muddy grey.
    expect(
      NoemtTheme.playerAccent(const Color(0xFF808080)),
      const Color(0xFFFF8A73),
    );
    expect(
      identical(NoemtTheme.player(navy), NoemtTheme.player(navy)),
      isTrue,
      reason: 'player themes are cached per tint',
    );
  });

  test('greeting follows the time of day', () {
    expect(greetingKey(DateTime(2026, 1, 1, 7)), 'greeting_morning');
    expect(greetingKey(DateTime(2026, 1, 1, 13)), 'greeting_afternoon');
    expect(greetingKey(DateTime(2026, 1, 1, 20)), 'greeting_evening');
    expect(greetingKey(DateTime(2026, 1, 1, 2)), 'greeting_night');
  });

  test('generative covers are stable per seed and differ between seeds', () {
    final a = GenerativeCover.colorsFor('Coastlines', Brightness.dark);
    expect(GenerativeCover.colorsFor('Coastlines', Brightness.dark), a);
    expect(
      GenerativeCover.colorsFor('Wild Honey', Brightness.dark),
      isNot(equals(a)),
    );
  });

  testWidgets('dock switches tabs and exposes labels as tooltips', (
    tester,
  ) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: NoemtTheme.dark(),
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            bottomNavigationBar: MusicDock(
              items: const [
                NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
                NavItem(Icons.search, Icons.search, 'Search'),
              ],
              selected: selected,
              onSelect: (i) => setState(() => selected = i),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Home'), findsOneWidget, reason: 'selected shows label');
    expect(find.text('Search'), findsNothing);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(find.text('Search'), findsOneWidget);
  });

  testWidgets('quick picks page songs in columns and open on tap', (
    tester,
  ) async {
    final opened = <String>[];
    final tracks = [
      for (var i = 0; i < 6; i++) MusicTrack(id: 't$i', title: 'Song $i'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: NoemtTheme.light(),
        home: Scaffold(
          body: QuickPicks(
            tracks: tracks,
            strings: en,
            onOpen: (t) => opened.add(t.id),
            onMenu: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TrackRow), findsNWidgets(6));
    await tester.tap(find.text('Song 1'));
    expect(opened, ['t1']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('gradient button is disabled while busy', (tester) async {
    var taps = 0;
    Widget build(bool busy) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: GradientButton(
            label: 'Go',
            busy: busy,
            onPressed: () => taps++,
          ),
        ),
      ),
    );
    await tester.pumpWidget(build(true));
    await tester.tap(find.byType(GradientButton));
    expect(taps, 0);
    await tester.pumpWidget(build(false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go'));
    expect(taps, 1);
  });
}
