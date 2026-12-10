import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/models/episode.dart';

void main() {
  test('fromJson reads the image and the link when they are text', () {
    final episode = Episode.fromJson({
      'audioUrl': 'https://x/a.mp3',
      'guid': 'g',
      'imageUrl': 'https://x/art.png',
      'link': 'https://x/page',
      'title': 'T',
    });
    expect(episode.imageUrl, Uri.parse('https://x/art.png'));
    expect(episode.link, Uri.parse('https://x/page'));
  });

  test('fromJson: no image or link when absent or not text', () {
    final absent = Episode.fromJson({
      'audioUrl': 'https://x/a.mp3',
      'guid': 'g',
      'title': 'T',
    });
    expect(absent.imageUrl, isNull);
    expect(absent.link, isNull);
    final wrong = Episode.fromJson({
      'audioUrl': 'https://x/a.mp3',
      'guid': 'g',
      'imageUrl': 1,
      'link': 2,
      'title': 'T',
    });
    expect(wrong.imageUrl, isNull);
    expect(wrong.link, isNull);
  });
}
