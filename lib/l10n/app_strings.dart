import 'dart:ui';

/// Resolves the active app language ('en' or 'de') from the signed-in account
/// language, falling back to the system locale when signed out.
String resolveAppLanguage(String? accountLanguage, {Locale? platformLocale}) {
  final acc = (accountLanguage ?? '').trim().toLowerCase();
  if (acc == 'en' || acc.startsWith('en-') || acc.startsWith('en_')) {
    return 'en';
  }
  if (acc == 'de' || acc.startsWith('de-') || acc.startsWith('de_')) {
    return 'de';
  }
  final locale = platformLocale ?? PlatformDispatcher.instance.locale;
  return locale.languageCode.toLowerCase() == 'de' ? 'de' : 'en';
}

class AppStrings {
  const AppStrings(this.lang);

  final String lang;

  bool get isDe => lang == 'de';

  static AppStrings forSessionLanguage(
    String? accountLanguage, {
    Locale? platformLocale,
  }) {
    return AppStrings(
      resolveAppLanguage(accountLanguage, platformLocale: platformLocale),
    );
  }

  String tr(String key, [Map<String, Object?> params = const {}]) {
    final table = isDe ? de : en;
    var value = table[key] ?? en[key] ?? key;
    for (final entry in params.entries) {
      value = value.replaceAll('{${entry.key}}', '${entry.value ?? ''}');
    }
    return value;
  }

