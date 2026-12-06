/// The chapters of an MP3 file: ID3v2 `CHAP` and `CTOC` frames.
/// `audio_metadata_reader` reads only the chapters of MP4 files.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../models/chapter.dart';

/// The largest tag read: a cover takes some MB, chapters with images more.
const _maxTagBytes = 64 * 1024 * 1024;

/// The chapters of [file]. Empty when it has no ID3v2.3 or v2.4 tag, or
/// no chapters, or cannot be read.
Future<List<Chapter>> id3Chapters(File file) async {
  final tag = await _readTag(file);
  if (tag == null) return const [];
  // A tag with a cover has some MB: not on the isolate of the UI.
  return Isolate.run(() => parseId3Chapters(tag));
}

/// The chapters of an ID3v2 tag, header included. When a top-level `CTOC`
/// exists, only the chapters it lists, also through nested `CTOC` frames.
List<Chapter> parseId3Chapters(Uint8List tag) {
  final size = _tagSize(tag);
  if (size == null || tag.length < 10 + size) return const [];
  final version = tag[3];
  final flags = tag[5];
  var body = Uint8List.sublistView(tag, 10, 10 + size);
  // Version 2.3 makes the whole tag "unsynchronised"; 2.4 each frame.
  if (version == 3 && flags & 0x80 != 0) body = _resync(body);
  final start = flags & 0x40 == 0 ? 0 : _extendedHeaderSize(body, version);
  if (start == null) return const [];

  final frames = _frames(body, start, version);
  final chapters = <String, ({Duration start, String title})>{};
  final tocs = <String, _Toc>{};
  for (final (:data, :id) in frames) {
    switch (id) {
      case 'CHAP':
        if (_chapter(data, version) case (final element, final chapter)) {
          chapters[element] = chapter;
        }
      case 'CTOC':
        if (_toc(data) case final toc?) tocs[toc.element] = toc;
    }
  }
  final top = tocs.values.where((toc) => toc.topLevel).firstOrNull;
  if (top == null) return sortedChapters(chapters.values);
  return sortedChapters([
    for (final element in _listed(top, tocs, {})) ?chapters[element],
  ]);
}

/// The `CHAP` frame: its element id, its start, and the title of its
/// `TIT2` sub-frame.
(String, ({Duration start, String title}))? _chapter(
  Uint8List data,
  int version,
) {
  final end = data.indexOf(0);
  if (end < 0 || end + 17 > data.length) return null;
  final element = latin1.decode(data.sublist(0, end));
  final startMs = ByteData.sublistView(data, end + 1).getUint32(0);
  final title = [
    for (final sub in _frames(data, end + 17, version))
      if (sub.id == 'TIT2') _text(sub.data),
  ].firstOrNull;
  if (title == null) return null;
  return (element, (start: Duration(milliseconds: startMs), title: title));
}

/// The size of the extended header (v2.3: without its size field).
int? _extendedHeaderSize(Uint8List body, int version) {
  if (body.length < 4) return null;
  if (version == 4) return _syncsafe(body, 0);
  return 4 + ByteData.sublistView(body).getUint32(0);
}

/// The size of the frame at [at]. Some writers put a plain size in a
/// version 2.4 tag: it wins when only it ends on a frame boundary.
int _frameSize(Uint8List body, int at, int version) {
  final plain = ByteData.sublistView(body).getUint32(at + 4);
  if (version != 4) return plain;
  final syncsafe = _syncsafe(body, at + 4);
  if (syncsafe == plain || _isBoundary(body, at + 10 + syncsafe)) {
    return syncsafe;
  }
  return _isBoundary(body, at + 10 + plain) ? plain : syncsafe;
}

/// The frames from [start], with their data unsynchronised and without
/// their extra bytes. Compressed and encrypted frames are left out.
List<({Uint8List data, String id})> _frames(
  Uint8List body,
  int start,
  int version,
) {
  final frames = <({Uint8List data, String id})>[];
  var at = start;
  while (at + 10 <= body.length && body[at] != 0) {
    final id = latin1.decode(body.sublist(at, at + 4));
    final size = _frameSize(body, at, version);
    final flags = body[at + 9];
    final dataStart = at + 10;
    at = dataStart + size;
    if (at > body.length) break;
    if (_skipped(flags, version)) continue;
    // Version 2.4: a group byte, then a data length, come first.
    final extra = version == 4
        ? (flags & 0x40 == 0 ? 0 : 1) + (flags & 0x01 == 0 ? 0 : 4)
        : (flags & 0x20 == 0 ? 0 : 1);
    if (extra > size) continue;
    var data = Uint8List.sublistView(body, dataStart + extra, at);
    if (version == 4 && flags & 0x02 != 0) data = _resync(data);
    frames.add((data: data, id: id));
  }
  return frames;
}

