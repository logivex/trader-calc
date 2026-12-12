/// The numbers of the Monte Carlo fan chart, read from the core's `ctx['mc']`
/// (Python `draw_fan`). No widgets here.
library;

/// Percentile bands of the balance at the sampled trade numbers [idxs].
/// Every list has one value per entry of [idxs].
class FanChartData {
  const FanChartData({
    required this.idxs,
    required this.start,
    required this.p5,
    required this.p25,
    required this.p50,
    required this.p75,
    required this.p95,
  });

  /// Trade number of each point; the first is 0, the last the trade count.
  final List<int> idxs;

  /// Starting balance.
  final double start;

  final List<double> p5;
  final List<double> p25;
  final List<double> p50;
  final List<double> p75;
  final List<double> p95;

  /// Null (empty frame) unless `ctx['mc']` holds at least two trade numbers, a
  /// finite start and all five bands, each finite and as long as `idxs`.
  static FanChartData? fromCtx(Map<String, Object?> ctx) {
    final mc = ctx['mc'];
    if (mc is! Map) return null;
    final rawIdxs = mc['idxs'];
    final start = mc['start'];
    final bands = mc['bands'];
    if (rawIdxs is! List || rawIdxs.length < 2) return null;
    if (start is! num || !start.isFinite || bands is! Map) return null;
    final idxs = <int>[];
    for (final i in rawIdxs) {
      if (i is! int) return null;
      idxs.add(i);
    }

    List<double>? band(String key) {
      final raw = bands[key];
      if (raw is! List || raw.length != idxs.length) return null;
      final values = <double>[];
      for (final v in raw) {
        if (v is! num || !v.isFinite) return null;
        values.add(v.toDouble());
      }
      return values;
    }

    final p5 = band('5');
    final p25 = band('25');
    final p50 = band('50');
    final p75 = band('75');
    final p95 = band('95');
    if (p5 == null ||
        p25 == null ||
        p50 == null ||
        p75 == null ||
        p95 == null) {
      return null;
    }
    return FanChartData(
      idxs: idxs,
      start: start.toDouble(),
      p5: p5,
      p25: p25,
      p50: p50,
      p75: p75,
      p95: p95,
    );
  }
}
