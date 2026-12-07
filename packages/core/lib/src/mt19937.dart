/// Mersenne Twister, bit-compatible with CPython's `random.Random(seed)` (and
/// NumPy's legacy `RandomState`).
///
/// Required so Monte Carlo runs with the same seed give the same results as
/// the original implementation (`golden/mc.json`, `rng` section).
///
/// * seeding: `init_genrand(19650218)` then `init_by_array(key)` where `key` is
///   `abs(seed)` split into 32-bit words, least significant first
///   (`123456789012` -> `[3197704724, 28]`, `2^32` -> `[0, 1]`, `0` -> `[0]`)
/// * output: `random()` = `genrand_res53` = `(a >> 5, b >> 6)` ->
///   `(a * 67108864 + b) / 9007199254740992`
///
/// Native targets only: the 32-bit multiplications overflow 2^53 on
/// Dart-for-web. Every product is masked with `0xFFFFFFFF`.
class MersenneTwister {
  /// Seeds the generator like `random.Random(seed)` does for an integer seed:
  /// `init_genrand(19650218)`, then `init_by_array(key)`.
  MersenneTwister.fromKey(List<int> key) {
    if (key.isEmpty) throw ArgumentError.value(key, 'key', 'must not be empty');
    _initGenrand(19650218);
    _initByArray(key);
  }

  static const int _n = 624;
  static const int _m = 397;
  static const int _mask32 = 0xFFFFFFFF;
  static const int _matrixA = 0x9908b0df;
  static const int _upper = 0x80000000;
  static const int _lower = 0x7fffffff;

  static const int _minInt = -9223372036854775808;
  static const double _two63 = 9223372036854775808.0;

  final List<int> _mt = List<int>.filled(_n, 0);
  int _index = _n;

  /// Splits [seed] into the 32-bit key words CPython uses: `abs(seed)`, least
  /// significant word first, `0 -> [0]`.
  ///
  /// The reference does `int(seed)` on a parsed number, so a `double` is
  /// truncated toward zero first. Values with `abs >= 2^63` do not fit Dart's
  /// `int`; they go through `BigInt.from(double)` (exact: such doubles are
  /// whole numbers). Non-finite doubles throw [ArgumentError] (the reference's
  /// `int(nan)` / `int(inf)` raise).
  static List<int> keyFromSeed(num seed) {
    if (seed is double) {
      if (!seed.isFinite) {
        throw ArgumentError.value(seed, 'seed', 'must be finite');
      }
      final t = seed.truncateToDouble();
      if (t.abs() >= _two63) return _keyFromBig(BigInt.from(t).abs());
      return _keyFromInt(t.toInt());
    }
    final i = seed as int;
    if (i == _minInt) return _keyFromBig(BigInt.from(i).abs());
    return _keyFromInt(i);
  }

  /// [n] is not `int.minValue` (its absolute value would overflow).
  static List<int> _keyFromInt(int n) {
    var v = n < 0 ? -n : n;
    if (v == 0) return [0];
    final key = <int>[];
    while (v > 0) {
      key.add(v & _mask32);
      v >>= 32;
    }
    return key;
  }

  static List<int> _keyFromBig(BigInt n) {
    var v = n.abs();
    if (v == BigInt.zero) return [0];
    final mask = BigInt.from(_mask32);
    final key = <int>[];
    while (v > BigInt.zero) {
      key.add((v & mask).toInt());
      v >>= 32;
    }
    return key;
  }

  void _initGenrand(int s) {
    _mt[0] = s & _mask32;
    for (var i = 1; i < _n; i++) {
      final prev = _mt[i - 1];
      _mt[i] = ((1812433253 * (prev ^ (prev >> 30)) & _mask32) + i) & _mask32;
    }
    _index = _n;
  }

  void _initByArray(List<int> key) {
    final keyLength = key.length;
    var i = 1;
    var j = 0;
    for (var k = _n > keyLength ? _n : keyLength; k > 0; k--) {
      final prev = _mt[i - 1];
      final mixed = ((prev ^ (prev >> 30)) * 1664525) & _mask32;
      _mt[i] = ((_mt[i] ^ mixed) + (key[j] & _mask32) + j) & _mask32;
      i++;
      j++;
      if (i >= _n) {
        _mt[0] = _mt[_n - 1];
        i = 1;
      }
      if (j >= keyLength) j = 0;
    }
    for (var k = _n - 1; k > 0; k--) {
      final prev = _mt[i - 1];
      final mixed = ((prev ^ (prev >> 30)) * 1566083941) & _mask32;
      _mt[i] = ((_mt[i] ^ mixed) - i) & _mask32;
      i++;
      if (i >= _n) {
        _mt[0] = _mt[_n - 1];
        i = 1;
      }
    }
    _mt[0] = 0x80000000; // MSB is 1: assures a non-zero initial array
    _index = _n;
  }

  void _generate() {
    int y;
    var kk = 0;
    for (; kk < _n - _m; kk++) {
      y = (_mt[kk] & _upper) | (_mt[kk + 1] & _lower);
      _mt[kk] = _mt[kk + _m] ^ (y >> 1) ^ ((y & 1) != 0 ? _matrixA : 0);
    }
    for (; kk < _n - 1; kk++) {
      y = (_mt[kk] & _upper) | (_mt[kk + 1] & _lower);
      _mt[kk] = _mt[kk + (_m - _n)] ^ (y >> 1) ^ ((y & 1) != 0 ? _matrixA : 0);
    }
    y = (_mt[_n - 1] & _upper) | (_mt[0] & _lower);
    _mt[_n - 1] = _mt[_m - 1] ^ (y >> 1) ^ ((y & 1) != 0 ? _matrixA : 0);
    _index = 0;
  }

  /// `genrand_int32`: next tempered 32-bit output.
  int _nextInt32() {
    if (_index >= _n) _generate();
    var y = _mt[_index++];
    y ^= y >> 11;
    y ^= (y << 7) & 0x9d2c5680;
    y ^= (y << 15) & 0xefc60000;
    y ^= y >> 18;
    return y & _mask32;
  }

  /// Next uniform double in [0, 1) with 53-bit resolution (`random.random()`).
  double nextDouble() {
    final a = _nextInt32() >> 5;
    final b = _nextInt32() >> 6;
    return (a * 67108864 + b) / 9007199254740992;
  }
}
