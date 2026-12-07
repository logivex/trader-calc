/// Trader Calc core: pure Dart, platform independent.
///
/// Every public function here must reproduce the golden vectors in `/golden`
/// (the frozen specification of this core).
library;

export 'src/calculators/c_comp.dart';
export 'src/calculators/c_dca.dart';
export 'src/calculators/c_dd.dart';
export 'src/calculators/c_fib.dart';
export 'src/calculators/c_fund.dart';
export 'src/calculators/c_kelly.dart';
export 'src/calculators/c_liq.dart';
export 'src/calculators/c_mc.dart';
export 'src/calculators/c_pivot.dart';
export 'src/calculators/c_pnl.dart';
export 'src/calculators/c_quick.dart';
export 'src/calculators/c_rr.dart';
export 'src/calculators/c_scale.dart';
export 'src/calculators/c_size.dart';
export 'src/calculators/registry.dart';
export 'src/expression.dart';
export 'src/format.dart';
export 'src/messages.dart';
export 'src/mt19937.dart';
export 'src/numparse.dart';
export 'src/outcome.dart';
export 'src/settings.dart';
export 'src/stats.dart';
