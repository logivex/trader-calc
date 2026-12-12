// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'journal_database.dart';

// ignore_for_file: type=lint
class $JournalTradesTable extends JournalTrades
    with TableInfo<$JournalTradesTable, JournalRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $JournalTradesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _tsMeta = const VerificationMeta('ts');
  @override
  late final GeneratedColumn<String> ts = GeneratedColumn<String>(
      'ts', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _symMeta = const VerificationMeta('sym');
  @override
  late final GeneratedColumn<String> sym = GeneratedColumn<String>(
      'sym', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _sideMeta = const VerificationMeta('side');
  @override
  late final GeneratedColumn<String> side = GeneratedColumn<String>(
      'side', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _entryMeta = const VerificationMeta('entry');
  @override
  late final GeneratedColumn<double> entry = GeneratedColumn<double>(
      'entry', aliasedName, false,
      type: DriftSqlType.double, requiredDuringInsert: true);
  static const VerificationMeta _exitMeta = const VerificationMeta('exit');
  @override
  late final GeneratedColumn<double> exit = GeneratedColumn<double>(
      'exit', aliasedName, false,
      type: DriftSqlType.double, requiredDuringInsert: true);
  static const VerificationMeta _qtyMeta = const VerificationMeta('qty');
  @override
  late final GeneratedColumn<double> qty = GeneratedColumn<double>(
      'qty', aliasedName, false,
      type: DriftSqlType.double, requiredDuringInsert: true);
  static const VerificationMeta _feeMeta = const VerificationMeta('fee');
  @override
  late final GeneratedColumn<double> fee = GeneratedColumn<double>(
      'fee', aliasedName, false,
      type: DriftSqlType.double, requiredDuringInsert: true);
  static const VerificationMeta _riskMeta = const VerificationMeta('risk');
  @override
  late final GeneratedColumn<double> risk = GeneratedColumn<double>(
      'risk', aliasedName, true,
      type: DriftSqlType.double, requiredDuringInsert: false);
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
      'note', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _pnlMeta = const VerificationMeta('pnl');
  @override
  late final GeneratedColumn<double> pnl = GeneratedColumn<double>(
      'pnl', aliasedName, false,
      type: DriftSqlType.double, requiredDuringInsert: true);
  static const VerificationMeta _rMeta = const VerificationMeta('r');
  @override
  late final GeneratedColumn<double> r = GeneratedColumn<double>(
      'r', aliasedName, true,
      type: DriftSqlType.double, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns =>
      [id, ts, sym, side, entry, exit, qty, fee, risk, note, pnl, r];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'journal_trades';
  @override
  VerificationContext validateIntegrity(Insertable<JournalRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('ts')) {
      context.handle(_tsMeta, ts.isAcceptableOrUnknown(data['ts']!, _tsMeta));
    } else if (isInserting) {
      context.missing(_tsMeta);
    }
    if (data.containsKey('sym')) {
      context.handle(
          _symMeta, sym.isAcceptableOrUnknown(data['sym']!, _symMeta));
    } else if (isInserting) {
      context.missing(_symMeta);
    }
    if (data.containsKey('side')) {
      context.handle(
          _sideMeta, side.isAcceptableOrUnknown(data['side']!, _sideMeta));
    } else if (isInserting) {
      context.missing(_sideMeta);
    }
    if (data.containsKey('entry')) {
      context.handle(
          _entryMeta, entry.isAcceptableOrUnknown(data['entry']!, _entryMeta));
    } else if (isInserting) {
      context.missing(_entryMeta);
    }
    if (data.containsKey('exit')) {
      context.handle(
          _exitMeta, exit.isAcceptableOrUnknown(data['exit']!, _exitMeta));
    } else if (isInserting) {
      context.missing(_exitMeta);
    }
    if (data.containsKey('qty')) {
      context.handle(
          _qtyMeta, qty.isAcceptableOrUnknown(data['qty']!, _qtyMeta));
    } else if (isInserting) {
      context.missing(_qtyMeta);
    }
    if (data.containsKey('fee')) {
      context.handle(
          _feeMeta, fee.isAcceptableOrUnknown(data['fee']!, _feeMeta));
    } else if (isInserting) {
      context.missing(_feeMeta);
    }
    if (data.containsKey('risk')) {
      context.handle(
          _riskMeta, risk.isAcceptableOrUnknown(data['risk']!, _riskMeta));
    }
    if (data.containsKey('note')) {
      context.handle(
          _noteMeta, note.isAcceptableOrUnknown(data['note']!, _noteMeta));
    } else if (isInserting) {
      context.missing(_noteMeta);
    }
    if (data.containsKey('pnl')) {
      context.handle(
          _pnlMeta, pnl.isAcceptableOrUnknown(data['pnl']!, _pnlMeta));
    } else if (isInserting) {
      context.missing(_pnlMeta);
    }
    if (data.containsKey('r')) {
      context.handle(_rMeta, r.isAcceptableOrUnknown(data['r']!, _rMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  JournalRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return JournalRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      ts: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}ts'])!,
      sym: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sym'])!,
      side: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}side'])!,
      entry: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}entry'])!,
      exit: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}exit'])!,
      qty: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}qty'])!,
      fee: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}fee'])!,
      risk: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}risk']),
      note: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}note'])!,
      pnl: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}pnl'])!,
      r: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}r']),
    );
  }

  @override
  $JournalTradesTable createAlias(String alias) {
    return $JournalTradesTable(attachedDatabase, alias);
  }
}