/// Whether a frame can end at [at]: the end of the tag, the padding, or
/// the id of the next frame.
bool _isBoundary(Uint8List body, int at) {
  if (at == body.length) return true;
  if (at > body.length) return false;
  // Padding: zeros up to the end of the tag.
  if (body[at] == 0) return body.skip(at).every((byte) => byte == 0);
  if (at + 4 > body.length) return false;
  return body
      .sublist(at, at + 4)
      .every((c) => c >= 0x30 && c <= 0x39 || c >= 0x41 && c <= 0x5A);
}

/// The chapter elements that [toc] lists, in order, through nested tables.
/// [seen] stops a loop of tables.
List<String> _listed(_Toc toc, Map<String, _Toc> tocs, Set<String> seen) {
  if (!seen.add(toc.element)) return const [];
  return [
    for (final entry in toc.entries)
      if (tocs[entry] case final nested?)
        ..._listed(nested, tocs, seen)
      else
        entry,
  ];
}

/// The ID3v2 tag at the start of [file], header included, in one buffer.
Future<Uint8List?> _readTag(File file) async {
  final RandomAccessFile raf;
  try {
    raf = await file.open();
  } on FileSystemException {
    return null;
  }
  try {
    final header = await raf.read(10);
    final size = _tagSize(header);
    if (size == null) return null;
    final tag = Uint8List(10 + size)..setRange(0, 10, header);
    final read = await raf.readInto(tag, 10);
    return read == size ? tag : null;
  } on FileSystemException {
    return null;
  } finally {
    await raf.close();
  }
}

/// Undoes the unsynchronisation: `FF 00` was `FF`.
Uint8List _resync(Uint8List bytes) {
  final out = BytesBuilder(copy: false);
  for (var i = 0; i < bytes.length; i++) {
    out.addByte(bytes[i]);
    if (bytes[i] == 0xFF && i + 1 < bytes.length && bytes[i + 1] == 0) i++;
  }
  return out.takeBytes();
}

bool _skipped(int formatFlags, int version) =>
    version == 4 ? formatFlags & 0x0C != 0 : formatFlags & 0xC0 != 0;

int _syncsafe(Uint8List bytes, int at) =>
    bytes[at] << 21 | bytes[at + 1] << 14 | bytes[at + 2] << 7 | bytes[at + 3];

/// The size of the tag after its header, for ID3v2.3 and v2.4 only: v2.2
/// has no chapters.
int? _tagSize(List<int> header) {
  if (header.length < 10) return null;
  if (latin1.decode(header.sublist(0, 3)) != 'ID3') return null;
  if (header[3] != 3 && header[3] != 4) return null;
  final size = _syncsafe(Uint8List.fromList(header), 6);
  return size > _maxTagBytes ? null : size;
}

/// A text frame: its encoding byte, then the text, up to the first null.
String? _text(Uint8List data) {
  if (data.isEmpty) return null;
  final bytes = data.sublist(1);
  final text = switch (data[0]) {
    0 => latin1.decode(bytes),
    1 => _utf16(bytes, bigEndian: false),
    2 => _utf16(bytes, bigEndian: true),
    3 => utf8.decode(bytes, allowMalformed: true),
    _ => null,
  };
  return text?.split('\u0000').first;
}

/// The `CTOC` frame: its element id, whether it is the top level, and its
/// entries: element ids.
_Toc? _toc(Uint8List data) {
  final end = data.indexOf(0);
  if (end < 0 || end + 3 > data.length) return null;
  final entries = <String>[];
  var at = end + 3;
  for (var i = 0; i < data[end + 2]; i++) {
    final childEnd = data.indexOf(0, at);
    if (childEnd < 0) return null;
    entries.add(latin1.decode(data.sublist(at, childEnd)));
    at = childEnd + 1;
  }
  return _Toc(
    element: latin1.decode(data.sublist(0, end)),
    entries: entries,
    topLevel: data[end + 1] & 0x02 != 0,
  );
}

/// UTF-16: a byte order mark first, else [bigEndian].
String _utf16(Uint8List bytes, {required bool bigEndian}) {
  var big = bigEndian;
  var start = 0;
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    big = false;
    start = 2;
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    big = true;
    start = 2;
  }
  final units = [
    for (var i = start; i + 1 < bytes.length; i += 2)
      big ? bytes[i] << 8 | bytes[i + 1] : bytes[i + 1] << 8 | bytes[i],
  ];
  return String.fromCharCodes(units);
}

/// A table of contents: a `CTOC` frame.
class _Toc {
  const _Toc({
    required this.element,
    required this.entries,
    required this.topLevel,
  });

  final String element;
  final List<String> entries;
  final bool topLevel;
}
