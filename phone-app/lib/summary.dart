/// A piece of a summary. Gemini and Claude write plain text; this finds the steps and code in it.
sealed class Part {
  const Part(this.text);

  final String text;
}

class Words extends Part {
  const Words(super.text);

  /// A short line that introduces what follows.
  bool get isHeading => text.length < 60 && text.endsWith(':');
}

/// Something to do or collect, which the person can tick off.
class Point extends Part {
  const Point(super.text, this.mark);

  /// Its number, or nothing for a plain point.
  final String mark;
}

class Code extends Part {
  const Code(super.text);
}

final _step = RegExp(r'^\s*(?:[-*•–]|(\d{1,2})[.)])\s+(.+)$');
final _bold = RegExp(r'(?<![\w*])\*\*(\S(?:.*?\S)?)\*\*(?![\w*])');

List<Part> partsOf(String summary) {
  final parts = <Part>[], code = <String>[];
  var inCode = false;
  void endCode() {
    if (code.isNotEmpty) parts.add(Code(code.join('\n')));
    code.clear();
  }

  for (final line in summary.split('\n')) {
    if (line.trimLeft().startsWith('```')) {
      endCode();
      inCode = !inCode;
    } else if (inCode) {
      code.add(line);
    } else if (line.trim().isNotEmpty) {
      final clean = line.replaceAllMapped(_bold, (match) => match[1]!);
      final step = _step.firstMatch(clean);
      parts.add(step == null ? Words(clean.trim()) : Point(step[2]!.trim(), step[1] ?? ''));
    }
  }
  endCode();
  return parts;
}
