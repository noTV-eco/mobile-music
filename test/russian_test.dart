import 'package:flutter_test/flutter_test.dart';
import 'package:noemt_music/l10n/app_strings.dart';
import 'package:noemt_music/offline/offline_store.dart';

void main() {
  test('Music actions and storage units use the account language', () {
    const s = AppStrings('ru');
    expect(s.tr('sign_out_confirm_title'), 'Выйти из аккаунта?');
    expect(s.tr('dl_save_all'), 'Сохранить всё');
    expect(s.tr('dl_state_cached'), 'В кеше');
    expect(s.tr('hand_off_here'), 'Слушать там');
    expect(s.tr('take_over'), 'Слушать здесь');
    expect(formatBytes(1536, ru: true), '1,5 КБ');
    expect(formatBytes(1536, de: true), '1,5 KB');
    expect(formatBytes(1536), '1.5 KB');
  });

  test('Song, album and vote counts handle teens and compound numbers', () {
    const s = AppStrings('ru');
    for (final (count, song, album, vote) in [
      (0, 'песен', 'альбомов', 'голосов'),
      (1, 'песня', 'альбом', 'голос'),
      (2, 'песни', 'альбома', 'голоса'),
      (5, 'песен', 'альбомов', 'голосов'),
      (11, 'песен', 'альбомов', 'голосов'),
      (14, 'песен', 'альбомов', 'голосов'),
      (21, 'песня', 'альбом', 'голос'),
      (22, 'песни', 'альбома', 'голоса'),
      (111, 'песен', 'альбомов', 'голосов'),
    ]) {
      final args = {'count': count, 'min': 3};
      expect(s.tr('track_count', args), '$count $song');
      expect(s.tr('tracks_summary', args), '$count $song, 3 мин');
      expect(s.tr('albums_summary', args), '$count $album');
      expect(s.tr('aux_votes', args), '$count $vote');
    }
    const en = AppStrings('en');
    const de = AppStrings('de');
    expect(en.tr('track_count', {'count': 1}), '1 song');
    expect(en.tr('track_count', {'count': 21}), '21 songs');
    expect(de.tr('aux_votes', {'count': 1}), '1 Stimme');
    expect(de.tr('albums_summary', {'count': 21}), '21 Alben');
  });

  test('Russian covers the English catalog and preserves parameters', () {
    const source = AppStrings.en;
    const translated = AppStrings.ru;
    expect(translated.keys, unorderedEquals(source.keys));
    final parameter = RegExp(r'\{\w+\}');
    for (final entry in source.entries) {
      final value = translated[entry.key]!;
      expect(value.trim(), isNotEmpty, reason: entry.key);
      expect(
        parameter.allMatches(value).map((m) => m[0]),
        unorderedEquals(parameter.allMatches(entry.value).map((m) => m[0])),
        reason: entry.key,
      );
    }
  });
}
