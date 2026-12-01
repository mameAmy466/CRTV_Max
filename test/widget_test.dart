import 'package:crtv_max/models/models.dart';
import 'package:crtv_max/utils/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parse un créneau de grille (heure locale du groupe)', () {
    final s = ScheduleSlot.fromJson({
      'starts_at': '2026-12-01T09:00:00+01:00',
      'ends_at': '2026-12-01T13:30:00+01:00',
      'airing': true,
      'show': {'slug': 'defile', 'title': 'Le défilé du 20 Mai', 'images': {'poster': 'https://x/p.jpg'}},
      'channel': {'slug': 'crtv', 'name': 'CRTV'},
    })!;
    expect(s.startLabel, '09:00');
    expect(s.endLabel, '13:30');
    expect(s.showPoster, 'https://x/p.jpg');
    expect(s.progressAt(DateTime.parse('2026-12-01T11:15:00+01:00')), closeTo(.5, .001));
  });

  test('playback : URL android prioritaire', () {
    final p = Playback.fromJson({
      'protocol': 'hls',
      'urls': {'default': 'd', 'android': 'a'},
      'expires_at': null,
    });
    expect(p.url, 'a');
    expect(p.isNativelyPlayable, isTrue);
  });

  test('formats', () {
    expect(formatDuration(147), '2min 27s');
    expect(formatDuration(3900), '1h 05min');
    expect(frenchDate(DateTime.utc(2025, 12, 10, 12)), '10 décembre 2025');
    expect(htmlToText('<p>Bonjour&nbsp;<b>CRTV</b></p>'), 'Bonjour CRTV');
  });
}
