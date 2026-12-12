/// Render-only Persian digits (docs/DESIGN.md section 4, rule 8). The text a
/// calculator returns, what is copied and what is typed never goes through
/// here: only the text a result is drawn with does.
library;

const int _asciiZero = 0x30;
const int _asciiNine = 0x39;
const int _persianZero = 0x06F0;
const int _persianNine = 0x06F9;

/// Persian forms of the comma, the decimal point and the percent sign.
const String persianThousands = '\u066C';
const String persianDecimal = '\u066B';
const String persianPercent = '\u066A';

bool _isDigit(int unit) =>
    (unit >= _asciiZero && unit <= _asciiNine) ||
    (unit >= _persianZero && unit <= _persianNine);

/// LRI, RLI, FSI and PDI: the isolates that wrap numbers inside Persian text
/// (docs/DESIGN.md section 10, rule 3). They do not separate a number from the
/// sign or the unit written next to it.
bool _isIsolate(int unit) => unit >= 0x2066 && unit <= 0x2069;

/// [text] written entirely as a number (a layout part of a core cell, such as
/// `1,234`, `.50` or `%`): every 0-9, comma, point and percent sign is
/// mapped, whatever its neighbours are. Other characters stay.
String persianNumber(String text) {
  final out = StringBuffer();
  for (final unit in text.codeUnits) {
    out.writeCharCode(_mapUnit(unit));
  }
  return out.toString();
}

int _mapUnit(int unit) {
  if (unit >= _asciiZero && unit <= _asciiNine) {
    return _persianZero + (unit - _asciiZero);
  }
  return switch (unit) {
    0x2C => 0x066C,
    0x2E => 0x066B,
    0x25 => 0x066A,
    _ => unit,
  };
}

/// [text] as a sentence or a mixed text (a verdict, a word cell, a label):
/// every 0-9 is mapped, but a comma or a point only between two digits (so a
/// full stop or a list comma stays) and a percent sign only right after a
/// digit. Isolates are looked through, so `LRI 12.5 PDI` and `LRI 12 PDI %`
/// are read like `12.5` and `12%`.
String persianText(String text) {
  final units = text.codeUnits;
  final out = StringBuffer();
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit == 0x2C || unit == 0x2E) {
      out.writeCharCode(
        _digitAt(units, i, -1) && _digitAt(units, i, 1) ? _mapUnit(unit) : unit,
      );
    } else if (unit == 0x25) {
      out.writeCharCode(_digitAt(units, i, -1) ? _mapUnit(unit) : unit);
    } else {
      out.writeCharCode(_mapUnit(unit));
    }
  }
  return out.toString();
}

/// Whether the nearest character of [units] on the [step] side of [i], not
/// counting isolates, is a digit.
bool _digitAt(List<int> units, int i, int step) {
  var j = i + step;
  while (j >= 0 && j < units.length && _isIsolate(units[j])) {
    j += step;
  }
  return j >= 0 && j < units.length && _isDigit(units[j]);
}
