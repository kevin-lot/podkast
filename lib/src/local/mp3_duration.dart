import 'dart:io';
import 'dart:typed_data';

/// Computes an MP3 file's duration from its MPEG frame headers.
///
/// Replaces `audio_metadata_reader`'s estimate, which is wrong for CBR files
/// whose first frame is a LAME "Info" header encoded at a different bitrate
/// (LAME does this at low bitrates, e.g. 56 kbit/s for a 32 kbit/s file).
///
/// In order of precision:
/// 1. a `Xing`/`Info` or `VBRI` header with a frame count (exact, CBR or VBR);
/// 2. otherwise the bitrate of the first audio frame and the audio size (CBR).
///
/// Returns `null` when no valid MPEG audio frame is found.
Duration? mp3Duration(File file) {
  final RandomAccessFile raf;
  try {
    raf = file.openSync();
  } on FileSystemException {
    return null;
  }
  try {
    return _duration(raf);
  } on FileSystemException {
    return null;
  } finally {
    raf.closeSync();
  }
}

/// How far past the tags to look for the first frame.
const _syncSearchWindow = 64 * 1024;

Duration? _duration(RandomAccessFile raf) {
  final length = raf.lengthSync();
  final audioStart = _id3v2Size(raf);
  final audioEnd = length - (_hasId3v1(raf, length) ? 128 : 0);

  raf.setPositionSync(audioStart);
  final window = raf.readSync(_syncSearchWindow);
  final first = _findFrame(window, 0);
  if (first == null) return null;
  final (offset, header) = first;

  // Xing/Info sits right after the side information; VBRI at a fixed 32.
  final tagOffset = offset + 4 + header.sideInfoSize;
  final frames =
      _xingFrameCount(window, tagOffset) ??
      _vbriFrameCount(window, offset + 36);
  if (frames != null && frames > 0) {
    // LAME stores the silence it added at both ends; drop it to match the
    // decoded length (what ffprobe and the players report).
    final samples =
        frames * header.samplesPerFrame - _lameGapSamples(window, tagOffset);
    return _microseconds(samples / header.sampleRate);
  }

  // No frame count: assume CBR. If the first frame is a tag frame without a
  // count, its bitrate may differ, so measure from the next frame.
  var dataStart = audioStart + offset;
  var bitrate = header.bitrate;
  if (_hasTag(window, tagOffset) || _hasVbri(window, offset + 36)) {
    final next = _findFrame(window, offset + header.frameLength);
    if (next == null) return null;
    dataStart = audioStart + next.$1;
    bitrate = next.$2.bitrate;
  }
  final audioBytes = audioEnd - dataStart;
  if (audioBytes <= 0) return null;
  return _microseconds(audioBytes * 8 / bitrate);
}

Duration _microseconds(double seconds) =>
    Duration(microseconds: (seconds * Duration.microsecondsPerSecond).round());

int _id3v2Size(RandomAccessFile raf) {
  raf.setPositionSync(0);
  final h = raf.readSync(10);
  if (h.length < 10 || h[0] != 0x49 || h[1] != 0x44 || h[2] != 0x33) return 0;
  final size = (h[6] << 21) | (h[7] << 14) | (h[8] << 7) | h[9];
  final hasFooter = h[5] & 0x10 != 0;
  return 10 + size + (hasFooter ? 10 : 0);
}

bool _hasId3v1(RandomAccessFile raf, int length) {
  if (length < 128) return false;
  raf.setPositionSync(length - 128);
  final t = raf.readSync(3);
  return t.length == 3 && t[0] == 0x54 && t[1] == 0x41 && t[2] == 0x47;
}

/// First valid frame header at or after [start], confirmed by a second
/// header right after it (random bytes often look like a sync word).
(int, _FrameHeader)? _findFrame(Uint8List bytes, int start) {
  for (var i = start; i + 4 <= bytes.length; i++) {
    if (bytes[i] != 0xFF) continue;
    final header = _FrameHeader.parse(bytes, i);
    if (header == null) continue;
    final next = i + header.frameLength;
    if (next + 4 <= bytes.length && _FrameHeader.parse(bytes, next) == null) {
      continue;
    }
    return (i, header);
  }
  return null;
}

bool _matches(Uint8List b, int at, String tag) {
  if (at < 0 || at + tag.length > b.length) return false;
  for (var i = 0; i < tag.length; i++) {
    if (b[at + i] != tag.codeUnitAt(i)) return false;
  }
  return true;
}

bool _hasTag(Uint8List b, int at) =>
    _matches(b, at, 'Xing') || _matches(b, at, 'Info');

