/// Subscriptions as OPML, the list every podcast app reads and writes: see
/// [writeOpml] and [readOpml].
library;

import 'dart:io' show HttpDate;

import 'package:xml/xml.dart';

import '../models/podcast.dart';

/// [podcasts] as an OPML 2.0 document: one `rss` outline per feed, with
/// its title (and site), in the order given.
String writeOpml(List<Podcast> podcasts, {required DateTime now}) {
  final builder = XmlBuilder()
    ..processing('xml', 'version="1.0" encoding="UTF-8"');
  builder.element(
    'opml',
    attributes: {'version': '2.0'},
    nest: () {
      builder.element(
        'head',
        nest: () {
          builder.element('title', nest: 'Podkast subscriptions');
          builder.element('dateCreated', nest: HttpDate.format(now));
        },
      );
      builder.element(
        'body',
        nest: () {
          for (final podcast in podcasts) {
            builder.element(
              'outline',
              attributes: {
                'htmlUrl': ?podcast.link?.toString(),
                'text': podcast.title,
                'title': podcast.title,
                'type': 'rss',
                'xmlUrl': podcast.feedUrl.toString(),
              },
            );
          }
        },
      );
    },
  );
  return builder.buildDocument().toXmlString(pretty: true);
}

/// The feeds of an OPML document, in its order, once each: every outline
/// with an `xmlUrl`, folders (outlines holding outlines) included. Throws
/// a [FormatException] when it isn't OPML.
List<Podcast> readOpml(String text) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(text);
  } on XmlException catch (e) {
    throw FormatException('Invalid XML: ${e.message}');
  }
  final body = document.getElement('opml')?.getElement('body');
  if (body == null) throw const FormatException('Not an OPML file');

  final seen = <Uri>{};
  return [
    for (final outline in body.findAllElements('outline'))
      if (_feedOf(outline) case final podcast? when seen.add(podcast.feedUrl))
        podcast,
  ];
}

Podcast? _feedOf(XmlElement outline) {
  final url = Uri.tryParse(outline.getAttribute('xmlUrl')?.trim() ?? '');
  if (url == null || !url.isScheme('http') && !url.isScheme('https')) {
    return null;
  }
  final title = [outline.getAttribute('title'), outline.getAttribute('text')]
      .map((t) => t?.trim() ?? '')
      .firstWhere((t) => t.isNotEmpty, orElse: () => url.host);
  final site = outline.getAttribute('htmlUrl')?.trim();
  return Podcast(
    title: title,
    feedUrl: url,
    link: site == null || site.isEmpty ? null : Uri.tryParse(site),
  );
}
