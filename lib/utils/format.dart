const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];
const _monthsShort = [
  'JANV.',
  'FÉVR.',
  'MARS',
  'AVR.',
  'MAI',
  'JUIN',
  'JUIL.',
  'AOÛT',
  'SEPT.',
  'OCT.',
  'NOV.',
  'DÉC.',
];
const _days = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

/// Décalage horaire du groupe (Cameroun : UTC+01:00).
const Duration groupOffset = Duration(hours: 1);

DateTime toGroupTime(DateTime d) => d.toUtc().add(groupOffset);

/// « 10 décembre 2025 »
String frenchDate(DateTime? d) {
  if (d == null) return '';
  final l = toGroupTime(d);
  return '${l.day} ${_months[l.month - 1]} ${l.year}';
}

/// « 28 OCT. »
String shortDate(DateTime? d) {
  if (d == null) return '';
  final l = toGroupTime(d);
  return '${l.day} ${_monthsShort[l.month - 1]}';
}

/// « mar. 2 »
String dayLabel(DateTime d) => '${_days[d.weekday - 1].substring(0, 3)}. ${d.day}';
String dayName(DateTime d) => _days[d.weekday - 1];

/// « 2min 27s » / « 1h 05min »
String formatDuration(int? seconds) {
  if (seconds == null || seconds <= 0) return '';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}min';
  if (m > 0) return '${m}min ${s.toString().padLeft(2, '0')}s';
  return '${s}s';
}

String clock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// Date ISO (YYYY-MM-DD) dans le fuseau du groupe.
String isoDate(DateTime d) {
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Conversion HTML simple → texte brut (contenus « about » et actualités).
String htmlToText(String? html) {
  if (html == null) return '';
  var t = html
      .replaceAll(RegExp(r'<\s*br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</\s*(p|div|h\d|li)\s*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  const entities = {
    '&nbsp;': ' ',
    '&amp;': '&',
    '&quot;': '"',
    '&#39;': '\'',
    '&apos;': '\'',
    '&lt;': '<',
    '&gt;': '>',
    '&rsquo;': '’',
    '&lsquo;': '‘',
    '&laquo;': '«',
    '&raquo;': '»',
    '&eacute;': 'é',
    '&egrave;': 'è',
    '&agrave;': 'à',
    '&ccedil;': 'ç',
    '&hellip;': '…',
    '&ndash;': '–',
    '&mdash;': '—',
  };
  entities.forEach((k, v) => t = t.replaceAll(k, v));
  t = t.replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)));
  return t.replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r'\n\s*\n\s*\n+'), '\n\n').trim();
}
