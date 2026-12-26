import 'dart:convert';
import 'dart:typed_data';

/// Takes only the sound out of an MP4 video, without changing its quality, so that the pictures
/// never leave the phone and far less data is sent.
///
/// Returns an AAC file, or null when the video has no sound or keeps it in another format.
Uint8List? soundOnly(Uint8List video) {
  try {
    final file = _Box(ByteData.sublistView(video), 0, video.length);
    for (final track in file.child('moov')?.children('trak') ?? const <_Box>[]) {
      final media = track.child('mdia');
      final kind = media?.child('hdlr');
      if (kind == null || kind.text(8) != 'soun') continue;
      final table = media!.child('minf')?.child('stbl');
      return table == null ? null : _aac(video, table);
    }
  } on RangeError {
    // Cut off or unusual: treated like any other format we cannot read.
  }
  return null;
}

Uint8List? _aac(Uint8List video, _Box table) {
  final format = _format(table.child('stsd'));
  final sizes = table.child('stsz'), groups = table.child('stsc');
  final near = table.child('stco'), far = table.child('co64');
  final places = near ?? far;
  if (format == null || sizes == null || groups == null || places == null) return null;

  final sameSize = sizes.number(4), count = sizes.number(8);
  final chunks = places.number(4), entries = groups.number(4);
  final out = BytesBuilder();
  var sample = 0, entry = 0;
  for (var chunk = 1; chunk <= chunks; chunk++) {
    // Each entry says how many pieces every chunk holds, from its first chunk onwards.
    while (entry + 1 < entries && groups.number(8 + (entry + 1) * 12) <= chunk) {
      entry++;
    }
    var place = near != null ? near.number(4 + chunk * 4) : far!.long(chunk * 8);
    for (var left = groups.number(12 + entry * 12); left > 0 && sample < count; left--) {
      final size = sameSize != 0 ? sameSize : sizes.number(12 + sample * 4);
      out
        ..add(_header(format, size))
        ..add(Uint8List.sublistView(video, place, place + size));
      place += size;
      sample++;
    }
  }
  return sample == 0 ? null : out.takeBytes();
}

typedef _Format = ({int profile, int rate, int channels});

/// Reads the decoder settings, which sit in nested "descriptors" inside the esds box.
_Format? _format(_Box? descriptions) {
  if (descriptions == null) return null;
  final bytes = descriptions.bytes;
  final mark = latin1.decode(bytes).indexOf('esds');
  if (mark < 0) return null;
  var at = mark + 8;
  for (final (tag, skip) in const [(3, 3), (4, 13), (5, 0)]) {
    if (bytes[at++] != tag) return null;
    while (bytes[at++] & 0x80 != 0) {} // the length, which can take several bytes
    at += skip;
  }
  final settings = (bytes[at] << 8) | bytes[at + 1];
  final kind = settings >> 11, rate = (settings >> 7) & 15, channels = (settings >> 3) & 15;
  // 5 and 29 are plain AAC with extras on top, which players find by themselves.
  final profile = kind == 5 || kind == 29 ? 2 : kind;
  if (profile < 1 || profile > 4 || rate > 12 || channels < 1 || channels > 7) return null;
  return (profile: profile, rate: rate, channels: channels);
}

/// The 7 bytes that must stand before every piece of sound in an AAC file (ADTS).
List<int> _header(_Format format, int size) {
  final length = size + 7;
  return [
    0xFF,
    0xF1,
    (format.profile - 1) << 6 | format.rate << 2 | format.channels >> 2,
    (format.channels & 3) << 6 | length >> 11,
    (length >> 3) & 0xFF,
    (length & 7) << 5 | 0x1F,
    0xFC,
  ];
}

/// One part of an MP4 file: a length, a four-letter name, and content.
class _Box {
  _Box(this._data, this._start, this._end);

  final ByteData _data;
  final int _start, _end;

  Uint8List get bytes => Uint8List.sublistView(_data, _start, _end);
  int number(int at) => _data.getUint32(_start + at);
  int long(int at) => number(at) * 0x100000000 + number(at + 4);
  String text(int at) => latin1.decode(Uint8List.sublistView(_data, _start + at, _start + at + 4));

  _Box? child(String name) => children(name).firstOrNull;

  Iterable<_Box> children(String name) sync* {
    var at = 0;
    while (_start + at + 8 <= _end) {
      var size = number(at), header = 8;
      if (size == 1) {
        size = long(at + 8);
        header = 16;
      } else if (size == 0) {
        size = _end - _start - at; // reaches to the end of the file
      }
      if (size < header || _start + at + size > _end) return;
      if (text(at + 4) == name) yield _Box(_data, _start + at + header, _start + at + size);
      at += size;
    }
  }
}