  static const Map<String, String> en = {
    // Brand & navigation
    'app_name': 'noTV Music',
    'tab_browse': 'Browse',
    'tab_home': 'Home',
    'see_all': 'Show all',
    'top_result': 'Top result',
    'filter_all': 'All',
    'play_shuffled': 'Shuffle',
    'tab_library': 'Library',
    'tab_search': 'Search',
    'tab_account': 'Account',

    // Auth / Login
    'sign_in_subtitle': 'Sign in with your noemt.dev account',
    'email': 'Email',
    'password': 'Password',
    'totp_code': '2FA Code',
    'totp_hint': 'Enter the 6-digit authenticator code or a recovery code',
    'sign_in': 'Sign in',
    'verify_2fa': 'Verify code',
    'back_to_sign_in': 'Back to sign in',
    'use_cookie_instead': 'Use session cookie instead',
    'hide_cookie_login': 'Hide cookie sign-in',
    'sso_cookie_label': 'noemt_sso cookie',
    'connect': 'Connect',
    'email_password_required': 'Please enter your email and password',
    'code_required': 'Please enter your verification code',
    'cookie_required': 'Please paste a session cookie',
    'sign_out': 'Sign out',
    'signed_out_expired': 'Session expired. Please sign in again.',

    // Browse / Home
    'continue_listening': 'Now playing',
    'top_songs': 'Top songs',
    'your_playlists': 'Your playlists',
    'recently_added': 'Recently added',
    'featured_playlists': 'Top playlists',
    'top_albums': 'Top albums',
    'browse_empty': 'The catalog sent no charts. Refresh to check again.',
    'refresh': 'Refresh',
    'retry': 'Try again',
    'live_connected': 'Live',
    'live_reconnecting': 'Reconnecting…',

    // Library
    'lib_recent': 'Recently added',
    'lib_playlists': 'Playlists',
    'lib_artists': 'Artists',
    'lib_albums': 'Albums',
    'lib_songs': 'Songs',
    'az_index': 'Jump to letter',
    'az_letter': 'Jump to {letter}',
    'new_playlist': 'New playlist',
    'new_playlist_title': 'Create playlist',
    'playlist_name_hint': 'Playlist name',
    'create': 'Create',
    'cancel': 'Cancel',
    'playlist_created': 'Playlist created',
    'play_all': 'Play all',
    'play_album': 'Play album',
    'play_playlist': 'Play playlist',
    'shuffle': 'Shuffle',
    'load_more': 'Load more',
    'library_empty':
        'Songs, albums and playlists you add from Home or Search show up here.',

    // Collection detail
    'kind_song': 'Song',
    'kind_album': 'Album',
    'kind_playlist': 'Playlist',
    'kind_artist': 'Artist',
    'kind_station': 'Station',
    'play': 'Play',
    'tracks_summary': '{count} songs, {min} min',
    'albums_summary': '{count} albums',
    'albums': 'Albums',
    'collection_empty': 'No tracks found in this collection.',
    'artist_no_albums': 'No albums found for this artist.',

    // Search
    'search_hint': 'Search songs, artists, albums, playlists…',
    'recent_searches': 'Recent',
    'clear': 'Clear',
    'search_prompt': 'Search the music catalog',
    'search_no_results': 'Nothing matches "{query}". Check the spelling or search for fewer words.',
    'songs': 'Songs',
    'artists': 'Artists',
    'playlists': 'Playlists',

    // Track menu
    'play_now': 'Play now',
    'play_next': 'Play next',
    'play_later': 'Play later',
    'add_to_library': 'Add to library',
    'add_to_playlist': 'Add to playlist…',
    'add_to_tv_queue': 'Add to TV queue ({device})',
    'choose_playlist': 'Choose a playlist',
    'no_playlists_available': 'No library playlists found.',
    'toast_playing_next': 'Queued to play next',
    'toast_added_queue': 'Added to queue',
    'toast_added_library': 'Added to library',
    'toast_added_playlist': 'Added to "{name}"',
    'toast_added_tv_queue': 'Added to {device} queue',

    // Now Playing, Lyrics, Queue
    'now_playing': 'Now playing',
    'nothing_playing': 'Nothing playing',
    'tab_player': 'Player',
    'tab_lyrics': 'Lyrics',
    'tab_up_next': 'Up next',
    'listen_here': 'Listen on this device',
    'listening_here': 'Listening on this device',
    'connecting_audio': 'Connecting audio…',
    'reconnecting_audio': 'Reconnecting audio…',
    'audio_error': 'Audio stopped. Tap to reconnect.',
    'audio_connected_title': 'Audio connected',
    'audio_connected_body': 'Streaming noTV Music on this device',
    'no_lyrics': 'No lyrics available for this track.',
    'lyrics_loading': 'Loading lyrics…',
    'follow_lyrics': 'Follow lyrics',
    'queue_empty': 'Up Next queue is empty.',
    'repeat_off': 'Repeat off',
    'repeat_all': 'Repeat all',
    'repeat_one': 'Repeat one',
    'volume': 'Volume',

    // Continuity / Device Handoff
    'device_handoff': 'Device handoff',
    'device_handoff_sub': 'Move playback between your TV, phone, and browser',
    'household_devices': 'Household devices',
    'no_devices_online': 'No other household devices are online right now.',
    'device_online': 'Online',
    'device_offline': 'Offline',
    'device_idle': 'Idle',
    'device_paused': 'Paused',
    'hand_off_here': 'Send here',
    'take_over': 'Take over',
    'handoff_sent': 'Handed off to {device}',
    'handoff_taken': 'Playing on this device from {device}',
    'handoff_nothing_playing': 'Start playing a track before handing off.',
    'handoff_notification_title': 'Device handoff',
    'handoff_received_body': 'Playback moved to this device',
    'handoff_moved_away': 'Playback moved to {device}',

    // Pass the Aux
    'aux_title': 'Pass the aux',
    'aux_subtitle':
        'Let guests scan or enter a PIN to add songs and send reactions.',
    'aux_active_badge': 'Live',
    'aux_paused_badge': 'Paused',
    'aux_start': 'Start party',
    'aux_pause': 'Pause',
    'aux_resume': 'Resume',
    'aux_extend': '+1 hr',
    'aux_skip': 'Skip song',
    'aux_close': 'End party',
    'aux_pin': 'Party PIN',
    'aux_copy_link': 'Copy join link',
    'aux_link_copied': 'Join link copied',
    'aux_guest_queue': 'Guest queue ({count})',
    'aux_queue_empty': 'No guest requests yet.',
    'aux_approve_next': 'Play next',
    'aux_remove': 'Remove',
    'aux_guests': 'Guests ({count})',
    'aux_no_guests': 'Waiting for guests to join…',
    'aux_kick': 'Kick guest',
    'aux_reactions': 'Live reactions',
    'aux_no_reactions': 'No reactions yet.',
    'aux_added_by': 'by {name}',
    'aux_votes': '{count} votes',
    'aux_time_left': '{min} min left',
    'aux_party_closed': 'Aux party ended',
    'aux_guest_kicked': 'Guest removed',
    'aux_queued_next': 'Queued guest track next',
    'aux_active_summary': 'PIN {pin}, {guests} guests, {queue} queued',
    'aux_inactive_summary': 'Start a shared guest queue for friends',

    // Settings / Account
    'audio_section': 'Playback and devices',
    'streamer_settings': 'Player settings',
    'crossfade': 'Crossfade',
    'crossfade_sub': 'Blend smoothly between tracks',
    'crossfade_seconds': 'Crossfade duration ({sec}s)',
    'auto_skip': 'Auto-skip silence',
    'auto_skip_sub': 'Trim long intros and outros',
    'auto_loop': 'Auto-loop playlist',
    'auto_play': 'Auto-play playlist',
    'account_section': 'Account',
    'language_label': 'Language',
    'language_en': 'English (from account)',
    'language_de': 'German (from account)',

    // Polish: states, login, controls, account
    'error_title': 'Loading failed',
    'error_action_failed': 'The noTV server reported an error. Try again.',
    'network_error': 'No connection to noTV. Check your network and try again.',
    'browse_empty_title': 'No charts right now',
    'library_empty_title': 'Your library is empty',
    'library_empty_action': 'Browse the charts',
    'search_prompt_sub': 'Find songs, artists, albums and playlists.',
    'search_no_results_title': 'No results',
    'clear_search': 'Clear search',
    'collection_empty_title': 'No songs',
    'lyrics_unavailable_title': 'No lyrics',
    'queue_empty_title': 'Nothing up next',
    'queue_empty_sub': 'Play an album or playlist to fill the queue.',
    'pull_to_refresh_hint': 'Pull down to refresh',
    'login_failed': 'Email or password is incorrect.',
    'twofa_failed': 'That code did not work. Check it and try again.',
    'cookie_invalid': 'That session cookie is invalid or has expired.',
    'show_password': 'Show password',
    'hide_password': 'Hide password',
    'twofa_title': 'Two-factor authentication',
    'checking_session': 'Checking your session…',
    'pause': 'Pause',
    'next_track': 'Next track',
    'previous_track': 'Previous track',
    'shuffle_on': 'Shuffle on',
    'shuffle_off': 'Shuffle off',
    'seek_position': 'Playback position',
    'more_options': 'More options',
    'open_player': 'Open player',
    'close_player': 'Close player',
    'now_playing_on': 'Playing from noTV',
    'track_count': '{count} songs',
    'signed_in_as': 'Signed in as {email}',
    'sign_out_confirm_title': 'Sign out?',
    'sign_out_confirm_body':
        'Playback on this device stops and you need to sign in again.',
    'aux_close_confirm_title': 'End the party?',
    'aux_close_confirm_body':
        'Guests are disconnected and their queue is cleared.',
    'aux_remove_confirm_title': 'Remove this request?',
    'aux_kick_confirm_title': 'Remove {name} from the party?',
    'confirm': 'Confirm',
    'device_handoff_short': 'Move playback to your TV, phone or browser',
    'aux_short': 'Guests add songs from their phones',
    'listen_here_sub': 'Stream the noTV audio to this phone',
    'listening_here_sub': 'Tap to stop streaming on this device',
    'about_section': 'App',
    'app_version': 'Version {version}',

    // Errors
    'error_generic': 'Something went wrong: {error}',
    'error_load_failed': 'Could not load data.',
  };