bool _hasVbri(Uint8List b, int at) => _matches(b, at, 'VBRI');

int? _xingFrameCount(Uint8List b, int at) {
  if (!_hasTag(b, at) || at + 12 > b.length) return null;
  final flags = _uint32(b, at + 4);
  return flags & 0x1 != 0 ? _uint32(b, at + 8) : null;
}

/// Encoder delay + padding from the LAME extension of a Xing/Info header,
/// or 0 when absent. Written by LAME, and by ffmpeg when encoding (`Lavc`)
/// or remuxing (`Lavf`).
int _lameGapSamples(Uint8List b, int at) {
  final flags = _uint32(b, at + 4);
  // The extension follows the optional frames, bytes, TOC and quality fields.
  var lame = at + 8;
  if (flags & 0x1 != 0) lame += 4;
  if (flags & 0x2 != 0) lame += 4;
  if (flags & 0x4 != 0) lame += 100;
  if (flags & 0x8 != 0) lame += 4;
  if (!(_matches(b, lame, 'LAME') ||
          _matches(b, lame, 'Lavc') ||
          _matches(b, lame, 'Lavf')) ||
      lame + 24 > b.length) {
    return 0;
  }
  // 12-bit delay and 12-bit padding, 21 bytes into the extension.
  final d = lame + 21;
  final delay = (b[d] << 4) | (b[d + 1] >> 4);
  final padding = ((b[d + 1] & 0x0F) << 8) | b[d + 2];
  return delay + padding;
}

int? _vbriFrameCount(Uint8List b, int at) {
  if (!_hasVbri(b, at) || at + 18 > b.length) return null;
  return _uint32(b, at + 14);
}

int _uint32(Uint8List b, int at) =>
    (b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3];

enum _Version { mpeg1, mpeg2, mpeg25 }

/// Bitrates in kbit/s, indexed by the 4-bit header field (0 = free, 15 = bad).
const _bitratesV1 = {
  1: [0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448],
  2: [0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384],
  3: [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
};
const _bitratesV2 = {
  1: [0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256],
  2: [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
  3: [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
};
const _sampleRates = {
  _Version.mpeg1: [44100, 48000, 32000],
  _Version.mpeg2: [22050, 24000, 16000],
  _Version.mpeg25: [11025, 12000, 8000],
};

class _FrameHeader {
  const _FrameHeader({
    required this.version,
    required this.layer,
    required this.bitrate,
    required this.sampleRate,
    required this.padding,
    required this.mono,
  });

  final _Version version;
  final int layer;

  /// In bit/s.
  final int bitrate;
  final int sampleRate;
  final bool padding;
  final bool mono;

  static _FrameHeader? parse(Uint8List b, int at) {
    if (at + 4 > b.length || b[at] != 0xFF || b[at + 1] & 0xE0 != 0xE0) {
      return null;
    }
    final version = switch ((b[at + 1] >> 3) & 0x3) {
      0 => _Version.mpeg25,
      2 => _Version.mpeg2,
      3 => _Version.mpeg1,
      _ => null, // reserved
    };
    final layer = switch ((b[at + 1] >> 1) & 0x3) {
      1 => 3,
      2 => 2,
      3 => 1,
      _ => null, // reserved
    };
    final bitrateIndex = b[at + 2] >> 4;
    final sampleRateIndex = (b[at + 2] >> 2) & 0x3;
    if (version == null ||
        layer == null ||
        bitrateIndex == 0 ||
        bitrateIndex == 15 ||
        sampleRateIndex == 3) {
      return null;
    }
    final table = version == _Version.mpeg1 ? _bitratesV1 : _bitratesV2;
    return _FrameHeader(
      version: version,
      layer: layer,
      bitrate: table[layer]![bitrateIndex] * 1000,
      sampleRate: _sampleRates[version]![sampleRateIndex],
      padding: (b[at + 2] >> 1) & 0x1 == 1,
      mono: (b[at + 3] >> 6) == 3,
    );
  }

  int get samplesPerFrame => switch (layer) {
    1 => 384,
    2 => 1152,
    _ => version == _Version.mpeg1 ? 1152 : 576,
  };

  int get frameLength {
    final pad = padding ? 1 : 0;
    if (layer == 1) return (12 * bitrate ~/ sampleRate + pad) * 4;
    final factor = layer == 3 && version != _Version.mpeg1 ? 72 : 144;
    return factor * bitrate ~/ sampleRate + pad;
  }

  /// Layer III side information, between the header and the Xing tag.
  int get sideInfoSize =>
      version == _Version.mpeg1 ? (mono ? 17 : 32) : (mono ? 9 : 17);
}
