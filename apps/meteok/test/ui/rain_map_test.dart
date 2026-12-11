import 'package:flutter_test/flutter_test.dart';
import 'package:meteok/src/ui/rain_map.dart';

void main() {
  final address = Uri.parse('https://example.com/GetMap?time=1');

  test('a new key is a new image: it loads again', () {
    expect(RainImage(address, 'a-key'), RainImage(address, 'a-key'));
    expect(
      RainImage(address, 'a-key').hashCode,
      RainImage(address, 'a-key').hashCode,
    );
    expect(RainImage(address, 'a-key'), isNot(RainImage(address, 'new-key')));
  });
}
