import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meteok/src/providers.dart';
import 'package:meteok/src/ui/rain_map.dart';

void main() {
  test('a new key or a new reading is a new image: it loads again', () {
    final address = Uri.parse('https://example.com/GetMap?time=1');
    final image = RainImage(address, 'a-key', 1);
    expect(RainImage(address, 'a-key', 1), image);
    expect(RainImage(address, 'a-key', 1).hashCode, image.hashCode);
    expect(RainImage(address, 'new-key', 1), isNot(image));
    expect(RainImage(address, 'a-key', 2), isNot(image));
  });

  test('a map that goes does not stop the tiles of the next one', () async {
    final container = ProviderContainer.test(
      overrides: [
        httpClientProvider.overrideWithValue(
          MockClient((_) async => http.Response('a tile', 200)),
        ),
      ],
    );
    final tiles = container.read(mapTilesProvider);
    // As TileLayer does when it leaves the screen.
    tiles.dispose();
    final dynamic image = tiles.getImageWithCancelLoadingSupport(
      const TileCoordinates(256, 184, 9),
      TileLayer(urlTemplate: 'https://example.com/{z}/{x}/{y}.png'),
      Completer<void>().future,
    );
    // flutter_map does not export the type of the image.
    // ignore: avoid_dynamic_calls
    final client = image.httpClient as http.Client;
    final tile = await client.get(Uri.parse('https://example.com/9/256/184'));
    expect(tile.body, 'a tile');
  });
}
