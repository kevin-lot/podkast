import 'dart:math';

// The parameters of RFC 3492, section 5.
const _base = 36;
const _damp = 700;
const _initialBias = 72;
const _initialN = 128;
const _skew = 38;
const _tMax = 26;
const _tMin = 1;

/// The ASCII form of [host]: each Unicode label becomes `xn--` and its
/// punycode. ASCII labels stay as they are.
String asciiHost(String host) => [
  for (final label in host.toLowerCase().split('.'))
    label.runes.every((r) => r < 0x80) ? label : 'xn--${punycode(label)}',
].join('.');

/// [label] in punycode (RFC 3492), without the `xn--` prefix.
String punycode(String label) {
  final input = label.runes.toList();
  final output = StringBuffer();
  for (final rune in input.where((r) => r < 0x80)) {
    output.writeCharCode(rune);
  }
  final basic = output.length;
  if (basic > 0) output.write('-');
  var handled = basic;
  var n = _initialN;
  var delta = 0;
  var bias = _initialBias;
  while (handled < input.length) {
    final next = input.where((r) => r >= n).reduce(min);
    delta += (next - n) * (handled + 1);
    n = next;
    for (final rune in input) {
      if (rune < n) delta++;
      if (rune != n) continue;
      var q = delta;
      for (var k = _base; ; k += _base) {
        final t = (k - bias).clamp(_tMin, _tMax);
        if (q < t) break;
        output.writeCharCode(_digit(t + (q - t) % (_base - t)));
        q = (q - t) ~/ (_base - t);
      }
      output.writeCharCode(_digit(q));
      bias = _adapt(delta, handled + 1, first: handled == basic);
      delta = 0;
      handled++;
    }
    delta++;
    n++;
  }
  return output.toString();
}

int _adapt(int delta, int points, {required bool first}) {
  var d = first ? delta ~/ _damp : delta ~/ 2;
  d += d ~/ points;
  var k = 0;
  while (d > (_base - _tMin) * _tMax ~/ 2) {
    d ~/= _base - _tMin;
    k += _base;
  }
  return k + (_base - _tMin + 1) * d ~/ (d + _skew);
}

/// The letters a to z, then the digits 0 to 9.
int _digit(int value) => value < 26 ? 0x61 + value : 0x30 + value - 26;
