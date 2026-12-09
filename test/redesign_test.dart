import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:noemt_music/l10n/app_strings.dart';
import 'package:noemt_music/models/music_models.dart';
import 'package:noemt_music/theme.dart';
import 'package:noemt_music/ui/artwork_palette.dart';
import 'package:noemt_music/ui/home_tab.dart';
import 'package:noemt_music/ui/library_tab.dart';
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

Widget _app(Widget child, {ThemeData? theme}) => MaterialApp(
  theme: theme ?? NoemtTheme.light(),
  home: Scaffold(body: child),
);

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

  group('sleeveGround', () {
    test('text on any artwork ground reaches AA contrast', () {
      for (var hue = 0.0; hue < 360; hue += 15) {
        for (final l in [0.2, 0.45, 0.5, 0.55, 0.8]) {
          final art = HSLColor.fromAHSL(1, hue, 0.9, l).toColor();
          final g = NoemtTheme.sleeveGround(art);
          expect(g.contrast, greaterThanOrEqualTo(4.5), reason: '$art');
          expect(g.on, anyOf(Colors.white, Colors.black));
        }
      }
    });

    test('keeps the hue and picks the readable text colour', () {
      final navy = NoemtTheme.sleeveGround(const Color(0xFF102040));
      expect(navy.on, Colors.white);
      expect(HSLColor.fromColor(navy.ground).hue, closeTo(220, 2));
      final lemon = NoemtTheme.sleeveGround(const Color(0xFFF4E04D));
      expect(lemon.on, Colors.black);
    });

    test('the ground sits apart from the artwork colour', () {
      const art = Color(0xFF2E7D5B);
      final g = NoemtTheme.sleeveGround(art);
      final d =
          (HSLColor.fromColor(g.ground).lightness -
                  HSLColor.fromColor(art).lightness)
              .abs();
      expect(d, greaterThanOrEqualTo(NoemtTheme.minArtworkOffset - 0.001));
    });

    test('no artwork gives a neutral grey ground', () {
      final g = NoemtTheme.sleeveGround(null);
      expect(HSLColor.fromColor(g.ground).saturation, 0);
      expect(g.contrast, greaterThanOrEqualTo(4.5));
    });

    test('ground themes are cached and use the text colour throughout', () {
      final g = NoemtTheme.sleeveGround(const Color(0xFF102040));
      final t = NoemtTheme.onGround(g);
      expect(identical(t, NoemtTheme.onGround(g)), isTrue);
      expect(t.colorScheme.surface, g.ground);
      expect(t.colorScheme.onSurface, g.on);
      expect(t.colorScheme.primary, g.on);
    });
  });

  test('accent passes AA for button text and as text on the ground', () {
    final light = NoemtTheme.light().colorScheme;
    final dark = NoemtTheme.dark().colorScheme;
    expect(contrastRatio(light.primary, light.onPrimary), greaterThan(4.5));
    expect(contrastRatio(light.primary, light.surface), greaterThan(4.5));
    expect(contrastRatio(dark.primary, dark.onPrimary), greaterThan(4.5));
    expect(contrastRatio(dark.primary, dark.surface), greaterThan(4.5));
    expect(
      contrastRatio(light.onSurfaceVariant, light.surface),
      greaterThan(4.5),
    );
    expect(
      contrastRatio(dark.onSurfaceVariant, dark.surface),
      greaterThan(4.5),
    );
  });

  group('library index', () {
    test('letters fold accents and send the rest to #', () {
      expect(indexLetter('Ärzte'), 'A');
      expect(indexLetter('ölig'), 'O');
      expect(indexLetter('  zebra'), 'Z');
      expect(indexLetter('99 Luftballons'), '#');
      expect(indexLetter(''), '#');
    });

    test('positions point at the first item of each letter', () {
      final items = [
        for (final t in ['Alpha', 'Apex', 'Bravo', '7 Rings', 'Bongo'])
          MusicTrack(id: t, title: t),
      ];
      expect(letterPositions(items), {'A': 0, 'B': 2, '#': 3});
    });

    testWidgets('tapping a letter jumps to its first item', (tester) async {
      final jumps = <int>[];
      await tester.pumpWidget(
        _app(
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 400,
              child: AlphabetIndex(
                positions: const {'A': 0, 'M': 40, '#': 90},
                strings: en,
                onLetter: jumps.add,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('M'));
      expect(jumps, [40]);
      expect(find.bySemanticsLabel('Jump to #'), findsOneWidget);
    });
  });

  testWidgets('tab bar switches destinations and marks the selection', (
    tester,
  ) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: NoemtTheme.dark(),
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            bottomNavigationBar: MusicTabBar(
              labels: const ['Home', 'Search'],
              selected: selected,
              onSelect: (i) => setState(() => selected = i),
            ),
          ),
        ),
      ),
    );
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.text('Home')),
      isSemantics(isSelected: true, isButton: true),
    );
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(
      tester.getSemantics(find.text('Search')),
      isSemantics(isSelected: true, isButton: true),
    );
    semantics.dispose();
  });

  testWidgets('home ranks the top songs and offers "Show all" for more', (
    tester,
  ) async {
    final opened = <String>[];
    final seeAll = <String>[];
    final songs = [
      for (var i = 0; i < 8; i++) MusicTrack(id: 't$i', title: 'Song $i'),
    ];
    await tester.pumpWidget(
      _app(
        HomeFeed(
          strings: en,
          songs: songs,
          albums: const [],
          playlists: const [],
          loading: false,
          error: null,
          onRefresh: () async {},
          onOpen: (t) => opened.add(t.id),
          onMenu: (_) {},
          onSeeAll: (title, _) => seeAll.add(title),
        ),
      ),
    );
    expect(find.byType(TrackRow), findsNWidgets(HomeFeed.songCount));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    await tester.tap(find.text('Song 1'));
    expect(opened, ['t1']);
    await tester.tap(find.text(en.tr('see_all')));
    expect(seeAll, [en.tr('top_songs')]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('primary button is disabled while busy', (tester) async {
    var taps = 0;
    Widget build(bool busy) => _app(
      Center(
        child: PrimaryButton(label: 'Go', busy: busy, onPressed: () => taps++),
      ),
    );
    await tester.pumpWidget(build(true));
    await tester.tap(find.byType(PrimaryButton));
    expect(taps, 0);
    await tester.pumpWidget(build(false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go'));
    expect(taps, 1);
  });
}
