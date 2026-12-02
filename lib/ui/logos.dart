/// Logos embarqués dans l'application (prioritaires sur ceux de l'API).
class Logos {
  static const crtv = 'assets/images/crtv_logo.png';

  static const _bySlug = {
    'crtv': crtv,
    'crtv-news': 'assets/images/crtv_news.png',
    'poste-nationale': 'assets/images/poste_national.png',
    'suellaba-fm': 'assets/images/suellaba_fm.png',
    'crtv237webradio': 'assets/images/crtv237webradio.png',
    'fm94': 'assets/images/fm94.png',
  };

  /// Logo local d'une chaîne, d'après son slug ou son nom (ex. « FM 94 »).
  static String? forChannel(String? slug, [String? name]) {
    final s = slug?.toLowerCase();
    if (s != null && _bySlug.containsKey(s)) return _bySlug[s];
    final n = (name ?? '').toLowerCase().replaceAll(' ', '');
    if (n.contains('fm94')) return _bySlug['fm94'];
    if (n.contains('237web')) return _bySlug['crtv237webradio'];
    if (n.contains('suellaba')) return _bySlug['suellaba-fm'];
    if (n.contains('postenational')) return _bySlug['poste-nationale'];
    if (n == 'crtvnews') return _bySlug['crtv-news'];
    if (n == 'crtv') return crtv;
    return null;
  }
}
