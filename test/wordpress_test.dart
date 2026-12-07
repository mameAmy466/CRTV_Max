import 'package:crtv_max/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('article WordPress → News', () {
    final n = newsFromWordPress({
      'id': 42,
      'slug': 'fete-nationale',
      'date': '2026-05-20T10:00:00',
      'date_gmt': '2026-05-20T09:00:00',
      'title': {'rendered': 'Le d&eacute;fil&eacute; du 20&nbsp;Mai &#8211; Yaound&eacute;'},
      'excerpt': {'rendered': '<p>Suivez le d&eacute;fil&eacute; [&hellip;]</p>'},
      'content': {'rendered': '<p>Texte</p>'},
      '_embedded': {
        'wp:featuredmedia': [
          {
            'source_url': 'https://actu.crtv.cm/full.jpg',
            'media_details': {
              'sizes': {
                'large': {'source_url': 'https://actu.crtv.cm/large.jpg'},
              },
            },
          },
        ],
        'wp:term': [
          [
            {'id': 7, 'taxonomy': 'category', 'slug': 'politique', 'name': 'Politique'},
            {'id': 1, 'taxonomy': 'category', 'slug': 'non-classe', 'name': 'Non classé'},
          ],
          [
            {'id': 9, 'taxonomy': 'post_tag', 'slug': 'x', 'name': 'X'},
          ],
        ],
      },
    });
    expect(n.slug, 'fete-nationale');
    expect(n.title, 'Le défilé du 20 Mai – Yaoundé');
    expect(n.excerpt, 'Suivez le défilé…');
    expect(n.image, 'https://actu.crtv.cm/large.jpg');
    expect(n.publishedAt, DateTime.utc(2026, 5, 20, 9));
    expect(n.categories.map((c) => c.name), ['Politique']);
    expect(n.categories.first.slug, '7');
  });
}
