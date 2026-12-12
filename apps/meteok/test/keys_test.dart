import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:meteok/src/keys.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  test(
    'a key is kept without its spaces, and read at the next start',
    () async {
      final keys = MeteoFranceKeys();
      await keys.save(MeteoFranceKey.portal, '  a-key \n');
      expect(keys[MeteoFranceKey.portal], 'a-key');

      final next = MeteoFranceKeys();
      await next.load();
      expect(next[MeteoFranceKey.portal], 'a-key');
    },
  );

  test('an empty key, or Remove, forgets the key', () async {
    final keys = MeteoFranceKeys();
    await keys.save(MeteoFranceKey.portal, 'a-key');
    await keys.save(MeteoFranceKey.portal, '  ');
    expect(keys[MeteoFranceKey.portal], isNull);
    await keys.save(MeteoFranceKey.portal, 'a-key');
    await keys.remove(MeteoFranceKey.portal);
    expect(keys[MeteoFranceKey.portal], isNull);

    final next = MeteoFranceKeys();
    await next.load();
    expect(next[MeteoFranceKey.portal], isNull);
  });

  test('the listeners know each change', () async {
    final keys = MeteoFranceKeys();
    var changes = 0;
    keys.addListener(() => changes++);
    await keys.save(MeteoFranceKey.portal, 'a-key');
    await keys.remove(MeteoFranceKey.portal);
    expect(changes, 2);
  });

  test('the storage does not answer: no key, and the app starts', () async {
    SharedPreferencesAsyncPlatform.instance = _BrokenPreferences();
    final keys = MeteoFranceKeys();
    await keys.load();
    expect(keys[MeteoFranceKey.portal], isNull);
  });
}

base class _BrokenPreferences extends InMemorySharedPreferencesAsync {
  _BrokenPreferences() : super.empty();

  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) =>
      throw PlatformException(code: 'damaged');
}