class JournalRow extends DataClass implements Insertable<JournalRow> {
  /// AUTOINCREMENT: an id is never used twice, so undo cannot collide.
  final int id;
  final String ts;
  final String sym;
  final String side;
  final double entry;
  final double exit;
  final double qty;
  final double fee;
  final double? risk;
  final String note;
  final double pnl;
  final double? r;
  const JournalRow(
      {required this.id,
      required this.ts,
      required this.sym,
      required this.side,
      required this.entry,
      required this.exit,
      required this.qty,
      required this.fee,
      this.risk,
      required this.note,
      required this.pnl,
      this.r});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['ts'] = Variable<String>(ts);
    map['sym'] = Variable<String>(sym);
    map['side'] = Variable<String>(side);
    map['entry'] = Variable<double>(entry);
    map['exit'] = Variable<double>(exit);
    map['qty'] = Variable<double>(qty);
    map['fee'] = Variable<double>(fee);
    if (!nullToAbsent || risk != null) {
      map['risk'] = Variable<double>(risk);
    }
    map['note'] = Variable<String>(note);
    map['pnl'] = Variable<double>(pnl);
    if (!nullToAbsent || r != null) {
      map['r'] = Variable<double>(r);
    }
    return map;
  }

  JournalTradesCompanion toCompanion(bool nullToAbsent) {
    return JournalTradesCompanion(
      id: Value(id),
      ts: Value(ts),
      sym: Value(sym),
      side: Value(side),
      entry: Value(entry),
      exit: Value(exit),
      qty: Value(qty),
      fee: Value(fee),
      risk: risk == null && nullToAbsent ? const Value.absent() : Value(risk),
      note: Value(note),
      pnl: Value(pnl),
      r: r == null && nullToAbsent ? const Value.absent() : Value(r),
    );
  }

  factory JournalRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return JournalRow(
      id: serializer.fromJson<int>(json['id']),
      ts: serializer.fromJson<String>(json['ts']),
      sym: serializer.fromJson<String>(json['sym']),
      side: serializer.fromJson<String>(json['side']),
      entry: serializer.fromJson<double>(json['entry']),
      exit: serializer.fromJson<double>(json['exit']),
      qty: serializer.fromJson<double>(json['qty']),
      fee: serializer.fromJson<double>(json['fee']),
      risk: serializer.fromJson<double?>(json['risk']),
      note: serializer.fromJson<String>(json['note']),
      pnl: serializer.fromJson<double>(json['pnl']),
      r: serializer.fromJson<double?>(json['r']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'ts': serializer.toJson<String>(ts),
      'sym': serializer.toJson<String>(sym),
      'side': serializer.toJson<String>(side),
      'entry': serializer.toJson<double>(entry),
      'exit': serializer.toJson<double>(exit),
      'qty': serializer.toJson<double>(qty),
      'fee': serializer.toJson<double>(fee),
      'risk': serializer.toJson<double?>(risk),
      'note': serializer.toJson<String>(note),
      'pnl': serializer.toJson<double>(pnl),
      'r': serializer.toJson<double?>(r),
    };
  }

  JournalRow copyWith(
          {int? id,
          String? ts,
          String? sym,
          String? side,
          double? entry,
          double? exit,
          double? qty,
          double? fee,
          Value<double?> risk = const Value.absent(),
          String? note,
          double? pnl,
          Value<double?> r = const Value.absent()}) =>
      JournalRow(
        id: id ?? this.id,
        ts: ts ?? this.ts,
        sym: sym ?? this.sym,
        side: side ?? this.side,
        entry: entry ?? this.entry,
        exit: exit ?? this.exit,
        qty: qty ?? this.qty,
        fee: fee ?? this.fee,
        risk: risk.present ? risk.value : this.risk,
        note: note ?? this.note,
        pnl: pnl ?? this.pnl,
        r: r.present ? r.value : this.r,
      );
  JournalRow copyWithCompanion(JournalTradesCompanion data) {
    return JournalRow(
      id: data.id.present ? data.id.value : this.id,
      ts: data.ts.present ? data.ts.value : this.ts,
      sym: data.sym.present ? data.sym.value : this.sym,
      side: data.side.present ? data.side.value : this.side,
      entry: data.entry.present ? data.entry.value : this.entry,
      exit: data.exit.present ? data.exit.value : this.exit,
      qty: data.qty.present ? data.qty.value : this.qty,
      fee: data.fee.present ? data.fee.value : this.fee,
      risk: data.risk.present ? data.risk.value : this.risk,
      note: data.note.present ? data.note.value : this.note,
      pnl: data.pnl.present ? data.pnl.value : this.pnl,
      r: data.r.present ? data.r.value : this.r,
    );
  }

  @override
  String toString() {
    return (StringBuffer('JournalRow(')
          ..write('id: $id, ')
          ..write('ts: $ts, ')
          ..write('sym: $sym, ')
          ..write('side: $side, ')
          ..write('entry: $entry, ')
          ..write('exit: $exit, ')
          ..write('qty: $qty, ')
          ..write('fee: $fee, ')
          ..write('risk: $risk, ')
          ..write('note: $note, ')
          ..write('pnl: $pnl, ')
          ..write('r: $r')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, ts, sym, side, entry, exit, qty, fee, risk, note, pnl, r);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is JournalRow &&
          other.id == this.id &&
          other.ts == this.ts &&
          other.sym == this.sym &&
          other.side == this.side &&
          other.entry == this.entry &&
          other.exit == this.exit &&
          other.qty == this.qty &&
          other.fee == this.fee &&
          other.risk == this.risk &&
          other.note == this.note &&
          other.pnl == this.pnl &&
          other.r == this.r);
}

