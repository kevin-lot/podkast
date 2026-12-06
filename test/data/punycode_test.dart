import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/data/punycode.dart';

void main() {
  test('asciiHost encodes the Unicode labels only', () {
    expect(asciiHost('пример.рф'), 'xn--e1afmkfd.xn--p1ai');
    expect(asciiHost('Podcast.MÜNCHEN.de'), 'podcast.xn--mnchen-3ya.de');
    expect(
      asciiHost('relire-tintin.lepodcast.fr'),
      'relire-tintin.lepodcast.fr',
    );
  });

  test('punycode gives the values of RFC 3492', () {
    // Examples of RFC 3492, section 7.1, in lowercase.
    expect(punycode('他们为什么不说中文'), 'ihqwcrb4cv8a8dqg056pqjye');
    expect(
      punycode('pročprostěnemluvíčesky'),
      'proprostnemluvesky-uyb24dma41a',
    );
    expect(punycode('bücher'), 'bcher-kva');
  });
}