  static const Map<String, String> de = {
    // Brand & navigation
    'app_name': 'noTV Music',
    'tab_browse': 'Entdecken',
    'tab_home': 'Start',
    'see_all': 'Alle zeigen',
    'top_result': 'Bester Treffer',
    'filter_all': 'Alle',
    'play_shuffled': 'Zufällig',
    'tab_library': 'Mediathek',
    'tab_search': 'Suche',
    'tab_account': 'Konto',

    // Auth / Login
    'sign_in_subtitle': 'Mit deinem noemt.dev-Konto anmelden',
    'email': 'E-Mail',
    'password': 'Passwort',
    'totp_code': '2FA-Code',
    'totp_hint':
        '6-stelligen Authenticator-Code oder Wiederherstellungscode eingeben',
    'sign_in': 'Anmelden',
    'verify_2fa': 'Code bestätigen',
    'back_to_sign_in': 'Zurück zur Anmeldung',
    'use_cookie_instead': 'Stattdessen Session-Cookie nutzen',
    'hide_cookie_login': 'Cookie-Anmeldung ausblenden',
    'sso_cookie_label': 'noemt_sso-Cookie',
    'connect': 'Verbinden',
    'email_password_required': 'Bitte E-Mail und Passwort eingeben',
    'code_required': 'Bitte Bestätigungscode eingeben',
    'cookie_required': 'Bitte ein Session-Cookie einfügen',
    'sign_out': 'Abmelden',
    'signed_out_expired': 'Sitzung abgelaufen. Bitte erneut anmelden.',

    // Browse / Home
    'continue_listening': 'Läuft gerade',
    'top_songs': 'Top-Songs',
    'your_playlists': 'Deine Playlists',
    'recently_added': 'Zuletzt hinzugefügt',
    'featured_playlists': 'Top-Playlists',
    'top_albums': 'Top-Alben',
    'browse_empty': 'Der Katalog hat keine Charts geliefert. Aktualisiere, um es erneut zu prüfen.',
    'refresh': 'Aktualisieren',
    'retry': 'Erneut versuchen',
    'live_connected': 'Live',
    'live_reconnecting': 'Verbinde neu…',

    // Library
    'lib_recent': 'Zuletzt hinzugefügt',
    'lib_playlists': 'Playlists',
    'lib_artists': 'Künstler',
    'lib_albums': 'Alben',
    'lib_songs': 'Titel',
    'az_index': 'Zu Buchstabe springen',
    'az_letter': 'Zu {letter} springen',
    'new_playlist': 'Neue Playlist',
    'new_playlist_title': 'Playlist erstellen',
    'playlist_name_hint': 'Name der Playlist',
    'create': 'Erstellen',
    'cancel': 'Abbrechen',
    'playlist_created': 'Playlist erstellt',
    'play_all': 'Alle abspielen',
    'play_album': 'Album abspielen',
    'play_playlist': 'Playlist abspielen',
    'shuffle': 'Zufallswiedergabe',
    'load_more': 'Mehr laden',
    'library_empty': 'Songs, Alben und Playlists, die du über Start oder Suche hinzufügst, erscheinen hier.',

    // Collection detail
    'kind_song': 'Titel',
    'kind_album': 'Album',
    'kind_playlist': 'Playlist',
    'kind_artist': 'Künstler',
    'kind_station': 'Sender',
    'play': 'Abspielen',
    'tracks_summary': '{count} Titel, {min} Min.',
    'albums_summary': '{count} Alben',
    'albums': 'Alben',
    'collection_empty': 'Keine Titel in dieser Sammlung gefunden.',
    'artist_no_albums': 'Keine Alben für diesen Künstler gefunden.',

    // Search
    'search_hint': 'Titel, Künstler, Alben, Playlists suchen…',
    'recent_searches': 'Zuletzt gesucht',
    'clear': 'Leeren',
    'search_prompt': 'Musikkatalog durchsuchen',
    'search_no_results': 'Nichts passt zu „{query}“. Prüfe die Schreibweise oder suche nach weniger Wörtern.',
    'songs': 'Titel',
    'artists': 'Künstler',
    'playlists': 'Playlists',

    // Track menu
    'play_now': 'Jetzt abspielen',
    'play_next': 'Als Nächstes spielen',
    'play_later': 'Später spielen',
    'add_to_library': 'Zur Mediathek hinzufügen',
    'add_to_playlist': 'Zur Playlist hinzufügen…',
    'add_to_tv_queue': 'In TV-Warteschlange ({device})',
    'choose_playlist': 'Playlist auswählen',
    'no_playlists_available': 'Keine Playlists in der Mediathek.',
    'toast_playing_next': 'Wird als Nächstes gespielt',
    'toast_added_queue': 'Zur Warteschlange hinzugefügt',
    'toast_added_library': 'Zur Mediathek hinzugefügt',
    'toast_added_playlist': 'Zu „{name}“ hinzugefügt',
    'toast_added_tv_queue': 'Zur Warteschlange von {device} hinzugefügt',

    // Now Playing, Lyrics, Queue
    'now_playing': 'Läuft gerade',
    'nothing_playing': 'Gerade läuft nichts',
    'tab_player': 'Player',
    'tab_lyrics': 'Songtext',
    'tab_up_next': 'Nächste Titel',
    'listen_here': 'Auf diesem Gerät hören',
    'listening_here': 'Läuft auf diesem Gerät',
    'connecting_audio': 'Audio wird verbunden…',
    'reconnecting_audio': 'Audio verbindet neu…',
    'audio_error': 'Audio gestoppt. Tippe zum Neuverbinden.',
    'audio_connected_title': 'Audio verbunden',
    'audio_connected_body': 'noTV Music läuft auf diesem Gerät',
    'no_lyrics': 'Kein Songtext für diesen Titel verfügbar.',
    'lyrics_loading': 'Songtext wird geladen…',
    'follow_lyrics': 'Songtext folgen',
    'queue_empty': 'Die Warteschlange ist leer.',
    'repeat_off': 'Wiederholen aus',
    'repeat_all': 'Alle wiederholen',
    'repeat_one': 'Titel wiederholen',
    'volume': 'Lautstärke',

    // Continuity / Device Handoff
    'device_handoff': 'Geräteübergabe',
    'device_handoff_sub': 'Wiedergabe zwischen TV, Handy und Browser übergeben',
    'household_devices': 'Geräte im Haushalt',
    'no_devices_online': 'Gerade sind keine anderen Haushaltsgeräte online.',
    'device_online': 'Online',
    'device_offline': 'Offline',
    'device_idle': 'Inaktiv',
    'device_paused': 'Pausiert',
    'hand_off_here': 'Hierhin senden',
    'take_over': 'Übernehmen',
    'handoff_sent': 'An {device} übergeben',
    'handoff_taken': 'Von {device} auf dieses Gerät übernommen',
    'handoff_nothing_playing':
        'Spiele erst einen Titel ab, bevor du übergibst.',
    'handoff_notification_title': 'Geräteübergabe',
    'handoff_received_body': 'Wiedergabe auf dieses Gerät übergeben',
    'handoff_moved_away': 'Wiedergabe an {device} übergeben',

    // Pass the Aux
    'aux_title': 'Pass the Aux',
    'aux_subtitle':
        'Gäste können per Link oder PIN Songs wünschen und Reaktionen senden.',
    'aux_active_badge': 'Aktiv',
    'aux_paused_badge': 'Pausiert',
    'aux_start': 'Party starten',
    'aux_pause': 'Pausieren',
    'aux_resume': 'Fortsetzen',
    'aux_extend': '+1 Std.',
    'aux_skip': 'Song überspringen',
    'aux_close': 'Party beenden',
    'aux_pin': 'Party-PIN',
    'aux_copy_link': 'Beitrittslink kopieren',
    'aux_link_copied': 'Beitrittslink kopiert',
    'aux_guest_queue': 'Gäste-Warteschlange ({count})',
    'aux_queue_empty': 'Noch keine Songwünsche.',
    'aux_approve_next': 'Als Nächstes',
    'aux_remove': 'Entfernen',
    'aux_guests': 'Gäste ({count})',
    'aux_no_guests': 'Warte auf Gäste…',
    'aux_kick': 'Gast entfernen',
    'aux_reactions': 'Live-Reaktionen',
    'aux_no_reactions': 'Noch keine Reaktionen.',
    'aux_added_by': 'von {name}',
    'aux_votes': '{count} Stimmen',
    'aux_time_left': 'noch {min} Min.',
    'aux_party_closed': 'Aux-Party beendet',
    'aux_guest_kicked': 'Gast entfernt',
    'aux_queued_next': 'Wunschsong als Nächstes eingereiht',
    'aux_active_summary': 'PIN {pin}, {guests} Gäste, {queue} Songs',
    'aux_inactive_summary':
        'Gemeinsame Party-Warteschlange für Freunde starten',

    // Settings / Account
    'audio_section': 'Wiedergabe und Geräte',
    'streamer_settings': 'Player-Einstellungen',
    'crossfade': 'Crossfade',
    'crossfade_sub': 'Sanfte Übergänge zwischen Titeln',
    'crossfade_seconds': 'Crossfade-Dauer ({sec} s)',
    'auto_skip': 'Stille automatisch überspringen',
    'auto_skip_sub': 'Lange Intros und Outros kürzen',
    'auto_loop': 'Playlist automatisch wiederholen',
    'auto_play': 'Playlist automatisch starten',
    'account_section': 'Konto',
    'language_label': 'Sprache',
    'language_en': 'Englisch (aus Konto)',
    'language_de': 'Deutsch (aus Konto)',

    // Polish: states, login, controls, account
    'error_title': 'Laden fehlgeschlagen',
    'error_action_failed':
        'Der noTV-Server hat einen Fehler gemeldet. Versuche es erneut.',
    'network_error':
        'Keine Verbindung zu noTV. Prüfe dein Netzwerk und versuche es erneut.',
    'browse_empty_title': 'Gerade keine Charts',
    'library_empty_title': 'Deine Mediathek ist leer',
    'library_empty_action': 'Charts durchsehen',
    'search_prompt_sub': 'Finde Songs, Künstler, Alben und Playlists.',
    'search_no_results_title': 'Keine Ergebnisse',
    'clear_search': 'Suche löschen',
    'collection_empty_title': 'Keine Titel',
    'lyrics_unavailable_title': 'Kein Songtext',
    'queue_empty_title': 'Nichts als Nächstes',
    'queue_empty_sub': 'Spiele ein Album oder eine Playlist ab, um die Warteschlange zu füllen.',
    'pull_to_refresh_hint': 'Zum Aktualisieren nach unten ziehen',
    'login_failed': 'E-Mail oder Passwort ist falsch.',
    'twofa_failed':
        'Der Code hat nicht funktioniert. Prüfe ihn und versuche es erneut.',
    'cookie_invalid': 'Dieses Sitzungs-Cookie ist ungültig oder abgelaufen.',
    'show_password': 'Passwort anzeigen',
    'hide_password': 'Passwort verbergen',
    'twofa_title': 'Zwei-Faktor-Authentifizierung',
    'checking_session': 'Sitzung wird geprüft…',
    'pause': 'Pause',
    'next_track': 'Nächster Titel',
    'previous_track': 'Vorheriger Titel',
    'shuffle_on': 'Zufallswiedergabe an',
    'shuffle_off': 'Zufallswiedergabe aus',
    'seek_position': 'Wiedergabeposition',
    'more_options': 'Weitere Optionen',
    'open_player': 'Player öffnen',
    'close_player': 'Player schließen',
    'now_playing_on': 'Wiedergabe von noTV',
    'track_count': '{count} Songs',
    'signed_in_as': 'Angemeldet als {email}',
    'sign_out_confirm_title': 'Abmelden?',
    'sign_out_confirm_body': 'Die Wiedergabe auf diesem Gerät stoppt und du musst dich erneut anmelden.',
    'aux_close_confirm_title': 'Party beenden?',
    'aux_close_confirm_body':
        'Gäste werden getrennt und ihre Warteschlange wird geleert.',
    'aux_remove_confirm_title': 'Diesen Wunsch entfernen?',
    'aux_kick_confirm_title': '{name} aus der Party entfernen?',
    'confirm': 'Bestätigen',
    'device_handoff_short': 'Wiedergabe auf TV, Handy oder Browser verschieben',
    'aux_short': 'Gäste fügen Songs vom Handy hinzu',
    'listen_here_sub': 'noTV-Audio auf dieses Handy streamen',
    'listening_here_sub':
        'Tippen, um das Streaming auf diesem Gerät zu beenden',
    'about_section': 'App',
    'app_version': 'Version {version}',

    // Errors
    'error_generic': 'Fehler: {error}',
    'error_load_failed': 'Daten konnten nicht geladen werden.',
  };
}