class JournalTradesCompanion extends UpdateCompanion<JournalRow> {
  final Value<int> id;
  final Value<String> ts;
  final Value<String> sym;
  final Value<String> side;
  final Value<double> entry;
  final Value<double> exit;
  final Value<double> qty;
  final Value<double> fee;
  final Value<double?> risk;
  final Value<String> note;
  final Value<double> pnl;
  final Value<double?> r;
  const JournalTradesCompanion({
    this.id = const Value.absent(),
    this.ts = const Value.absent(),
    this.sym = const Value.absent(),
    this.side = const Value.absent(),
    this.entry = const Value.absent(),
    this.exit = const Value.absent(),
    this.qty = const Value.absent(),
    this.fee = const Value.absent(),
    this.risk = const Value.absent(),
    this.note = const Value.absent(),
    this.pnl = const Value.absent(),
    this.r = const Value.absent(),
  });
  JournalTradesCompanion.insert({
    this.id = const Value.absent(),
    required String ts,
    required String sym,
    required String side,
    required double entry,
    required double exit,
    required double qty,
    required double fee,
    this.risk = const Value.absent(),
    required String note,
    required double pnl,
    this.r = const Value.absent(),
  })  : ts = Value(ts),
        sym = Value(sym),
        side = Value(side),
        entry = Value(entry),
        exit = Value(exit),
        qty = Value(qty),
        fee = Value(fee),
        note = Value(note),
        pnl = Value(pnl);
  static Insertable<JournalRow> custom({
    Expression<int>? id,
    Expression<String>? ts,
    Expression<String>? sym,
    Expression<String>? side,
    Expression<double>? entry,
    Expression<double>? exit,
    Expression<double>? qty,
    Expression<double>? fee,
    Expression<double>? risk,
    Expression<String>? note,
    Expression<double>? pnl,
    Expression<double>? r,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (ts != null) 'ts': ts,
      if (sym != null) 'sym': sym,
      if (side != null) 'side': side,
      if (entry != null) 'entry': entry,
      if (exit != null) 'exit': exit,
      if (qty != null) 'qty': qty,
      if (fee != null) 'fee': fee,
      if (risk != null) 'risk': risk,
      if (note != null) 'note': note,
      if (pnl != null) 'pnl': pnl,
      if (r != null) 'r': r,
    });
  }

  JournalTradesCompanion copyWith(
      {Value<int>? id,
      Value<String>? ts,
      Value<String>? sym,
      Value<String>? side,
      Value<double>? entry,
      Value<double>? exit,
      Value<double>? qty,
      Value<double>? fee,
      Value<double?>? risk,
      Value<String>? note,
      Value<double>? pnl,
      Value<double?>? r}) {
    return JournalTradesCompanion(
      id: id ?? this.id,
      ts: ts ?? this.ts,
      sym: sym ?? this.sym,
      side: side ?? this.side,
      entry: entry ?? this.entry,
      exit: exit ?? this.exit,
      qty: qty ?? this.qty,
      fee: fee ?? this.fee,
      risk: risk ?? this.risk,
      note: note ?? this.note,
      pnl: pnl ?? this.pnl,
      r: r ?? this.r,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (ts.present) {
      map['ts'] = Variable<String>(ts.value);
    }
    if (sym.present) {
      map['sym'] = Variable<String>(sym.value);
    }
    if (side.present) {
      map['side'] = Variable<String>(side.value);
    }
    if (entry.present) {
      map['entry'] = Variable<double>(entry.value);
    }
    if (exit.present) {
      map['exit'] = Variable<double>(exit.value);
    }
    if (qty.present) {
      map['qty'] = Variable<double>(qty.value);
    }
    if (fee.present) {
      map['fee'] = Variable<double>(fee.value);
    }
    if (risk.present) {
      map['risk'] = Variable<double>(risk.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (pnl.present) {
      map['pnl'] = Variable<double>(pnl.value);
    }
    if (r.present) {
      map['r'] = Variable<double>(r.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('JournalTradesCompanion(')
          ..write('id: $id, ')
          ..write('ts: $ts, ')
          ..write('sym: $sym, ')
          ..write('side: $side, ')
          ..write('entry: $entry, ')
          ..write('exit: $exit, ')
          ..write('qty: $qty, ')
          ..write('fee: $fee, ')
          ..write('risk: $risk, ')
          ..write('note: $note, ')
          ..write('pnl: $pnl, ')
          ..write('r: $r')
          ..write(')'))
        .toString();
  }
}

abstract class _$JournalDatabase extends GeneratedDatabase {
  _$JournalDatabase(QueryExecutor e) : super(e);
  $JournalDatabaseManager get managers => $JournalDatabaseManager(this);
  late final $JournalTradesTable journalTrades = $JournalTradesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [journalTrades];
}

typedef $$JournalTradesTableCreateCompanionBuilder = JournalTradesCompanion
    Function({
  Value<int> id,
  required String ts,
  required String sym,
  required String side,
  required double entry,
  required double exit,
  required double qty,
  required double fee,
  Value<double?> risk,
  required String note,
  required double pnl,
  Value<double?> r,
});
typedef $$JournalTradesTableUpdateCompanionBuilder = JournalTradesCompanion
    Function({
  Value<int> id,
  Value<String> ts,
  Value<String> sym,
  Value<String> side,
  Value<double> entry,
  Value<double> exit,
  Value<double> qty,
  Value<double> fee,
  Value<double?> risk,
  Value<String> note,
  Value<double> pnl,
  Value<double?> r,
});

class $$JournalTradesTableFilterComposer
    extends Composer<_$JournalDatabase, $JournalTradesTable> {
  $$JournalTradesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get ts => $composableBuilder(
      column: $table.ts, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sym => $composableBuilder(
      column: $table.sym, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get side => $composableBuilder(
      column: $table.side, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get entry => $composableBuilder(
      column: $table.entry, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get exit => $composableBuilder(
      column: $table.exit, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get qty => $composableBuilder(
      column: $table.qty, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get fee => $composableBuilder(
      column: $table.fee, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get risk => $composableBuilder(
      column: $table.risk, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get note => $composableBuilder(
      column: $table.note, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get pnl => $composableBuilder(
      column: $table.pnl, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get r => $composableBuilder(
      column: $table.r, builder: (column) => ColumnFilters(column));
}

class $$JournalTradesTableOrderingComposer
    extends Composer<_$JournalDatabase, $JournalTradesTable> {
  $$JournalTradesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ts => $composableBuilder(
      column: $table.ts, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sym => $composableBuilder(
      column: $table.sym, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get side => $composableBuilder(
      column: $table.side, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get entry => $composableBuilder(
      column: $table.entry, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get exit => $composableBuilder(
      column: $table.exit, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get qty => $composableBuilder(
      column: $table.qty, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get fee => $composableBuilder(
      column: $table.fee, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get risk => $composableBuilder(
      column: $table.risk, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get note => $composableBuilder(
      column: $table.note, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get pnl => $composableBuilder(
      column: $table.pnl, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get r => $composableBuilder(
      column: $table.r, builder: (column) => ColumnOrderings(column));
}

class $$JournalTradesTableAnnotationComposer
    extends Composer<_$JournalDatabase, $JournalTradesTable> {
  $$JournalTradesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get ts =>
      $composableBuilder(column: $table.ts, builder: (column) => column);

  GeneratedColumn<String> get sym =>
      $composableBuilder(column: $table.sym, builder: (column) => column);

  GeneratedColumn<String> get side =>
      $composableBuilder(column: $table.side, builder: (column) => column);

  GeneratedColumn<double> get entry =>
      $composableBuilder(column: $table.entry, builder: (column) => column);

  GeneratedColumn<double> get exit =>
      $composableBuilder(column: $table.exit, builder: (column) => column);

  GeneratedColumn<double> get qty =>
      $composableBuilder(column: $table.qty, builder: (column) => column);

  GeneratedColumn<double> get fee =>
      $composableBuilder(column: $table.fee, builder: (column) => column);

  GeneratedColumn<double> get risk =>
      $composableBuilder(column: $table.risk, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<double> get pnl =>
      $composableBuilder(column: $table.pnl, builder: (column) => column);

  GeneratedColumn<double> get r =>
      $composableBuilder(column: $table.r, builder: (column) => column);
}

class $$JournalTradesTableTableManager extends RootTableManager<
    _$JournalDatabase,
    $JournalTradesTable,
    JournalRow,
    $$JournalTradesTableFilterComposer,
    $$JournalTradesTableOrderingComposer,
    $$JournalTradesTableAnnotationComposer,
    $$JournalTradesTableCreateCompanionBuilder,
    $$JournalTradesTableUpdateCompanionBuilder,
    (
      JournalRow,
      BaseReferences<_$JournalDatabase, $JournalTradesTable, JournalRow>
    ),
    JournalRow,
    PrefetchHooks Function()> {
  $$JournalTradesTableTableManager(
      _$JournalDatabase db, $JournalTradesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$JournalTradesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$JournalTradesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$JournalTradesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> ts = const Value.absent(),
            Value<String> sym = const Value.absent(),
            Value<String> side = const Value.absent(),
            Value<double> entry = const Value.absent(),
            Value<double> exit = const Value.absent(),
            Value<double> qty = const Value.absent(),
            Value<double> fee = const Value.absent(),
            Value<double?> risk = const Value.absent(),
            Value<String> note = const Value.absent(),
            Value<double> pnl = const Value.absent(),
            Value<double?> r = const Value.absent(),
          }) =>
              JournalTradesCompanion(
            id: id,
            ts: ts,
            sym: sym,
            side: side,
            entry: entry,
            exit: exit,
            qty: qty,
            fee: fee,
            risk: risk,
            note: note,
            pnl: pnl,
            r: r,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String ts,
            required String sym,
            required String side,
            required double entry,
            required double exit,
            required double qty,
            required double fee,
            Value<double?> risk = const Value.absent(),
            required String note,
            required double pnl,
            Value<double?> r = const Value.absent(),
          }) =>
              JournalTradesCompanion.insert(
            id: id,
            ts: ts,
            sym: sym,
            side: side,
            entry: entry,
            exit: exit,
            qty: qty,
            fee: fee,
            risk: risk,
            note: note,
            pnl: pnl,
            r: r,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$JournalTradesTable, JournalRow>(table),
                    BaseReferences<_$JournalDatabase, $JournalTradesTable,
                        JournalRow>(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$JournalTradesTableProcessedTableManager = ProcessedTableManager<
    _$JournalDatabase,
    $JournalTradesTable,
    JournalRow,
    $$JournalTradesTableFilterComposer,
    $$JournalTradesTableOrderingComposer,
    $$JournalTradesTableAnnotationComposer,
    $$JournalTradesTableCreateCompanionBuilder,
    $$JournalTradesTableUpdateCompanionBuilder,
    (
      JournalRow,
      BaseReferences<_$JournalDatabase, $JournalTradesTable, JournalRow>
    ),
    JournalRow,
    PrefetchHooks Function()>;

class $JournalDatabaseManager {
  final _$JournalDatabase _db;
  $JournalDatabaseManager(this._db);
  $$JournalTradesTableTableManager get journalTrades =>
      $$JournalTradesTableTableManager(_db, _db.journalTrades);
}
