// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $LocalHomesTable extends LocalHomes
    with TableInfo<$LocalHomesTable, LocalHome> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalHomesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('USD'),
  );
  static const VerificationMeta _monthlyBudgetMeta = const VerificationMeta(
    'monthlyBudget',
  );
  @override
  late final GeneratedColumn<double> monthlyBudget = GeneratedColumn<double>(
    'monthly_budget',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _anniversaryDateMeta = const VerificationMeta(
    'anniversaryDate',
  );
  @override
  late final GeneratedColumn<DateTime> anniversaryDate =
      GeneratedColumn<DateTime>(
        'anniversary_date',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    description,
    icon,
    currency,
    monthlyBudget,
    anniversaryDate,
    createdAt,
    createdBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_homes';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalHome> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    }
    if (data.containsKey('monthly_budget')) {
      context.handle(
        _monthlyBudgetMeta,
        monthlyBudget.isAcceptableOrUnknown(
          data['monthly_budget']!,
          _monthlyBudgetMeta,
        ),
      );
    }
    if (data.containsKey('anniversary_date')) {
      context.handle(
        _anniversaryDateMeta,
        anniversaryDate.isAcceptableOrUnknown(
          data['anniversary_date']!,
          _anniversaryDateMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalHome map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalHome(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      ),
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      monthlyBudget: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}monthly_budget'],
      ),
      anniversaryDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}anniversary_date'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
    );
  }

  @override
  $LocalHomesTable createAlias(String alias) {
    return $LocalHomesTable(attachedDatabase, alias);
  }
}

class LocalHome extends DataClass implements Insertable<LocalHome> {
  final String id;
  final String name;
  final String? description;
  final String? icon;
  final String currency;
  final double? monthlyBudget;
  final DateTime? anniversaryDate;
  final DateTime createdAt;
  final String createdBy;
  const LocalHome({
    required this.id,
    required this.name,
    this.description,
    this.icon,
    required this.currency,
    this.monthlyBudget,
    this.anniversaryDate,
    required this.createdAt,
    required this.createdBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    if (!nullToAbsent || icon != null) {
      map['icon'] = Variable<String>(icon);
    }
    map['currency'] = Variable<String>(currency);
    if (!nullToAbsent || monthlyBudget != null) {
      map['monthly_budget'] = Variable<double>(monthlyBudget);
    }
    if (!nullToAbsent || anniversaryDate != null) {
      map['anniversary_date'] = Variable<DateTime>(anniversaryDate);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    return map;
  }

  LocalHomesCompanion toCompanion(bool nullToAbsent) {
    return LocalHomesCompanion(
      id: Value(id),
      name: Value(name),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      icon: icon == null && nullToAbsent ? const Value.absent() : Value(icon),
      currency: Value(currency),
      monthlyBudget: monthlyBudget == null && nullToAbsent
          ? const Value.absent()
          : Value(monthlyBudget),
      anniversaryDate: anniversaryDate == null && nullToAbsent
          ? const Value.absent()
          : Value(anniversaryDate),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
    );
  }

  factory LocalHome.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalHome(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      description: serializer.fromJson<String?>(json['description']),
      icon: serializer.fromJson<String?>(json['icon']),
      currency: serializer.fromJson<String>(json['currency']),
      monthlyBudget: serializer.fromJson<double?>(json['monthlyBudget']),
      anniversaryDate: serializer.fromJson<DateTime?>(json['anniversaryDate']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'description': serializer.toJson<String?>(description),
      'icon': serializer.toJson<String?>(icon),
      'currency': serializer.toJson<String>(currency),
      'monthlyBudget': serializer.toJson<double?>(monthlyBudget),
      'anniversaryDate': serializer.toJson<DateTime?>(anniversaryDate),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
    };
  }

  LocalHome copyWith({
    String? id,
    String? name,
    Value<String?> description = const Value.absent(),
    Value<String?> icon = const Value.absent(),
    String? currency,
    Value<double?> monthlyBudget = const Value.absent(),
    Value<DateTime?> anniversaryDate = const Value.absent(),
    DateTime? createdAt,
    String? createdBy,
  }) => LocalHome(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description.present ? description.value : this.description,
    icon: icon.present ? icon.value : this.icon,
    currency: currency ?? this.currency,
    monthlyBudget: monthlyBudget.present
        ? monthlyBudget.value
        : this.monthlyBudget,
    anniversaryDate: anniversaryDate.present
        ? anniversaryDate.value
        : this.anniversaryDate,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
  );
  LocalHome copyWithCompanion(LocalHomesCompanion data) {
    return LocalHome(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      description: data.description.present
          ? data.description.value
          : this.description,
      icon: data.icon.present ? data.icon.value : this.icon,
      currency: data.currency.present ? data.currency.value : this.currency,
      monthlyBudget: data.monthlyBudget.present
          ? data.monthlyBudget.value
          : this.monthlyBudget,
      anniversaryDate: data.anniversaryDate.present
          ? data.anniversaryDate.value
          : this.anniversaryDate,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalHome(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('icon: $icon, ')
          ..write('currency: $currency, ')
          ..write('monthlyBudget: $monthlyBudget, ')
          ..write('anniversaryDate: $anniversaryDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    icon,
    currency,
    monthlyBudget,
    anniversaryDate,
    createdAt,
    createdBy,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalHome &&
          other.id == this.id &&
          other.name == this.name &&
          other.description == this.description &&
          other.icon == this.icon &&
          other.currency == this.currency &&
          other.monthlyBudget == this.monthlyBudget &&
          other.anniversaryDate == this.anniversaryDate &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy);
}

class LocalHomesCompanion extends UpdateCompanion<LocalHome> {
  final Value<String> id;
  final Value<String> name;
  final Value<String?> description;
  final Value<String?> icon;
  final Value<String> currency;
  final Value<double?> monthlyBudget;
  final Value<DateTime?> anniversaryDate;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<int> rowid;
  const LocalHomesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.icon = const Value.absent(),
    this.currency = const Value.absent(),
    this.monthlyBudget = const Value.absent(),
    this.anniversaryDate = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalHomesCompanion.insert({
    required String id,
    required String name,
    this.description = const Value.absent(),
    this.icon = const Value.absent(),
    this.currency = const Value.absent(),
    this.monthlyBudget = const Value.absent(),
    this.anniversaryDate = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalHome> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? description,
    Expression<String>? icon,
    Expression<String>? currency,
    Expression<double>? monthlyBudget,
    Expression<DateTime>? anniversaryDate,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (icon != null) 'icon': icon,
      if (currency != null) 'currency': currency,
      if (monthlyBudget != null) 'monthly_budget': monthlyBudget,
      if (anniversaryDate != null) 'anniversary_date': anniversaryDate,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalHomesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String?>? description,
    Value<String?>? icon,
    Value<String>? currency,
    Value<double?>? monthlyBudget,
    Value<DateTime?>? anniversaryDate,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<int>? rowid,
  }) {
    return LocalHomesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      icon: icon ?? this.icon,
      currency: currency ?? this.currency,
      monthlyBudget: monthlyBudget ?? this.monthlyBudget,
      anniversaryDate: anniversaryDate ?? this.anniversaryDate,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (monthlyBudget.present) {
      map['monthly_budget'] = Variable<double>(monthlyBudget.value);
    }
    if (anniversaryDate.present) {
      map['anniversary_date'] = Variable<DateTime>(anniversaryDate.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalHomesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('icon: $icon, ')
          ..write('currency: $currency, ')
          ..write('monthlyBudget: $monthlyBudget, ')
          ..write('anniversaryDate: $anniversaryDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalListsTable extends LocalLists
    with TableInfo<$LocalListsTable, LocalList> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalListsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isArchivedMeta = const VerificationMeta(
    'isArchived',
  );
  @override
  late final GeneratedColumn<bool> isArchived = GeneratedColumn<bool>(
    'is_archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    name,
    isArchived,
    createdAt,
    createdBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_lists';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalList> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('is_archived')) {
      context.handle(
        _isArchivedMeta,
        isArchived.isAcceptableOrUnknown(data['is_archived']!, _isArchivedMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalList map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalList(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      isArchived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_archived'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
    );
  }

  @override
  $LocalListsTable createAlias(String alias) {
    return $LocalListsTable(attachedDatabase, alias);
  }
}

class LocalList extends DataClass implements Insertable<LocalList> {
  final String id;
  final String homeId;
  final String name;
  final bool isArchived;
  final DateTime createdAt;
  final String createdBy;
  const LocalList({
    required this.id,
    required this.homeId,
    required this.name,
    required this.isArchived,
    required this.createdAt,
    required this.createdBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['name'] = Variable<String>(name);
    map['is_archived'] = Variable<bool>(isArchived);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    return map;
  }

  LocalListsCompanion toCompanion(bool nullToAbsent) {
    return LocalListsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      name: Value(name),
      isArchived: Value(isArchived),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
    );
  }

  factory LocalList.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalList(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      name: serializer.fromJson<String>(json['name']),
      isArchived: serializer.fromJson<bool>(json['isArchived']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'name': serializer.toJson<String>(name),
      'isArchived': serializer.toJson<bool>(isArchived),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
    };
  }

  LocalList copyWith({
    String? id,
    String? homeId,
    String? name,
    bool? isArchived,
    DateTime? createdAt,
    String? createdBy,
  }) => LocalList(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    name: name ?? this.name,
    isArchived: isArchived ?? this.isArchived,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
  );
  LocalList copyWithCompanion(LocalListsCompanion data) {
    return LocalList(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      name: data.name.present ? data.name.value : this.name,
      isArchived: data.isArchived.present
          ? data.isArchived.value
          : this.isArchived,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalList(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('isArchived: $isArchived, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, homeId, name, isArchived, createdAt, createdBy);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalList &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.name == this.name &&
          other.isArchived == this.isArchived &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy);
}

class LocalListsCompanion extends UpdateCompanion<LocalList> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> name;
  final Value<bool> isArchived;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<int> rowid;
  const LocalListsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.name = const Value.absent(),
    this.isArchived = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalListsCompanion.insert({
    required String id,
    required String homeId,
    required String name,
    this.isArchived = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       name = Value(name),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalList> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? name,
    Expression<bool>? isArchived,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (name != null) 'name': name,
      if (isArchived != null) 'is_archived': isArchived,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalListsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? name,
    Value<bool>? isArchived,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<int>? rowid,
  }) {
    return LocalListsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      name: name ?? this.name,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (isArchived.present) {
      map['is_archived'] = Variable<bool>(isArchived.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalListsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('isArchived: $isArchived, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalListItemsTable extends LocalListItems
    with TableInfo<$LocalListItemsTable, LocalListItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalListItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _listIdMeta = const VerificationMeta('listId');
  @override
  late final GeneratedColumn<String> listId = GeneratedColumn<String>(
    'list_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueDateMeta = const VerificationMeta(
    'dueDate',
  );
  @override
  late final GeneratedColumn<DateTime> dueDate = GeneratedColumn<DateTime>(
    'due_date',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isCompletedMeta = const VerificationMeta(
    'isCompleted',
  );
  @override
  late final GeneratedColumn<bool> isCompleted = GeneratedColumn<bool>(
    'is_completed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_completed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<DateTime> completedAt = GeneratedColumn<DateTime>(
    'completed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _completedByMeta = const VerificationMeta(
    'completedBy',
  );
  @override
  late final GeneratedColumn<String> completedBy = GeneratedColumn<String>(
    'completed_by',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerMeta = const VerificationMeta('owner');
  @override
  late final GeneratedColumn<String> owner = GeneratedColumn<String>(
    'owner',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    listId,
    title,
    notes,
    dueDate,
    isCompleted,
    completedAt,
    completedBy,
    createdAt,
    createdBy,
    owner,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_list_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalListItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('list_id')) {
      context.handle(
        _listIdMeta,
        listId.isAcceptableOrUnknown(data['list_id']!, _listIdMeta),
      );
    } else if (isInserting) {
      context.missing(_listIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('due_date')) {
      context.handle(
        _dueDateMeta,
        dueDate.isAcceptableOrUnknown(data['due_date']!, _dueDateMeta),
      );
    }
    if (data.containsKey('is_completed')) {
      context.handle(
        _isCompletedMeta,
        isCompleted.isAcceptableOrUnknown(
          data['is_completed']!,
          _isCompletedMeta,
        ),
      );
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    }
    if (data.containsKey('completed_by')) {
      context.handle(
        _completedByMeta,
        completedBy.isAcceptableOrUnknown(
          data['completed_by']!,
          _completedByMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('owner')) {
      context.handle(
        _ownerMeta,
        owner.isAcceptableOrUnknown(data['owner']!, _ownerMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalListItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalListItem(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      listId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}list_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      ),
      dueDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}due_date'],
      ),
      isCompleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_completed'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}completed_at'],
      ),
      completedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}completed_by'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      owner: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner'],
      ),
    );
  }

  @override
  $LocalListItemsTable createAlias(String alias) {
    return $LocalListItemsTable(attachedDatabase, alias);
  }
}

class LocalListItem extends DataClass implements Insertable<LocalListItem> {
  final String id;
  final String homeId;
  final String listId;
  final String title;
  final String? notes;
  final DateTime? dueDate;
  final bool isCompleted;
  final DateTime? completedAt;
  final String? completedBy;
  final DateTime createdAt;
  final String createdBy;
  final String? owner;
  const LocalListItem({
    required this.id,
    required this.homeId,
    required this.listId,
    required this.title,
    this.notes,
    this.dueDate,
    required this.isCompleted,
    this.completedAt,
    this.completedBy,
    required this.createdAt,
    required this.createdBy,
    this.owner,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['list_id'] = Variable<String>(listId);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    if (!nullToAbsent || dueDate != null) {
      map['due_date'] = Variable<DateTime>(dueDate);
    }
    map['is_completed'] = Variable<bool>(isCompleted);
    if (!nullToAbsent || completedAt != null) {
      map['completed_at'] = Variable<DateTime>(completedAt);
    }
    if (!nullToAbsent || completedBy != null) {
      map['completed_by'] = Variable<String>(completedBy);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    if (!nullToAbsent || owner != null) {
      map['owner'] = Variable<String>(owner);
    }
    return map;
  }

  LocalListItemsCompanion toCompanion(bool nullToAbsent) {
    return LocalListItemsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      listId: Value(listId),
      title: Value(title),
      notes: notes == null && nullToAbsent
          ? const Value.absent()
          : Value(notes),
      dueDate: dueDate == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDate),
      isCompleted: Value(isCompleted),
      completedAt: completedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(completedAt),
      completedBy: completedBy == null && nullToAbsent
          ? const Value.absent()
          : Value(completedBy),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
      owner: owner == null && nullToAbsent
          ? const Value.absent()
          : Value(owner),
    );
  }

  factory LocalListItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalListItem(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      listId: serializer.fromJson<String>(json['listId']),
      title: serializer.fromJson<String>(json['title']),
      notes: serializer.fromJson<String?>(json['notes']),
      dueDate: serializer.fromJson<DateTime?>(json['dueDate']),
      isCompleted: serializer.fromJson<bool>(json['isCompleted']),
      completedAt: serializer.fromJson<DateTime?>(json['completedAt']),
      completedBy: serializer.fromJson<String?>(json['completedBy']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      owner: serializer.fromJson<String?>(json['owner']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'listId': serializer.toJson<String>(listId),
      'title': serializer.toJson<String>(title),
      'notes': serializer.toJson<String?>(notes),
      'dueDate': serializer.toJson<DateTime?>(dueDate),
      'isCompleted': serializer.toJson<bool>(isCompleted),
      'completedAt': serializer.toJson<DateTime?>(completedAt),
      'completedBy': serializer.toJson<String?>(completedBy),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
      'owner': serializer.toJson<String?>(owner),
    };
  }

  LocalListItem copyWith({
    String? id,
    String? homeId,
    String? listId,
    String? title,
    Value<String?> notes = const Value.absent(),
    Value<DateTime?> dueDate = const Value.absent(),
    bool? isCompleted,
    Value<DateTime?> completedAt = const Value.absent(),
    Value<String?> completedBy = const Value.absent(),
    DateTime? createdAt,
    String? createdBy,
    Value<String?> owner = const Value.absent(),
  }) => LocalListItem(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    listId: listId ?? this.listId,
    title: title ?? this.title,
    notes: notes.present ? notes.value : this.notes,
    dueDate: dueDate.present ? dueDate.value : this.dueDate,
    isCompleted: isCompleted ?? this.isCompleted,
    completedAt: completedAt.present ? completedAt.value : this.completedAt,
    completedBy: completedBy.present ? completedBy.value : this.completedBy,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
    owner: owner.present ? owner.value : this.owner,
  );
  LocalListItem copyWithCompanion(LocalListItemsCompanion data) {
    return LocalListItem(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      listId: data.listId.present ? data.listId.value : this.listId,
      title: data.title.present ? data.title.value : this.title,
      notes: data.notes.present ? data.notes.value : this.notes,
      dueDate: data.dueDate.present ? data.dueDate.value : this.dueDate,
      isCompleted: data.isCompleted.present
          ? data.isCompleted.value
          : this.isCompleted,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      completedBy: data.completedBy.present
          ? data.completedBy.value
          : this.completedBy,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      owner: data.owner.present ? data.owner.value : this.owner,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalListItem(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('listId: $listId, ')
          ..write('title: $title, ')
          ..write('notes: $notes, ')
          ..write('dueDate: $dueDate, ')
          ..write('isCompleted: $isCompleted, ')
          ..write('completedAt: $completedAt, ')
          ..write('completedBy: $completedBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('owner: $owner')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    listId,
    title,
    notes,
    dueDate,
    isCompleted,
    completedAt,
    completedBy,
    createdAt,
    createdBy,
    owner,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalListItem &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.listId == this.listId &&
          other.title == this.title &&
          other.notes == this.notes &&
          other.dueDate == this.dueDate &&
          other.isCompleted == this.isCompleted &&
          other.completedAt == this.completedAt &&
          other.completedBy == this.completedBy &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy &&
          other.owner == this.owner);
}

class LocalListItemsCompanion extends UpdateCompanion<LocalListItem> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> listId;
  final Value<String> title;
  final Value<String?> notes;
  final Value<DateTime?> dueDate;
  final Value<bool> isCompleted;
  final Value<DateTime?> completedAt;
  final Value<String?> completedBy;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<String?> owner;
  final Value<int> rowid;
  const LocalListItemsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.listId = const Value.absent(),
    this.title = const Value.absent(),
    this.notes = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.isCompleted = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.completedBy = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.owner = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalListItemsCompanion.insert({
    required String id,
    required String homeId,
    required String listId,
    required String title,
    this.notes = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.isCompleted = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.completedBy = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    this.owner = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       listId = Value(listId),
       title = Value(title),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalListItem> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? listId,
    Expression<String>? title,
    Expression<String>? notes,
    Expression<DateTime>? dueDate,
    Expression<bool>? isCompleted,
    Expression<DateTime>? completedAt,
    Expression<String>? completedBy,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<String>? owner,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (listId != null) 'list_id': listId,
      if (title != null) 'title': title,
      if (notes != null) 'notes': notes,
      if (dueDate != null) 'due_date': dueDate,
      if (isCompleted != null) 'is_completed': isCompleted,
      if (completedAt != null) 'completed_at': completedAt,
      if (completedBy != null) 'completed_by': completedBy,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (owner != null) 'owner': owner,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalListItemsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? listId,
    Value<String>? title,
    Value<String?>? notes,
    Value<DateTime?>? dueDate,
    Value<bool>? isCompleted,
    Value<DateTime?>? completedAt,
    Value<String?>? completedBy,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<String?>? owner,
    Value<int>? rowid,
  }) {
    return LocalListItemsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      listId: listId ?? this.listId,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dueDate: dueDate ?? this.dueDate,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: completedAt ?? this.completedAt,
      completedBy: completedBy ?? this.completedBy,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      owner: owner ?? this.owner,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (listId.present) {
      map['list_id'] = Variable<String>(listId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (dueDate.present) {
      map['due_date'] = Variable<DateTime>(dueDate.value);
    }
    if (isCompleted.present) {
      map['is_completed'] = Variable<bool>(isCompleted.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<DateTime>(completedAt.value);
    }
    if (completedBy.present) {
      map['completed_by'] = Variable<String>(completedBy.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (owner.present) {
      map['owner'] = Variable<String>(owner.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalListItemsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('listId: $listId, ')
          ..write('title: $title, ')
          ..write('notes: $notes, ')
          ..write('dueDate: $dueDate, ')
          ..write('isCompleted: $isCompleted, ')
          ..write('completedAt: $completedAt, ')
          ..write('completedBy: $completedBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('owner: $owner, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSubscriptionsTable extends LocalSubscriptions
    with TableInfo<$LocalSubscriptionsTable, LocalSubscription> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSubscriptionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  @override
  late final GeneratedColumn<double> amount = GeneratedColumn<double>(
    'amount',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('USD'),
  );
  static const VerificationMeta _billingCycleMeta = const VerificationMeta(
    'billingCycle',
  );
  @override
  late final GeneratedColumn<String> billingCycle = GeneratedColumn<String>(
    'billing_cycle',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('monthly'),
  );
  static const VerificationMeta _nextBillingDateMeta = const VerificationMeta(
    'nextBillingDate',
  );
  @override
  late final GeneratedColumn<DateTime> nextBillingDate =
      GeneratedColumn<DateTime>(
        'next_billing_date',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isActiveMeta = const VerificationMeta(
    'isActive',
  );
  @override
  late final GeneratedColumn<bool> isActive = GeneratedColumn<bool>(
    'is_active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _isPrivateMeta = const VerificationMeta(
    'isPrivate',
  );
  @override
  late final GeneratedColumn<bool> isPrivate = GeneratedColumn<bool>(
    'is_private',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_private" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endDateMeta = const VerificationMeta(
    'endDate',
  );
  @override
  late final GeneratedColumn<DateTime> endDate = GeneratedColumn<DateTime>(
    'end_date',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _paidByMeta = const VerificationMeta('paidBy');
  @override
  late final GeneratedColumn<String> paidBy = GeneratedColumn<String>(
    'paid_by',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _financedThroughMeta = const VerificationMeta(
    'financedThrough',
  );
  @override
  late final GeneratedColumn<String> financedThrough = GeneratedColumn<String>(
    'financed_through',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _totalInstallmentsMeta = const VerificationMeta(
    'totalInstallments',
  );
  @override
  late final GeneratedColumn<int> totalInstallments = GeneratedColumn<int>(
    'total_installments',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _paidInstallmentsMeta = const VerificationMeta(
    'paidInstallments',
  );
  @override
  late final GeneratedColumn<int> paidInstallments = GeneratedColumn<int>(
    'paid_installments',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _loanTypeMeta = const VerificationMeta(
    'loanType',
  );
  @override
  late final GeneratedColumn<String> loanType = GeneratedColumn<String>(
    'loan_type',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lenderMeta = const VerificationMeta('lender');
  @override
  late final GeneratedColumn<String> lender = GeneratedColumn<String>(
    'lender',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueDayMeta = const VerificationMeta('dueDay');
  @override
  late final GeneratedColumn<int> dueDay = GeneratedColumn<int>(
    'due_day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _markedHowMeta = const VerificationMeta(
    'markedHow',
  );
  @override
  late final GeneratedColumn<String> markedHow = GeneratedColumn<String>(
    'marked_how',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _whoPaysMeta = const VerificationMeta(
    'whoPays',
  );
  @override
  late final GeneratedColumn<String> whoPays = GeneratedColumn<String>(
    'who_pays',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _splitJsonMeta = const VerificationMeta(
    'splitJson',
  );
  @override
  late final GeneratedColumn<String> splitJson = GeneratedColumn<String>(
    'split_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _remindDaysBeforeMeta = const VerificationMeta(
    'remindDaysBefore',
  );
  @override
  late final GeneratedColumn<int> remindDaysBefore = GeneratedColumn<int>(
    'remind_days_before',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _firstEmiMonthMeta = const VerificationMeta(
    'firstEmiMonth',
  );
  @override
  late final GeneratedColumn<String> firstEmiMonth = GeneratedColumn<String>(
    'first_emi_month',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _loanAmountMeta = const VerificationMeta(
    'loanAmount',
  );
  @override
  late final GeneratedColumn<double> loanAmount = GeneratedColumn<double>(
    'loan_amount',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _interestRateMeta = const VerificationMeta(
    'interestRate',
  );
  @override
  late final GeneratedColumn<double> interestRate = GeneratedColumn<double>(
    'interest_rate',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _interestKindMeta = const VerificationMeta(
    'interestKind',
  );
  @override
  late final GeneratedColumn<String> interestKind = GeneratedColumn<String>(
    'interest_kind',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _boughtForMeta = const VerificationMeta(
    'boughtFor',
  );
  @override
  late final GeneratedColumn<double> boughtFor = GeneratedColumn<double>(
    'bought_for',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _loanAccountLast4Meta = const VerificationMeta(
    'loanAccountLast4',
  );
  @override
  late final GeneratedColumn<String> loanAccountLast4 = GeneratedColumn<String>(
    'loan_account_last4',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _orderNumberMeta = const VerificationMeta(
    'orderNumber',
  );
  @override
  late final GeneratedColumn<String> orderNumber = GeneratedColumn<String>(
    'order_number',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastCheckedAtMeta = const VerificationMeta(
    'lastCheckedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastCheckedAt =
      GeneratedColumn<DateTime>(
        'last_checked_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _lastAmountMeta = const VerificationMeta(
    'lastAmount',
  );
  @override
  late final GeneratedColumn<double> lastAmount = GeneratedColumn<double>(
    'last_amount',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _accountRefMeta = const VerificationMeta(
    'accountRef',
  );
  @override
  late final GeneratedColumn<String> accountRef = GeneratedColumn<String>(
    'account_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _closedAtMeta = const VerificationMeta(
    'closedAt',
  );
  @override
  late final GeneratedColumn<DateTime> closedAt = GeneratedColumn<DateTime>(
    'closed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _closedHowMeta = const VerificationMeta(
    'closedHow',
  );
  @override
  late final GeneratedColumn<String> closedHow = GeneratedColumn<String>(
    'closed_how',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    name,
    amount,
    currency,
    billingCycle,
    nextBillingDate,
    category,
    isActive,
    isPrivate,
    createdBy,
    createdAt,
    endDate,
    paidBy,
    financedThrough,
    totalInstallments,
    paidInstallments,
    kind,
    loanType,
    lender,
    dueDay,
    markedHow,
    whoPays,
    splitJson,
    remindDaysBefore,
    firstEmiMonth,
    loanAmount,
    interestRate,
    interestKind,
    boughtFor,
    loanAccountLast4,
    orderNumber,
    lastCheckedAt,
    lastAmount,
    accountRef,
    closedAt,
    closedHow,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_subscriptions';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalSubscription> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('amount')) {
      context.handle(
        _amountMeta,
        amount.isAcceptableOrUnknown(data['amount']!, _amountMeta),
      );
    } else if (isInserting) {
      context.missing(_amountMeta);
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    }
    if (data.containsKey('billing_cycle')) {
      context.handle(
        _billingCycleMeta,
        billingCycle.isAcceptableOrUnknown(
          data['billing_cycle']!,
          _billingCycleMeta,
        ),
      );
    }
    if (data.containsKey('next_billing_date')) {
      context.handle(
        _nextBillingDateMeta,
        nextBillingDate.isAcceptableOrUnknown(
          data['next_billing_date']!,
          _nextBillingDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_nextBillingDateMeta);
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('is_active')) {
      context.handle(
        _isActiveMeta,
        isActive.isAcceptableOrUnknown(data['is_active']!, _isActiveMeta),
      );
    }
    if (data.containsKey('is_private')) {
      context.handle(
        _isPrivateMeta,
        isPrivate.isAcceptableOrUnknown(data['is_private']!, _isPrivateMeta),
      );
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('end_date')) {
      context.handle(
        _endDateMeta,
        endDate.isAcceptableOrUnknown(data['end_date']!, _endDateMeta),
      );
    }
    if (data.containsKey('paid_by')) {
      context.handle(
        _paidByMeta,
        paidBy.isAcceptableOrUnknown(data['paid_by']!, _paidByMeta),
      );
    }
    if (data.containsKey('financed_through')) {
      context.handle(
        _financedThroughMeta,
        financedThrough.isAcceptableOrUnknown(
          data['financed_through']!,
          _financedThroughMeta,
        ),
      );
    }
    if (data.containsKey('total_installments')) {
      context.handle(
        _totalInstallmentsMeta,
        totalInstallments.isAcceptableOrUnknown(
          data['total_installments']!,
          _totalInstallmentsMeta,
        ),
      );
    }
    if (data.containsKey('paid_installments')) {
      context.handle(
        _paidInstallmentsMeta,
        paidInstallments.isAcceptableOrUnknown(
          data['paid_installments']!,
          _paidInstallmentsMeta,
        ),
      );
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    }
    if (data.containsKey('loan_type')) {
      context.handle(
        _loanTypeMeta,
        loanType.isAcceptableOrUnknown(data['loan_type']!, _loanTypeMeta),
      );
    }
    if (data.containsKey('lender')) {
      context.handle(
        _lenderMeta,
        lender.isAcceptableOrUnknown(data['lender']!, _lenderMeta),
      );
    }
    if (data.containsKey('due_day')) {
      context.handle(
        _dueDayMeta,
        dueDay.isAcceptableOrUnknown(data['due_day']!, _dueDayMeta),
      );
    }
    if (data.containsKey('marked_how')) {
      context.handle(
        _markedHowMeta,
        markedHow.isAcceptableOrUnknown(data['marked_how']!, _markedHowMeta),
      );
    }
    if (data.containsKey('who_pays')) {
      context.handle(
        _whoPaysMeta,
        whoPays.isAcceptableOrUnknown(data['who_pays']!, _whoPaysMeta),
      );
    }
    if (data.containsKey('split_json')) {
      context.handle(
        _splitJsonMeta,
        splitJson.isAcceptableOrUnknown(data['split_json']!, _splitJsonMeta),
      );
    }
    if (data.containsKey('remind_days_before')) {
      context.handle(
        _remindDaysBeforeMeta,
        remindDaysBefore.isAcceptableOrUnknown(
          data['remind_days_before']!,
          _remindDaysBeforeMeta,
        ),
      );
    }
    if (data.containsKey('first_emi_month')) {
      context.handle(
        _firstEmiMonthMeta,
        firstEmiMonth.isAcceptableOrUnknown(
          data['first_emi_month']!,
          _firstEmiMonthMeta,
        ),
      );
    }
    if (data.containsKey('loan_amount')) {
      context.handle(
        _loanAmountMeta,
        loanAmount.isAcceptableOrUnknown(data['loan_amount']!, _loanAmountMeta),
      );
    }
    if (data.containsKey('interest_rate')) {
      context.handle(
        _interestRateMeta,
        interestRate.isAcceptableOrUnknown(
          data['interest_rate']!,
          _interestRateMeta,
        ),
      );
    }
    if (data.containsKey('interest_kind')) {
      context.handle(
        _interestKindMeta,
        interestKind.isAcceptableOrUnknown(
          data['interest_kind']!,
          _interestKindMeta,
        ),
      );
    }
    if (data.containsKey('bought_for')) {
      context.handle(
        _boughtForMeta,
        boughtFor.isAcceptableOrUnknown(data['bought_for']!, _boughtForMeta),
      );
    }
    if (data.containsKey('loan_account_last4')) {
      context.handle(
        _loanAccountLast4Meta,
        loanAccountLast4.isAcceptableOrUnknown(
          data['loan_account_last4']!,
          _loanAccountLast4Meta,
        ),
      );
    }
    if (data.containsKey('order_number')) {
      context.handle(
        _orderNumberMeta,
        orderNumber.isAcceptableOrUnknown(
          data['order_number']!,
          _orderNumberMeta,
        ),
      );
    }
    if (data.containsKey('last_checked_at')) {
      context.handle(
        _lastCheckedAtMeta,
        lastCheckedAt.isAcceptableOrUnknown(
          data['last_checked_at']!,
          _lastCheckedAtMeta,
        ),
      );
    }
    if (data.containsKey('last_amount')) {
      context.handle(
        _lastAmountMeta,
        lastAmount.isAcceptableOrUnknown(data['last_amount']!, _lastAmountMeta),
      );
    }
    if (data.containsKey('account_ref')) {
      context.handle(
        _accountRefMeta,
        accountRef.isAcceptableOrUnknown(data['account_ref']!, _accountRefMeta),
      );
    }
    if (data.containsKey('closed_at')) {
      context.handle(
        _closedAtMeta,
        closedAt.isAcceptableOrUnknown(data['closed_at']!, _closedAtMeta),
      );
    }
    if (data.containsKey('closed_how')) {
      context.handle(
        _closedHowMeta,
        closedHow.isAcceptableOrUnknown(data['closed_how']!, _closedHowMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalSubscription map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSubscription(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}amount'],
      )!,
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      billingCycle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}billing_cycle'],
      )!,
      nextBillingDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}next_billing_date'],
      )!,
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      ),
      isActive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_active'],
      )!,
      isPrivate: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_private'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      endDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}end_date'],
      ),
      paidBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paid_by'],
      ),
      financedThrough: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}financed_through'],
      ),
      totalInstallments: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_installments'],
      ),
      paidInstallments: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paid_installments'],
      ),
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      ),
      loanType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}loan_type'],
      ),
      lender: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lender'],
      ),
      dueDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}due_day'],
      ),
      markedHow: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}marked_how'],
      ),
      whoPays: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}who_pays'],
      ),
      splitJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}split_json'],
      ),
      remindDaysBefore: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}remind_days_before'],
      ),
      firstEmiMonth: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}first_emi_month'],
      ),
      loanAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}loan_amount'],
      ),
      interestRate: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}interest_rate'],
      ),
      interestKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}interest_kind'],
      ),
      boughtFor: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}bought_for'],
      ),
      loanAccountLast4: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}loan_account_last4'],
      ),
      orderNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}order_number'],
      ),
      lastCheckedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_checked_at'],
      ),
      lastAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}last_amount'],
      ),
      accountRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_ref'],
      ),
      closedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}closed_at'],
      ),
      closedHow: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}closed_how'],
      ),
    );
  }

  @override
  $LocalSubscriptionsTable createAlias(String alias) {
    return $LocalSubscriptionsTable(attachedDatabase, alias);
  }
}

class LocalSubscription extends DataClass
    implements Insertable<LocalSubscription> {
  final String id;
  final String homeId;
  final String name;
  final double amount;
  final String currency;
  final String billingCycle;
  final DateTime nextBillingDate;
  final String? category;
  final bool isActive;
  final bool isPrivate;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime? endDate;
  final String? paidBy;
  final String? financedThrough;
  final int? totalInstallments;
  final int? paidInstallments;
  final String? kind;
  final String? loanType;
  final String? lender;
  final int? dueDay;
  final String? markedHow;
  final String? whoPays;
  final String? splitJson;
  final int? remindDaysBefore;
  final String? firstEmiMonth;
  final double? loanAmount;
  final double? interestRate;
  final String? interestKind;
  final double? boughtFor;
  final String? loanAccountLast4;
  final String? orderNumber;
  final DateTime? lastCheckedAt;
  final double? lastAmount;
  final String? accountRef;
  final DateTime? closedAt;
  final String? closedHow;
  const LocalSubscription({
    required this.id,
    required this.homeId,
    required this.name,
    required this.amount,
    required this.currency,
    required this.billingCycle,
    required this.nextBillingDate,
    this.category,
    required this.isActive,
    required this.isPrivate,
    this.createdBy,
    required this.createdAt,
    this.endDate,
    this.paidBy,
    this.financedThrough,
    this.totalInstallments,
    this.paidInstallments,
    this.kind,
    this.loanType,
    this.lender,
    this.dueDay,
    this.markedHow,
    this.whoPays,
    this.splitJson,
    this.remindDaysBefore,
    this.firstEmiMonth,
    this.loanAmount,
    this.interestRate,
    this.interestKind,
    this.boughtFor,
    this.loanAccountLast4,
    this.orderNumber,
    this.lastCheckedAt,
    this.lastAmount,
    this.accountRef,
    this.closedAt,
    this.closedHow,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['name'] = Variable<String>(name);
    map['amount'] = Variable<double>(amount);
    map['currency'] = Variable<String>(currency);
    map['billing_cycle'] = Variable<String>(billingCycle);
    map['next_billing_date'] = Variable<DateTime>(nextBillingDate);
    if (!nullToAbsent || category != null) {
      map['category'] = Variable<String>(category);
    }
    map['is_active'] = Variable<bool>(isActive);
    map['is_private'] = Variable<bool>(isPrivate);
    if (!nullToAbsent || createdBy != null) {
      map['created_by'] = Variable<String>(createdBy);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || endDate != null) {
      map['end_date'] = Variable<DateTime>(endDate);
    }
    if (!nullToAbsent || paidBy != null) {
      map['paid_by'] = Variable<String>(paidBy);
    }
    if (!nullToAbsent || financedThrough != null) {
      map['financed_through'] = Variable<String>(financedThrough);
    }
    if (!nullToAbsent || totalInstallments != null) {
      map['total_installments'] = Variable<int>(totalInstallments);
    }
    if (!nullToAbsent || paidInstallments != null) {
      map['paid_installments'] = Variable<int>(paidInstallments);
    }
    if (!nullToAbsent || kind != null) {
      map['kind'] = Variable<String>(kind);
    }
    if (!nullToAbsent || loanType != null) {
      map['loan_type'] = Variable<String>(loanType);
    }
    if (!nullToAbsent || lender != null) {
      map['lender'] = Variable<String>(lender);
    }
    if (!nullToAbsent || dueDay != null) {
      map['due_day'] = Variable<int>(dueDay);
    }
    if (!nullToAbsent || markedHow != null) {
      map['marked_how'] = Variable<String>(markedHow);
    }
    if (!nullToAbsent || whoPays != null) {
      map['who_pays'] = Variable<String>(whoPays);
    }
    if (!nullToAbsent || splitJson != null) {
      map['split_json'] = Variable<String>(splitJson);
    }
    if (!nullToAbsent || remindDaysBefore != null) {
      map['remind_days_before'] = Variable<int>(remindDaysBefore);
    }
    if (!nullToAbsent || firstEmiMonth != null) {
      map['first_emi_month'] = Variable<String>(firstEmiMonth);
    }
    if (!nullToAbsent || loanAmount != null) {
      map['loan_amount'] = Variable<double>(loanAmount);
    }
    if (!nullToAbsent || interestRate != null) {
      map['interest_rate'] = Variable<double>(interestRate);
    }
    if (!nullToAbsent || interestKind != null) {
      map['interest_kind'] = Variable<String>(interestKind);
    }
    if (!nullToAbsent || boughtFor != null) {
      map['bought_for'] = Variable<double>(boughtFor);
    }
    if (!nullToAbsent || loanAccountLast4 != null) {
      map['loan_account_last4'] = Variable<String>(loanAccountLast4);
    }
    if (!nullToAbsent || orderNumber != null) {
      map['order_number'] = Variable<String>(orderNumber);
    }
    if (!nullToAbsent || lastCheckedAt != null) {
      map['last_checked_at'] = Variable<DateTime>(lastCheckedAt);
    }
    if (!nullToAbsent || lastAmount != null) {
      map['last_amount'] = Variable<double>(lastAmount);
    }
    if (!nullToAbsent || accountRef != null) {
      map['account_ref'] = Variable<String>(accountRef);
    }
    if (!nullToAbsent || closedAt != null) {
      map['closed_at'] = Variable<DateTime>(closedAt);
    }
    if (!nullToAbsent || closedHow != null) {
      map['closed_how'] = Variable<String>(closedHow);
    }
    return map;
  }

  LocalSubscriptionsCompanion toCompanion(bool nullToAbsent) {
    return LocalSubscriptionsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      name: Value(name),
      amount: Value(amount),
      currency: Value(currency),
      billingCycle: Value(billingCycle),
      nextBillingDate: Value(nextBillingDate),
      category: category == null && nullToAbsent
          ? const Value.absent()
          : Value(category),
      isActive: Value(isActive),
      isPrivate: Value(isPrivate),
      createdBy: createdBy == null && nullToAbsent
          ? const Value.absent()
          : Value(createdBy),
      createdAt: Value(createdAt),
      endDate: endDate == null && nullToAbsent
          ? const Value.absent()
          : Value(endDate),
      paidBy: paidBy == null && nullToAbsent
          ? const Value.absent()
          : Value(paidBy),
      financedThrough: financedThrough == null && nullToAbsent
          ? const Value.absent()
          : Value(financedThrough),
      totalInstallments: totalInstallments == null && nullToAbsent
          ? const Value.absent()
          : Value(totalInstallments),
      paidInstallments: paidInstallments == null && nullToAbsent
          ? const Value.absent()
          : Value(paidInstallments),
      kind: kind == null && nullToAbsent ? const Value.absent() : Value(kind),
      loanType: loanType == null && nullToAbsent
          ? const Value.absent()
          : Value(loanType),
      lender: lender == null && nullToAbsent
          ? const Value.absent()
          : Value(lender),
      dueDay: dueDay == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDay),
      markedHow: markedHow == null && nullToAbsent
          ? const Value.absent()
          : Value(markedHow),
      whoPays: whoPays == null && nullToAbsent
          ? const Value.absent()
          : Value(whoPays),
      splitJson: splitJson == null && nullToAbsent
          ? const Value.absent()
          : Value(splitJson),
      remindDaysBefore: remindDaysBefore == null && nullToAbsent
          ? const Value.absent()
          : Value(remindDaysBefore),
      firstEmiMonth: firstEmiMonth == null && nullToAbsent
          ? const Value.absent()
          : Value(firstEmiMonth),
      loanAmount: loanAmount == null && nullToAbsent
          ? const Value.absent()
          : Value(loanAmount),
      interestRate: interestRate == null && nullToAbsent
          ? const Value.absent()
          : Value(interestRate),
      interestKind: interestKind == null && nullToAbsent
          ? const Value.absent()
          : Value(interestKind),
      boughtFor: boughtFor == null && nullToAbsent
          ? const Value.absent()
          : Value(boughtFor),
      loanAccountLast4: loanAccountLast4 == null && nullToAbsent
          ? const Value.absent()
          : Value(loanAccountLast4),
      orderNumber: orderNumber == null && nullToAbsent
          ? const Value.absent()
          : Value(orderNumber),
      lastCheckedAt: lastCheckedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastCheckedAt),
      lastAmount: lastAmount == null && nullToAbsent
          ? const Value.absent()
          : Value(lastAmount),
      accountRef: accountRef == null && nullToAbsent
          ? const Value.absent()
          : Value(accountRef),
      closedAt: closedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(closedAt),
      closedHow: closedHow == null && nullToAbsent
          ? const Value.absent()
          : Value(closedHow),
    );
  }

  factory LocalSubscription.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSubscription(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      name: serializer.fromJson<String>(json['name']),
      amount: serializer.fromJson<double>(json['amount']),
      currency: serializer.fromJson<String>(json['currency']),
      billingCycle: serializer.fromJson<String>(json['billingCycle']),
      nextBillingDate: serializer.fromJson<DateTime>(json['nextBillingDate']),
      category: serializer.fromJson<String?>(json['category']),
      isActive: serializer.fromJson<bool>(json['isActive']),
      isPrivate: serializer.fromJson<bool>(json['isPrivate']),
      createdBy: serializer.fromJson<String?>(json['createdBy']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      endDate: serializer.fromJson<DateTime?>(json['endDate']),
      paidBy: serializer.fromJson<String?>(json['paidBy']),
      financedThrough: serializer.fromJson<String?>(json['financedThrough']),
      totalInstallments: serializer.fromJson<int?>(json['totalInstallments']),
      paidInstallments: serializer.fromJson<int?>(json['paidInstallments']),
      kind: serializer.fromJson<String?>(json['kind']),
      loanType: serializer.fromJson<String?>(json['loanType']),
      lender: serializer.fromJson<String?>(json['lender']),
      dueDay: serializer.fromJson<int?>(json['dueDay']),
      markedHow: serializer.fromJson<String?>(json['markedHow']),
      whoPays: serializer.fromJson<String?>(json['whoPays']),
      splitJson: serializer.fromJson<String?>(json['splitJson']),
      remindDaysBefore: serializer.fromJson<int?>(json['remindDaysBefore']),
      firstEmiMonth: serializer.fromJson<String?>(json['firstEmiMonth']),
      loanAmount: serializer.fromJson<double?>(json['loanAmount']),
      interestRate: serializer.fromJson<double?>(json['interestRate']),
      interestKind: serializer.fromJson<String?>(json['interestKind']),
      boughtFor: serializer.fromJson<double?>(json['boughtFor']),
      loanAccountLast4: serializer.fromJson<String?>(json['loanAccountLast4']),
      orderNumber: serializer.fromJson<String?>(json['orderNumber']),
      lastCheckedAt: serializer.fromJson<DateTime?>(json['lastCheckedAt']),
      lastAmount: serializer.fromJson<double?>(json['lastAmount']),
      accountRef: serializer.fromJson<String?>(json['accountRef']),
      closedAt: serializer.fromJson<DateTime?>(json['closedAt']),
      closedHow: serializer.fromJson<String?>(json['closedHow']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'name': serializer.toJson<String>(name),
      'amount': serializer.toJson<double>(amount),
      'currency': serializer.toJson<String>(currency),
      'billingCycle': serializer.toJson<String>(billingCycle),
      'nextBillingDate': serializer.toJson<DateTime>(nextBillingDate),
      'category': serializer.toJson<String?>(category),
      'isActive': serializer.toJson<bool>(isActive),
      'isPrivate': serializer.toJson<bool>(isPrivate),
      'createdBy': serializer.toJson<String?>(createdBy),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'endDate': serializer.toJson<DateTime?>(endDate),
      'paidBy': serializer.toJson<String?>(paidBy),
      'financedThrough': serializer.toJson<String?>(financedThrough),
      'totalInstallments': serializer.toJson<int?>(totalInstallments),
      'paidInstallments': serializer.toJson<int?>(paidInstallments),
      'kind': serializer.toJson<String?>(kind),
      'loanType': serializer.toJson<String?>(loanType),
      'lender': serializer.toJson<String?>(lender),
      'dueDay': serializer.toJson<int?>(dueDay),
      'markedHow': serializer.toJson<String?>(markedHow),
      'whoPays': serializer.toJson<String?>(whoPays),
      'splitJson': serializer.toJson<String?>(splitJson),
      'remindDaysBefore': serializer.toJson<int?>(remindDaysBefore),
      'firstEmiMonth': serializer.toJson<String?>(firstEmiMonth),
      'loanAmount': serializer.toJson<double?>(loanAmount),
      'interestRate': serializer.toJson<double?>(interestRate),
      'interestKind': serializer.toJson<String?>(interestKind),
      'boughtFor': serializer.toJson<double?>(boughtFor),
      'loanAccountLast4': serializer.toJson<String?>(loanAccountLast4),
      'orderNumber': serializer.toJson<String?>(orderNumber),
      'lastCheckedAt': serializer.toJson<DateTime?>(lastCheckedAt),
      'lastAmount': serializer.toJson<double?>(lastAmount),
      'accountRef': serializer.toJson<String?>(accountRef),
      'closedAt': serializer.toJson<DateTime?>(closedAt),
      'closedHow': serializer.toJson<String?>(closedHow),
    };
  }

  LocalSubscription copyWith({
    String? id,
    String? homeId,
    String? name,
    double? amount,
    String? currency,
    String? billingCycle,
    DateTime? nextBillingDate,
    Value<String?> category = const Value.absent(),
    bool? isActive,
    bool? isPrivate,
    Value<String?> createdBy = const Value.absent(),
    DateTime? createdAt,
    Value<DateTime?> endDate = const Value.absent(),
    Value<String?> paidBy = const Value.absent(),
    Value<String?> financedThrough = const Value.absent(),
    Value<int?> totalInstallments = const Value.absent(),
    Value<int?> paidInstallments = const Value.absent(),
    Value<String?> kind = const Value.absent(),
    Value<String?> loanType = const Value.absent(),
    Value<String?> lender = const Value.absent(),
    Value<int?> dueDay = const Value.absent(),
    Value<String?> markedHow = const Value.absent(),
    Value<String?> whoPays = const Value.absent(),
    Value<String?> splitJson = const Value.absent(),
    Value<int?> remindDaysBefore = const Value.absent(),
    Value<String?> firstEmiMonth = const Value.absent(),
    Value<double?> loanAmount = const Value.absent(),
    Value<double?> interestRate = const Value.absent(),
    Value<String?> interestKind = const Value.absent(),
    Value<double?> boughtFor = const Value.absent(),
    Value<String?> loanAccountLast4 = const Value.absent(),
    Value<String?> orderNumber = const Value.absent(),
    Value<DateTime?> lastCheckedAt = const Value.absent(),
    Value<double?> lastAmount = const Value.absent(),
    Value<String?> accountRef = const Value.absent(),
    Value<DateTime?> closedAt = const Value.absent(),
    Value<String?> closedHow = const Value.absent(),
  }) => LocalSubscription(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    name: name ?? this.name,
    amount: amount ?? this.amount,
    currency: currency ?? this.currency,
    billingCycle: billingCycle ?? this.billingCycle,
    nextBillingDate: nextBillingDate ?? this.nextBillingDate,
    category: category.present ? category.value : this.category,
    isActive: isActive ?? this.isActive,
    isPrivate: isPrivate ?? this.isPrivate,
    createdBy: createdBy.present ? createdBy.value : this.createdBy,
    createdAt: createdAt ?? this.createdAt,
    endDate: endDate.present ? endDate.value : this.endDate,
    paidBy: paidBy.present ? paidBy.value : this.paidBy,
    financedThrough: financedThrough.present
        ? financedThrough.value
        : this.financedThrough,
    totalInstallments: totalInstallments.present
        ? totalInstallments.value
        : this.totalInstallments,
    paidInstallments: paidInstallments.present
        ? paidInstallments.value
        : this.paidInstallments,
    kind: kind.present ? kind.value : this.kind,
    loanType: loanType.present ? loanType.value : this.loanType,
    lender: lender.present ? lender.value : this.lender,
    dueDay: dueDay.present ? dueDay.value : this.dueDay,
    markedHow: markedHow.present ? markedHow.value : this.markedHow,
    whoPays: whoPays.present ? whoPays.value : this.whoPays,
    splitJson: splitJson.present ? splitJson.value : this.splitJson,
    remindDaysBefore: remindDaysBefore.present
        ? remindDaysBefore.value
        : this.remindDaysBefore,
    firstEmiMonth: firstEmiMonth.present
        ? firstEmiMonth.value
        : this.firstEmiMonth,
    loanAmount: loanAmount.present ? loanAmount.value : this.loanAmount,
    interestRate: interestRate.present ? interestRate.value : this.interestRate,
    interestKind: interestKind.present ? interestKind.value : this.interestKind,
    boughtFor: boughtFor.present ? boughtFor.value : this.boughtFor,
    loanAccountLast4: loanAccountLast4.present
        ? loanAccountLast4.value
        : this.loanAccountLast4,
    orderNumber: orderNumber.present ? orderNumber.value : this.orderNumber,
    lastCheckedAt: lastCheckedAt.present
        ? lastCheckedAt.value
        : this.lastCheckedAt,
    lastAmount: lastAmount.present ? lastAmount.value : this.lastAmount,
    accountRef: accountRef.present ? accountRef.value : this.accountRef,
    closedAt: closedAt.present ? closedAt.value : this.closedAt,
    closedHow: closedHow.present ? closedHow.value : this.closedHow,
  );
  LocalSubscription copyWithCompanion(LocalSubscriptionsCompanion data) {
    return LocalSubscription(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      name: data.name.present ? data.name.value : this.name,
      amount: data.amount.present ? data.amount.value : this.amount,
      currency: data.currency.present ? data.currency.value : this.currency,
      billingCycle: data.billingCycle.present
          ? data.billingCycle.value
          : this.billingCycle,
      nextBillingDate: data.nextBillingDate.present
          ? data.nextBillingDate.value
          : this.nextBillingDate,
      category: data.category.present ? data.category.value : this.category,
      isActive: data.isActive.present ? data.isActive.value : this.isActive,
      isPrivate: data.isPrivate.present ? data.isPrivate.value : this.isPrivate,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      endDate: data.endDate.present ? data.endDate.value : this.endDate,
      paidBy: data.paidBy.present ? data.paidBy.value : this.paidBy,
      financedThrough: data.financedThrough.present
          ? data.financedThrough.value
          : this.financedThrough,
      totalInstallments: data.totalInstallments.present
          ? data.totalInstallments.value
          : this.totalInstallments,
      paidInstallments: data.paidInstallments.present
          ? data.paidInstallments.value
          : this.paidInstallments,
      kind: data.kind.present ? data.kind.value : this.kind,
      loanType: data.loanType.present ? data.loanType.value : this.loanType,
      lender: data.lender.present ? data.lender.value : this.lender,
      dueDay: data.dueDay.present ? data.dueDay.value : this.dueDay,
      markedHow: data.markedHow.present ? data.markedHow.value : this.markedHow,
      whoPays: data.whoPays.present ? data.whoPays.value : this.whoPays,
      splitJson: data.splitJson.present ? data.splitJson.value : this.splitJson,
      remindDaysBefore: data.remindDaysBefore.present
          ? data.remindDaysBefore.value
          : this.remindDaysBefore,
      firstEmiMonth: data.firstEmiMonth.present
          ? data.firstEmiMonth.value
          : this.firstEmiMonth,
      loanAmount: data.loanAmount.present
          ? data.loanAmount.value
          : this.loanAmount,
      interestRate: data.interestRate.present
          ? data.interestRate.value
          : this.interestRate,
      interestKind: data.interestKind.present
          ? data.interestKind.value
          : this.interestKind,
      boughtFor: data.boughtFor.present ? data.boughtFor.value : this.boughtFor,
      loanAccountLast4: data.loanAccountLast4.present
          ? data.loanAccountLast4.value
          : this.loanAccountLast4,
      orderNumber: data.orderNumber.present
          ? data.orderNumber.value
          : this.orderNumber,
      lastCheckedAt: data.lastCheckedAt.present
          ? data.lastCheckedAt.value
          : this.lastCheckedAt,
      lastAmount: data.lastAmount.present
          ? data.lastAmount.value
          : this.lastAmount,
      accountRef: data.accountRef.present
          ? data.accountRef.value
          : this.accountRef,
      closedAt: data.closedAt.present ? data.closedAt.value : this.closedAt,
      closedHow: data.closedHow.present ? data.closedHow.value : this.closedHow,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSubscription(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('amount: $amount, ')
          ..write('currency: $currency, ')
          ..write('billingCycle: $billingCycle, ')
          ..write('nextBillingDate: $nextBillingDate, ')
          ..write('category: $category, ')
          ..write('isActive: $isActive, ')
          ..write('isPrivate: $isPrivate, ')
          ..write('createdBy: $createdBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('endDate: $endDate, ')
          ..write('paidBy: $paidBy, ')
          ..write('financedThrough: $financedThrough, ')
          ..write('totalInstallments: $totalInstallments, ')
          ..write('paidInstallments: $paidInstallments, ')
          ..write('kind: $kind, ')
          ..write('loanType: $loanType, ')
          ..write('lender: $lender, ')
          ..write('dueDay: $dueDay, ')
          ..write('markedHow: $markedHow, ')
          ..write('whoPays: $whoPays, ')
          ..write('splitJson: $splitJson, ')
          ..write('remindDaysBefore: $remindDaysBefore, ')
          ..write('firstEmiMonth: $firstEmiMonth, ')
          ..write('loanAmount: $loanAmount, ')
          ..write('interestRate: $interestRate, ')
          ..write('interestKind: $interestKind, ')
          ..write('boughtFor: $boughtFor, ')
          ..write('loanAccountLast4: $loanAccountLast4, ')
          ..write('orderNumber: $orderNumber, ')
          ..write('lastCheckedAt: $lastCheckedAt, ')
          ..write('lastAmount: $lastAmount, ')
          ..write('accountRef: $accountRef, ')
          ..write('closedAt: $closedAt, ')
          ..write('closedHow: $closedHow')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    homeId,
    name,
    amount,
    currency,
    billingCycle,
    nextBillingDate,
    category,
    isActive,
    isPrivate,
    createdBy,
    createdAt,
    endDate,
    paidBy,
    financedThrough,
    totalInstallments,
    paidInstallments,
    kind,
    loanType,
    lender,
    dueDay,
    markedHow,
    whoPays,
    splitJson,
    remindDaysBefore,
    firstEmiMonth,
    loanAmount,
    interestRate,
    interestKind,
    boughtFor,
    loanAccountLast4,
    orderNumber,
    lastCheckedAt,
    lastAmount,
    accountRef,
    closedAt,
    closedHow,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSubscription &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.name == this.name &&
          other.amount == this.amount &&
          other.currency == this.currency &&
          other.billingCycle == this.billingCycle &&
          other.nextBillingDate == this.nextBillingDate &&
          other.category == this.category &&
          other.isActive == this.isActive &&
          other.isPrivate == this.isPrivate &&
          other.createdBy == this.createdBy &&
          other.createdAt == this.createdAt &&
          other.endDate == this.endDate &&
          other.paidBy == this.paidBy &&
          other.financedThrough == this.financedThrough &&
          other.totalInstallments == this.totalInstallments &&
          other.paidInstallments == this.paidInstallments &&
          other.kind == this.kind &&
          other.loanType == this.loanType &&
          other.lender == this.lender &&
          other.dueDay == this.dueDay &&
          other.markedHow == this.markedHow &&
          other.whoPays == this.whoPays &&
          other.splitJson == this.splitJson &&
          other.remindDaysBefore == this.remindDaysBefore &&
          other.firstEmiMonth == this.firstEmiMonth &&
          other.loanAmount == this.loanAmount &&
          other.interestRate == this.interestRate &&
          other.interestKind == this.interestKind &&
          other.boughtFor == this.boughtFor &&
          other.loanAccountLast4 == this.loanAccountLast4 &&
          other.orderNumber == this.orderNumber &&
          other.lastCheckedAt == this.lastCheckedAt &&
          other.lastAmount == this.lastAmount &&
          other.accountRef == this.accountRef &&
          other.closedAt == this.closedAt &&
          other.closedHow == this.closedHow);
}

class LocalSubscriptionsCompanion extends UpdateCompanion<LocalSubscription> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> name;
  final Value<double> amount;
  final Value<String> currency;
  final Value<String> billingCycle;
  final Value<DateTime> nextBillingDate;
  final Value<String?> category;
  final Value<bool> isActive;
  final Value<bool> isPrivate;
  final Value<String?> createdBy;
  final Value<DateTime> createdAt;
  final Value<DateTime?> endDate;
  final Value<String?> paidBy;
  final Value<String?> financedThrough;
  final Value<int?> totalInstallments;
  final Value<int?> paidInstallments;
  final Value<String?> kind;
  final Value<String?> loanType;
  final Value<String?> lender;
  final Value<int?> dueDay;
  final Value<String?> markedHow;
  final Value<String?> whoPays;
  final Value<String?> splitJson;
  final Value<int?> remindDaysBefore;
  final Value<String?> firstEmiMonth;
  final Value<double?> loanAmount;
  final Value<double?> interestRate;
  final Value<String?> interestKind;
  final Value<double?> boughtFor;
  final Value<String?> loanAccountLast4;
  final Value<String?> orderNumber;
  final Value<DateTime?> lastCheckedAt;
  final Value<double?> lastAmount;
  final Value<String?> accountRef;
  final Value<DateTime?> closedAt;
  final Value<String?> closedHow;
  final Value<int> rowid;
  const LocalSubscriptionsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.name = const Value.absent(),
    this.amount = const Value.absent(),
    this.currency = const Value.absent(),
    this.billingCycle = const Value.absent(),
    this.nextBillingDate = const Value.absent(),
    this.category = const Value.absent(),
    this.isActive = const Value.absent(),
    this.isPrivate = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.endDate = const Value.absent(),
    this.paidBy = const Value.absent(),
    this.financedThrough = const Value.absent(),
    this.totalInstallments = const Value.absent(),
    this.paidInstallments = const Value.absent(),
    this.kind = const Value.absent(),
    this.loanType = const Value.absent(),
    this.lender = const Value.absent(),
    this.dueDay = const Value.absent(),
    this.markedHow = const Value.absent(),
    this.whoPays = const Value.absent(),
    this.splitJson = const Value.absent(),
    this.remindDaysBefore = const Value.absent(),
    this.firstEmiMonth = const Value.absent(),
    this.loanAmount = const Value.absent(),
    this.interestRate = const Value.absent(),
    this.interestKind = const Value.absent(),
    this.boughtFor = const Value.absent(),
    this.loanAccountLast4 = const Value.absent(),
    this.orderNumber = const Value.absent(),
    this.lastCheckedAt = const Value.absent(),
    this.lastAmount = const Value.absent(),
    this.accountRef = const Value.absent(),
    this.closedAt = const Value.absent(),
    this.closedHow = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSubscriptionsCompanion.insert({
    required String id,
    required String homeId,
    required String name,
    required double amount,
    this.currency = const Value.absent(),
    this.billingCycle = const Value.absent(),
    required DateTime nextBillingDate,
    this.category = const Value.absent(),
    this.isActive = const Value.absent(),
    this.isPrivate = const Value.absent(),
    this.createdBy = const Value.absent(),
    required DateTime createdAt,
    this.endDate = const Value.absent(),
    this.paidBy = const Value.absent(),
    this.financedThrough = const Value.absent(),
    this.totalInstallments = const Value.absent(),
    this.paidInstallments = const Value.absent(),
    this.kind = const Value.absent(),
    this.loanType = const Value.absent(),
    this.lender = const Value.absent(),
    this.dueDay = const Value.absent(),
    this.markedHow = const Value.absent(),
    this.whoPays = const Value.absent(),
    this.splitJson = const Value.absent(),
    this.remindDaysBefore = const Value.absent(),
    this.firstEmiMonth = const Value.absent(),
    this.loanAmount = const Value.absent(),
    this.interestRate = const Value.absent(),
    this.interestKind = const Value.absent(),
    this.boughtFor = const Value.absent(),
    this.loanAccountLast4 = const Value.absent(),
    this.orderNumber = const Value.absent(),
    this.lastCheckedAt = const Value.absent(),
    this.lastAmount = const Value.absent(),
    this.accountRef = const Value.absent(),
    this.closedAt = const Value.absent(),
    this.closedHow = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       name = Value(name),
       amount = Value(amount),
       nextBillingDate = Value(nextBillingDate),
       createdAt = Value(createdAt);
  static Insertable<LocalSubscription> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? name,
    Expression<double>? amount,
    Expression<String>? currency,
    Expression<String>? billingCycle,
    Expression<DateTime>? nextBillingDate,
    Expression<String>? category,
    Expression<bool>? isActive,
    Expression<bool>? isPrivate,
    Expression<String>? createdBy,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? endDate,
    Expression<String>? paidBy,
    Expression<String>? financedThrough,
    Expression<int>? totalInstallments,
    Expression<int>? paidInstallments,
    Expression<String>? kind,
    Expression<String>? loanType,
    Expression<String>? lender,
    Expression<int>? dueDay,
    Expression<String>? markedHow,
    Expression<String>? whoPays,
    Expression<String>? splitJson,
    Expression<int>? remindDaysBefore,
    Expression<String>? firstEmiMonth,
    Expression<double>? loanAmount,
    Expression<double>? interestRate,
    Expression<String>? interestKind,
    Expression<double>? boughtFor,
    Expression<String>? loanAccountLast4,
    Expression<String>? orderNumber,
    Expression<DateTime>? lastCheckedAt,
    Expression<double>? lastAmount,
    Expression<String>? accountRef,
    Expression<DateTime>? closedAt,
    Expression<String>? closedHow,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (name != null) 'name': name,
      if (amount != null) 'amount': amount,
      if (currency != null) 'currency': currency,
      if (billingCycle != null) 'billing_cycle': billingCycle,
      if (nextBillingDate != null) 'next_billing_date': nextBillingDate,
      if (category != null) 'category': category,
      if (isActive != null) 'is_active': isActive,
      if (isPrivate != null) 'is_private': isPrivate,
      if (createdBy != null) 'created_by': createdBy,
      if (createdAt != null) 'created_at': createdAt,
      if (endDate != null) 'end_date': endDate,
      if (paidBy != null) 'paid_by': paidBy,
      if (financedThrough != null) 'financed_through': financedThrough,
      if (totalInstallments != null) 'total_installments': totalInstallments,
      if (paidInstallments != null) 'paid_installments': paidInstallments,
      if (kind != null) 'kind': kind,
      if (loanType != null) 'loan_type': loanType,
      if (lender != null) 'lender': lender,
      if (dueDay != null) 'due_day': dueDay,
      if (markedHow != null) 'marked_how': markedHow,
      if (whoPays != null) 'who_pays': whoPays,
      if (splitJson != null) 'split_json': splitJson,
      if (remindDaysBefore != null) 'remind_days_before': remindDaysBefore,
      if (firstEmiMonth != null) 'first_emi_month': firstEmiMonth,
      if (loanAmount != null) 'loan_amount': loanAmount,
      if (interestRate != null) 'interest_rate': interestRate,
      if (interestKind != null) 'interest_kind': interestKind,
      if (boughtFor != null) 'bought_for': boughtFor,
      if (loanAccountLast4 != null) 'loan_account_last4': loanAccountLast4,
      if (orderNumber != null) 'order_number': orderNumber,
      if (lastCheckedAt != null) 'last_checked_at': lastCheckedAt,
      if (lastAmount != null) 'last_amount': lastAmount,
      if (accountRef != null) 'account_ref': accountRef,
      if (closedAt != null) 'closed_at': closedAt,
      if (closedHow != null) 'closed_how': closedHow,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSubscriptionsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? name,
    Value<double>? amount,
    Value<String>? currency,
    Value<String>? billingCycle,
    Value<DateTime>? nextBillingDate,
    Value<String?>? category,
    Value<bool>? isActive,
    Value<bool>? isPrivate,
    Value<String?>? createdBy,
    Value<DateTime>? createdAt,
    Value<DateTime?>? endDate,
    Value<String?>? paidBy,
    Value<String?>? financedThrough,
    Value<int?>? totalInstallments,
    Value<int?>? paidInstallments,
    Value<String?>? kind,
    Value<String?>? loanType,
    Value<String?>? lender,
    Value<int?>? dueDay,
    Value<String?>? markedHow,
    Value<String?>? whoPays,
    Value<String?>? splitJson,
    Value<int?>? remindDaysBefore,
    Value<String?>? firstEmiMonth,
    Value<double?>? loanAmount,
    Value<double?>? interestRate,
    Value<String?>? interestKind,
    Value<double?>? boughtFor,
    Value<String?>? loanAccountLast4,
    Value<String?>? orderNumber,
    Value<DateTime?>? lastCheckedAt,
    Value<double?>? lastAmount,
    Value<String?>? accountRef,
    Value<DateTime?>? closedAt,
    Value<String?>? closedHow,
    Value<int>? rowid,
  }) {
    return LocalSubscriptionsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      billingCycle: billingCycle ?? this.billingCycle,
      nextBillingDate: nextBillingDate ?? this.nextBillingDate,
      category: category ?? this.category,
      isActive: isActive ?? this.isActive,
      isPrivate: isPrivate ?? this.isPrivate,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      endDate: endDate ?? this.endDate,
      paidBy: paidBy ?? this.paidBy,
      financedThrough: financedThrough ?? this.financedThrough,
      totalInstallments: totalInstallments ?? this.totalInstallments,
      paidInstallments: paidInstallments ?? this.paidInstallments,
      kind: kind ?? this.kind,
      loanType: loanType ?? this.loanType,
      lender: lender ?? this.lender,
      dueDay: dueDay ?? this.dueDay,
      markedHow: markedHow ?? this.markedHow,
      whoPays: whoPays ?? this.whoPays,
      splitJson: splitJson ?? this.splitJson,
      remindDaysBefore: remindDaysBefore ?? this.remindDaysBefore,
      firstEmiMonth: firstEmiMonth ?? this.firstEmiMonth,
      loanAmount: loanAmount ?? this.loanAmount,
      interestRate: interestRate ?? this.interestRate,
      interestKind: interestKind ?? this.interestKind,
      boughtFor: boughtFor ?? this.boughtFor,
      loanAccountLast4: loanAccountLast4 ?? this.loanAccountLast4,
      orderNumber: orderNumber ?? this.orderNumber,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      lastAmount: lastAmount ?? this.lastAmount,
      accountRef: accountRef ?? this.accountRef,
      closedAt: closedAt ?? this.closedAt,
      closedHow: closedHow ?? this.closedHow,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (amount.present) {
      map['amount'] = Variable<double>(amount.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (billingCycle.present) {
      map['billing_cycle'] = Variable<String>(billingCycle.value);
    }
    if (nextBillingDate.present) {
      map['next_billing_date'] = Variable<DateTime>(nextBillingDate.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (isActive.present) {
      map['is_active'] = Variable<bool>(isActive.value);
    }
    if (isPrivate.present) {
      map['is_private'] = Variable<bool>(isPrivate.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (endDate.present) {
      map['end_date'] = Variable<DateTime>(endDate.value);
    }
    if (paidBy.present) {
      map['paid_by'] = Variable<String>(paidBy.value);
    }
    if (financedThrough.present) {
      map['financed_through'] = Variable<String>(financedThrough.value);
    }
    if (totalInstallments.present) {
      map['total_installments'] = Variable<int>(totalInstallments.value);
    }
    if (paidInstallments.present) {
      map['paid_installments'] = Variable<int>(paidInstallments.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (loanType.present) {
      map['loan_type'] = Variable<String>(loanType.value);
    }
    if (lender.present) {
      map['lender'] = Variable<String>(lender.value);
    }
    if (dueDay.present) {
      map['due_day'] = Variable<int>(dueDay.value);
    }
    if (markedHow.present) {
      map['marked_how'] = Variable<String>(markedHow.value);
    }
    if (whoPays.present) {
      map['who_pays'] = Variable<String>(whoPays.value);
    }
    if (splitJson.present) {
      map['split_json'] = Variable<String>(splitJson.value);
    }
    if (remindDaysBefore.present) {
      map['remind_days_before'] = Variable<int>(remindDaysBefore.value);
    }
    if (firstEmiMonth.present) {
      map['first_emi_month'] = Variable<String>(firstEmiMonth.value);
    }
    if (loanAmount.present) {
      map['loan_amount'] = Variable<double>(loanAmount.value);
    }
    if (interestRate.present) {
      map['interest_rate'] = Variable<double>(interestRate.value);
    }
    if (interestKind.present) {
      map['interest_kind'] = Variable<String>(interestKind.value);
    }
    if (boughtFor.present) {
      map['bought_for'] = Variable<double>(boughtFor.value);
    }
    if (loanAccountLast4.present) {
      map['loan_account_last4'] = Variable<String>(loanAccountLast4.value);
    }
    if (orderNumber.present) {
      map['order_number'] = Variable<String>(orderNumber.value);
    }
    if (lastCheckedAt.present) {
      map['last_checked_at'] = Variable<DateTime>(lastCheckedAt.value);
    }
    if (lastAmount.present) {
      map['last_amount'] = Variable<double>(lastAmount.value);
    }
    if (accountRef.present) {
      map['account_ref'] = Variable<String>(accountRef.value);
    }
    if (closedAt.present) {
      map['closed_at'] = Variable<DateTime>(closedAt.value);
    }
    if (closedHow.present) {
      map['closed_how'] = Variable<String>(closedHow.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSubscriptionsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('amount: $amount, ')
          ..write('currency: $currency, ')
          ..write('billingCycle: $billingCycle, ')
          ..write('nextBillingDate: $nextBillingDate, ')
          ..write('category: $category, ')
          ..write('isActive: $isActive, ')
          ..write('isPrivate: $isPrivate, ')
          ..write('createdBy: $createdBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('endDate: $endDate, ')
          ..write('paidBy: $paidBy, ')
          ..write('financedThrough: $financedThrough, ')
          ..write('totalInstallments: $totalInstallments, ')
          ..write('paidInstallments: $paidInstallments, ')
          ..write('kind: $kind, ')
          ..write('loanType: $loanType, ')
          ..write('lender: $lender, ')
          ..write('dueDay: $dueDay, ')
          ..write('markedHow: $markedHow, ')
          ..write('whoPays: $whoPays, ')
          ..write('splitJson: $splitJson, ')
          ..write('remindDaysBefore: $remindDaysBefore, ')
          ..write('firstEmiMonth: $firstEmiMonth, ')
          ..write('loanAmount: $loanAmount, ')
          ..write('interestRate: $interestRate, ')
          ..write('interestKind: $interestKind, ')
          ..write('boughtFor: $boughtFor, ')
          ..write('loanAccountLast4: $loanAccountLast4, ')
          ..write('orderNumber: $orderNumber, ')
          ..write('lastCheckedAt: $lastCheckedAt, ')
          ..write('lastAmount: $lastAmount, ')
          ..write('accountRef: $accountRef, ')
          ..write('closedAt: $closedAt, ')
          ..write('closedHow: $closedHow, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalExpensesTable extends LocalExpenses
    with TableInfo<$LocalExpensesTable, LocalExpense> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalExpensesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  @override
  late final GeneratedColumn<double> amount = GeneratedColumn<double>(
    'amount',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('USD'),
  );
  static const VerificationMeta _paidByMeta = const VerificationMeta('paidBy');
  @override
  late final GeneratedColumn<String> paidBy = GeneratedColumn<String>(
    'paid_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _splitRatioMeta = const VerificationMeta(
    'splitRatio',
  );
  @override
  late final GeneratedColumn<double> splitRatio = GeneratedColumn<double>(
    'split_ratio',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.5),
  );
  static const VerificationMeta _expenseDateMeta = const VerificationMeta(
    'expenseDate',
  );
  @override
  late final GeneratedColumn<DateTime> expenseDate = GeneratedColumn<DateTime>(
    'expense_date',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _paymentMethodMeta = const VerificationMeta(
    'paymentMethod',
  );
  @override
  late final GeneratedColumn<String> paymentMethod = GeneratedColumn<String>(
    'payment_method',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isTransferMeta = const VerificationMeta(
    'isTransfer',
  );
  @override
  late final GeneratedColumn<bool> isTransfer = GeneratedColumn<bool>(
    'is_transfer',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_transfer" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountRefMeta = const VerificationMeta(
    'accountRef',
  );
  @override
  late final GeneratedColumn<String> accountRef = GeneratedColumn<String>(
    'account_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    title,
    amount,
    currency,
    paidBy,
    splitRatio,
    expenseDate,
    category,
    paymentMethod,
    isTransfer,
    createdAt,
    accountRef,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_expenses';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalExpense> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('amount')) {
      context.handle(
        _amountMeta,
        amount.isAcceptableOrUnknown(data['amount']!, _amountMeta),
      );
    } else if (isInserting) {
      context.missing(_amountMeta);
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    }
    if (data.containsKey('paid_by')) {
      context.handle(
        _paidByMeta,
        paidBy.isAcceptableOrUnknown(data['paid_by']!, _paidByMeta),
      );
    } else if (isInserting) {
      context.missing(_paidByMeta);
    }
    if (data.containsKey('split_ratio')) {
      context.handle(
        _splitRatioMeta,
        splitRatio.isAcceptableOrUnknown(data['split_ratio']!, _splitRatioMeta),
      );
    }
    if (data.containsKey('expense_date')) {
      context.handle(
        _expenseDateMeta,
        expenseDate.isAcceptableOrUnknown(
          data['expense_date']!,
          _expenseDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_expenseDateMeta);
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('payment_method')) {
      context.handle(
        _paymentMethodMeta,
        paymentMethod.isAcceptableOrUnknown(
          data['payment_method']!,
          _paymentMethodMeta,
        ),
      );
    }
    if (data.containsKey('is_transfer')) {
      context.handle(
        _isTransferMeta,
        isTransfer.isAcceptableOrUnknown(data['is_transfer']!, _isTransferMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('account_ref')) {
      context.handle(
        _accountRefMeta,
        accountRef.isAcceptableOrUnknown(data['account_ref']!, _accountRefMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalExpense map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalExpense(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}amount'],
      )!,
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      paidBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paid_by'],
      )!,
      splitRatio: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}split_ratio'],
      )!,
      expenseDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}expense_date'],
      )!,
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      ),
      paymentMethod: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payment_method'],
      ),
      isTransfer: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_transfer'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      accountRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_ref'],
      ),
    );
  }

  @override
  $LocalExpensesTable createAlias(String alias) {
    return $LocalExpensesTable(attachedDatabase, alias);
  }
}

class LocalExpense extends DataClass implements Insertable<LocalExpense> {
  final String id;
  final String homeId;
  final String title;
  final double amount;
  final String currency;
  final String paidBy;
  final double splitRatio;
  final DateTime expenseDate;
  final String? category;
  final String? paymentMethod;
  final bool isTransfer;
  final DateTime createdAt;
  final String? accountRef;
  const LocalExpense({
    required this.id,
    required this.homeId,
    required this.title,
    required this.amount,
    required this.currency,
    required this.paidBy,
    required this.splitRatio,
    required this.expenseDate,
    this.category,
    this.paymentMethod,
    required this.isTransfer,
    required this.createdAt,
    this.accountRef,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['title'] = Variable<String>(title);
    map['amount'] = Variable<double>(amount);
    map['currency'] = Variable<String>(currency);
    map['paid_by'] = Variable<String>(paidBy);
    map['split_ratio'] = Variable<double>(splitRatio);
    map['expense_date'] = Variable<DateTime>(expenseDate);
    if (!nullToAbsent || category != null) {
      map['category'] = Variable<String>(category);
    }
    if (!nullToAbsent || paymentMethod != null) {
      map['payment_method'] = Variable<String>(paymentMethod);
    }
    map['is_transfer'] = Variable<bool>(isTransfer);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || accountRef != null) {
      map['account_ref'] = Variable<String>(accountRef);
    }
    return map;
  }

  LocalExpensesCompanion toCompanion(bool nullToAbsent) {
    return LocalExpensesCompanion(
      id: Value(id),
      homeId: Value(homeId),
      title: Value(title),
      amount: Value(amount),
      currency: Value(currency),
      paidBy: Value(paidBy),
      splitRatio: Value(splitRatio),
      expenseDate: Value(expenseDate),
      category: category == null && nullToAbsent
          ? const Value.absent()
          : Value(category),
      paymentMethod: paymentMethod == null && nullToAbsent
          ? const Value.absent()
          : Value(paymentMethod),
      isTransfer: Value(isTransfer),
      createdAt: Value(createdAt),
      accountRef: accountRef == null && nullToAbsent
          ? const Value.absent()
          : Value(accountRef),
    );
  }

  factory LocalExpense.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalExpense(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      title: serializer.fromJson<String>(json['title']),
      amount: serializer.fromJson<double>(json['amount']),
      currency: serializer.fromJson<String>(json['currency']),
      paidBy: serializer.fromJson<String>(json['paidBy']),
      splitRatio: serializer.fromJson<double>(json['splitRatio']),
      expenseDate: serializer.fromJson<DateTime>(json['expenseDate']),
      category: serializer.fromJson<String?>(json['category']),
      paymentMethod: serializer.fromJson<String?>(json['paymentMethod']),
      isTransfer: serializer.fromJson<bool>(json['isTransfer']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      accountRef: serializer.fromJson<String?>(json['accountRef']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'title': serializer.toJson<String>(title),
      'amount': serializer.toJson<double>(amount),
      'currency': serializer.toJson<String>(currency),
      'paidBy': serializer.toJson<String>(paidBy),
      'splitRatio': serializer.toJson<double>(splitRatio),
      'expenseDate': serializer.toJson<DateTime>(expenseDate),
      'category': serializer.toJson<String?>(category),
      'paymentMethod': serializer.toJson<String?>(paymentMethod),
      'isTransfer': serializer.toJson<bool>(isTransfer),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'accountRef': serializer.toJson<String?>(accountRef),
    };
  }

  LocalExpense copyWith({
    String? id,
    String? homeId,
    String? title,
    double? amount,
    String? currency,
    String? paidBy,
    double? splitRatio,
    DateTime? expenseDate,
    Value<String?> category = const Value.absent(),
    Value<String?> paymentMethod = const Value.absent(),
    bool? isTransfer,
    DateTime? createdAt,
    Value<String?> accountRef = const Value.absent(),
  }) => LocalExpense(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    title: title ?? this.title,
    amount: amount ?? this.amount,
    currency: currency ?? this.currency,
    paidBy: paidBy ?? this.paidBy,
    splitRatio: splitRatio ?? this.splitRatio,
    expenseDate: expenseDate ?? this.expenseDate,
    category: category.present ? category.value : this.category,
    paymentMethod: paymentMethod.present
        ? paymentMethod.value
        : this.paymentMethod,
    isTransfer: isTransfer ?? this.isTransfer,
    createdAt: createdAt ?? this.createdAt,
    accountRef: accountRef.present ? accountRef.value : this.accountRef,
  );
  LocalExpense copyWithCompanion(LocalExpensesCompanion data) {
    return LocalExpense(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      title: data.title.present ? data.title.value : this.title,
      amount: data.amount.present ? data.amount.value : this.amount,
      currency: data.currency.present ? data.currency.value : this.currency,
      paidBy: data.paidBy.present ? data.paidBy.value : this.paidBy,
      splitRatio: data.splitRatio.present
          ? data.splitRatio.value
          : this.splitRatio,
      expenseDate: data.expenseDate.present
          ? data.expenseDate.value
          : this.expenseDate,
      category: data.category.present ? data.category.value : this.category,
      paymentMethod: data.paymentMethod.present
          ? data.paymentMethod.value
          : this.paymentMethod,
      isTransfer: data.isTransfer.present
          ? data.isTransfer.value
          : this.isTransfer,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      accountRef: data.accountRef.present
          ? data.accountRef.value
          : this.accountRef,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalExpense(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('title: $title, ')
          ..write('amount: $amount, ')
          ..write('currency: $currency, ')
          ..write('paidBy: $paidBy, ')
          ..write('splitRatio: $splitRatio, ')
          ..write('expenseDate: $expenseDate, ')
          ..write('category: $category, ')
          ..write('paymentMethod: $paymentMethod, ')
          ..write('isTransfer: $isTransfer, ')
          ..write('createdAt: $createdAt, ')
          ..write('accountRef: $accountRef')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    title,
    amount,
    currency,
    paidBy,
    splitRatio,
    expenseDate,
    category,
    paymentMethod,
    isTransfer,
    createdAt,
    accountRef,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalExpense &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.title == this.title &&
          other.amount == this.amount &&
          other.currency == this.currency &&
          other.paidBy == this.paidBy &&
          other.splitRatio == this.splitRatio &&
          other.expenseDate == this.expenseDate &&
          other.category == this.category &&
          other.paymentMethod == this.paymentMethod &&
          other.isTransfer == this.isTransfer &&
          other.createdAt == this.createdAt &&
          other.accountRef == this.accountRef);
}

class LocalExpensesCompanion extends UpdateCompanion<LocalExpense> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> title;
  final Value<double> amount;
  final Value<String> currency;
  final Value<String> paidBy;
  final Value<double> splitRatio;
  final Value<DateTime> expenseDate;
  final Value<String?> category;
  final Value<String?> paymentMethod;
  final Value<bool> isTransfer;
  final Value<DateTime> createdAt;
  final Value<String?> accountRef;
  final Value<int> rowid;
  const LocalExpensesCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.title = const Value.absent(),
    this.amount = const Value.absent(),
    this.currency = const Value.absent(),
    this.paidBy = const Value.absent(),
    this.splitRatio = const Value.absent(),
    this.expenseDate = const Value.absent(),
    this.category = const Value.absent(),
    this.paymentMethod = const Value.absent(),
    this.isTransfer = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.accountRef = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalExpensesCompanion.insert({
    required String id,
    required String homeId,
    required String title,
    required double amount,
    this.currency = const Value.absent(),
    required String paidBy,
    this.splitRatio = const Value.absent(),
    required DateTime expenseDate,
    this.category = const Value.absent(),
    this.paymentMethod = const Value.absent(),
    this.isTransfer = const Value.absent(),
    required DateTime createdAt,
    this.accountRef = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       title = Value(title),
       amount = Value(amount),
       paidBy = Value(paidBy),
       expenseDate = Value(expenseDate),
       createdAt = Value(createdAt);
  static Insertable<LocalExpense> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? title,
    Expression<double>? amount,
    Expression<String>? currency,
    Expression<String>? paidBy,
    Expression<double>? splitRatio,
    Expression<DateTime>? expenseDate,
    Expression<String>? category,
    Expression<String>? paymentMethod,
    Expression<bool>? isTransfer,
    Expression<DateTime>? createdAt,
    Expression<String>? accountRef,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (title != null) 'title': title,
      if (amount != null) 'amount': amount,
      if (currency != null) 'currency': currency,
      if (paidBy != null) 'paid_by': paidBy,
      if (splitRatio != null) 'split_ratio': splitRatio,
      if (expenseDate != null) 'expense_date': expenseDate,
      if (category != null) 'category': category,
      if (paymentMethod != null) 'payment_method': paymentMethod,
      if (isTransfer != null) 'is_transfer': isTransfer,
      if (createdAt != null) 'created_at': createdAt,
      if (accountRef != null) 'account_ref': accountRef,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalExpensesCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? title,
    Value<double>? amount,
    Value<String>? currency,
    Value<String>? paidBy,
    Value<double>? splitRatio,
    Value<DateTime>? expenseDate,
    Value<String?>? category,
    Value<String?>? paymentMethod,
    Value<bool>? isTransfer,
    Value<DateTime>? createdAt,
    Value<String?>? accountRef,
    Value<int>? rowid,
  }) {
    return LocalExpensesCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      paidBy: paidBy ?? this.paidBy,
      splitRatio: splitRatio ?? this.splitRatio,
      expenseDate: expenseDate ?? this.expenseDate,
      category: category ?? this.category,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      isTransfer: isTransfer ?? this.isTransfer,
      createdAt: createdAt ?? this.createdAt,
      accountRef: accountRef ?? this.accountRef,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (amount.present) {
      map['amount'] = Variable<double>(amount.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (paidBy.present) {
      map['paid_by'] = Variable<String>(paidBy.value);
    }
    if (splitRatio.present) {
      map['split_ratio'] = Variable<double>(splitRatio.value);
    }
    if (expenseDate.present) {
      map['expense_date'] = Variable<DateTime>(expenseDate.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (paymentMethod.present) {
      map['payment_method'] = Variable<String>(paymentMethod.value);
    }
    if (isTransfer.present) {
      map['is_transfer'] = Variable<bool>(isTransfer.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (accountRef.present) {
      map['account_ref'] = Variable<String>(accountRef.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalExpensesCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('title: $title, ')
          ..write('amount: $amount, ')
          ..write('currency: $currency, ')
          ..write('paidBy: $paidBy, ')
          ..write('splitRatio: $splitRatio, ')
          ..write('expenseDate: $expenseDate, ')
          ..write('category: $category, ')
          ..write('paymentMethod: $paymentMethod, ')
          ..write('isTransfer: $isTransfer, ')
          ..write('createdAt: $createdAt, ')
          ..write('accountRef: $accountRef, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalHabitsTable extends LocalHabits
    with TableInfo<$LocalHabitsTable, LocalHabit> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalHabitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cadenceMeta = const VerificationMeta(
    'cadence',
  );
  @override
  late final GeneratedColumn<String> cadence = GeneratedColumn<String>(
    'cadence',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('daily'),
  );
  static const VerificationMeta _targetDaysPerWeekMeta = const VerificationMeta(
    'targetDaysPerWeek',
  );
  @override
  late final GeneratedColumn<int> targetDaysPerWeek = GeneratedColumn<int>(
    'target_days_per_week',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(7),
  );
  static const VerificationMeta _isArchivedMeta = const VerificationMeta(
    'isArchived',
  );
  @override
  late final GeneratedColumn<bool> isArchived = GeneratedColumn<bool>(
    'is_archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    name,
    cadence,
    targetDaysPerWeek,
    isArchived,
    createdAt,
    createdBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_habits';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalHabit> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('cadence')) {
      context.handle(
        _cadenceMeta,
        cadence.isAcceptableOrUnknown(data['cadence']!, _cadenceMeta),
      );
    }
    if (data.containsKey('target_days_per_week')) {
      context.handle(
        _targetDaysPerWeekMeta,
        targetDaysPerWeek.isAcceptableOrUnknown(
          data['target_days_per_week']!,
          _targetDaysPerWeekMeta,
        ),
      );
    }
    if (data.containsKey('is_archived')) {
      context.handle(
        _isArchivedMeta,
        isArchived.isAcceptableOrUnknown(data['is_archived']!, _isArchivedMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalHabit map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalHabit(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      cadence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cadence'],
      )!,
      targetDaysPerWeek: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}target_days_per_week'],
      )!,
      isArchived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_archived'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
    );
  }

  @override
  $LocalHabitsTable createAlias(String alias) {
    return $LocalHabitsTable(attachedDatabase, alias);
  }
}

class LocalHabit extends DataClass implements Insertable<LocalHabit> {
  final String id;
  final String homeId;
  final String name;
  final String cadence;
  final int targetDaysPerWeek;
  final bool isArchived;
  final DateTime createdAt;
  final String createdBy;
  const LocalHabit({
    required this.id,
    required this.homeId,
    required this.name,
    required this.cadence,
    required this.targetDaysPerWeek,
    required this.isArchived,
    required this.createdAt,
    required this.createdBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['name'] = Variable<String>(name);
    map['cadence'] = Variable<String>(cadence);
    map['target_days_per_week'] = Variable<int>(targetDaysPerWeek);
    map['is_archived'] = Variable<bool>(isArchived);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    return map;
  }

  LocalHabitsCompanion toCompanion(bool nullToAbsent) {
    return LocalHabitsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      name: Value(name),
      cadence: Value(cadence),
      targetDaysPerWeek: Value(targetDaysPerWeek),
      isArchived: Value(isArchived),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
    );
  }

  factory LocalHabit.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalHabit(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      name: serializer.fromJson<String>(json['name']),
      cadence: serializer.fromJson<String>(json['cadence']),
      targetDaysPerWeek: serializer.fromJson<int>(json['targetDaysPerWeek']),
      isArchived: serializer.fromJson<bool>(json['isArchived']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'name': serializer.toJson<String>(name),
      'cadence': serializer.toJson<String>(cadence),
      'targetDaysPerWeek': serializer.toJson<int>(targetDaysPerWeek),
      'isArchived': serializer.toJson<bool>(isArchived),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
    };
  }

  LocalHabit copyWith({
    String? id,
    String? homeId,
    String? name,
    String? cadence,
    int? targetDaysPerWeek,
    bool? isArchived,
    DateTime? createdAt,
    String? createdBy,
  }) => LocalHabit(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    name: name ?? this.name,
    cadence: cadence ?? this.cadence,
    targetDaysPerWeek: targetDaysPerWeek ?? this.targetDaysPerWeek,
    isArchived: isArchived ?? this.isArchived,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
  );
  LocalHabit copyWithCompanion(LocalHabitsCompanion data) {
    return LocalHabit(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      name: data.name.present ? data.name.value : this.name,
      cadence: data.cadence.present ? data.cadence.value : this.cadence,
      targetDaysPerWeek: data.targetDaysPerWeek.present
          ? data.targetDaysPerWeek.value
          : this.targetDaysPerWeek,
      isArchived: data.isArchived.present
          ? data.isArchived.value
          : this.isArchived,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalHabit(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('cadence: $cadence, ')
          ..write('targetDaysPerWeek: $targetDaysPerWeek, ')
          ..write('isArchived: $isArchived, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    name,
    cadence,
    targetDaysPerWeek,
    isArchived,
    createdAt,
    createdBy,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalHabit &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.name == this.name &&
          other.cadence == this.cadence &&
          other.targetDaysPerWeek == this.targetDaysPerWeek &&
          other.isArchived == this.isArchived &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy);
}

class LocalHabitsCompanion extends UpdateCompanion<LocalHabit> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> name;
  final Value<String> cadence;
  final Value<int> targetDaysPerWeek;
  final Value<bool> isArchived;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<int> rowid;
  const LocalHabitsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.name = const Value.absent(),
    this.cadence = const Value.absent(),
    this.targetDaysPerWeek = const Value.absent(),
    this.isArchived = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalHabitsCompanion.insert({
    required String id,
    required String homeId,
    required String name,
    this.cadence = const Value.absent(),
    this.targetDaysPerWeek = const Value.absent(),
    this.isArchived = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       name = Value(name),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalHabit> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? name,
    Expression<String>? cadence,
    Expression<int>? targetDaysPerWeek,
    Expression<bool>? isArchived,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (name != null) 'name': name,
      if (cadence != null) 'cadence': cadence,
      if (targetDaysPerWeek != null) 'target_days_per_week': targetDaysPerWeek,
      if (isArchived != null) 'is_archived': isArchived,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalHabitsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? name,
    Value<String>? cadence,
    Value<int>? targetDaysPerWeek,
    Value<bool>? isArchived,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<int>? rowid,
  }) {
    return LocalHabitsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      name: name ?? this.name,
      cadence: cadence ?? this.cadence,
      targetDaysPerWeek: targetDaysPerWeek ?? this.targetDaysPerWeek,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (cadence.present) {
      map['cadence'] = Variable<String>(cadence.value);
    }
    if (targetDaysPerWeek.present) {
      map['target_days_per_week'] = Variable<int>(targetDaysPerWeek.value);
    }
    if (isArchived.present) {
      map['is_archived'] = Variable<bool>(isArchived.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalHabitsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('cadence: $cadence, ')
          ..write('targetDaysPerWeek: $targetDaysPerWeek, ')
          ..write('isArchived: $isArchived, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalHabitCheckinsTable extends LocalHabitCheckins
    with TableInfo<$LocalHabitCheckinsTable, LocalHabitCheckin> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalHabitCheckinsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _habitIdMeta = const VerificationMeta(
    'habitId',
  );
  @override
  late final GeneratedColumn<String> habitId = GeneratedColumn<String>(
    'habit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _checkinDateMeta = const VerificationMeta(
    'checkinDate',
  );
  @override
  late final GeneratedColumn<String> checkinDate = GeneratedColumn<String>(
    'checkin_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _memberIdMeta = const VerificationMeta(
    'memberId',
  );
  @override
  late final GeneratedColumn<String> memberId = GeneratedColumn<String>(
    'member_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    habitId,
    checkinDate,
    memberId,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_habit_checkins';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalHabitCheckin> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('habit_id')) {
      context.handle(
        _habitIdMeta,
        habitId.isAcceptableOrUnknown(data['habit_id']!, _habitIdMeta),
      );
    } else if (isInserting) {
      context.missing(_habitIdMeta);
    }
    if (data.containsKey('checkin_date')) {
      context.handle(
        _checkinDateMeta,
        checkinDate.isAcceptableOrUnknown(
          data['checkin_date']!,
          _checkinDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_checkinDateMeta);
    }
    if (data.containsKey('member_id')) {
      context.handle(
        _memberIdMeta,
        memberId.isAcceptableOrUnknown(data['member_id']!, _memberIdMeta),
      );
    } else if (isInserting) {
      context.missing(_memberIdMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalHabitCheckin map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalHabitCheckin(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      habitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}habit_id'],
      )!,
      checkinDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}checkin_date'],
      )!,
      memberId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}member_id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $LocalHabitCheckinsTable createAlias(String alias) {
    return $LocalHabitCheckinsTable(attachedDatabase, alias);
  }
}

class LocalHabitCheckin extends DataClass
    implements Insertable<LocalHabitCheckin> {
  final String id;
  final String homeId;
  final String habitId;
  final String checkinDate;
  final String memberId;
  final DateTime createdAt;
  const LocalHabitCheckin({
    required this.id,
    required this.homeId,
    required this.habitId,
    required this.checkinDate,
    required this.memberId,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['habit_id'] = Variable<String>(habitId);
    map['checkin_date'] = Variable<String>(checkinDate);
    map['member_id'] = Variable<String>(memberId);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  LocalHabitCheckinsCompanion toCompanion(bool nullToAbsent) {
    return LocalHabitCheckinsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      habitId: Value(habitId),
      checkinDate: Value(checkinDate),
      memberId: Value(memberId),
      createdAt: Value(createdAt),
    );
  }

  factory LocalHabitCheckin.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalHabitCheckin(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      habitId: serializer.fromJson<String>(json['habitId']),
      checkinDate: serializer.fromJson<String>(json['checkinDate']),
      memberId: serializer.fromJson<String>(json['memberId']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'habitId': serializer.toJson<String>(habitId),
      'checkinDate': serializer.toJson<String>(checkinDate),
      'memberId': serializer.toJson<String>(memberId),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  LocalHabitCheckin copyWith({
    String? id,
    String? homeId,
    String? habitId,
    String? checkinDate,
    String? memberId,
    DateTime? createdAt,
  }) => LocalHabitCheckin(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    habitId: habitId ?? this.habitId,
    checkinDate: checkinDate ?? this.checkinDate,
    memberId: memberId ?? this.memberId,
    createdAt: createdAt ?? this.createdAt,
  );
  LocalHabitCheckin copyWithCompanion(LocalHabitCheckinsCompanion data) {
    return LocalHabitCheckin(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      habitId: data.habitId.present ? data.habitId.value : this.habitId,
      checkinDate: data.checkinDate.present
          ? data.checkinDate.value
          : this.checkinDate,
      memberId: data.memberId.present ? data.memberId.value : this.memberId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalHabitCheckin(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('habitId: $habitId, ')
          ..write('checkinDate: $checkinDate, ')
          ..write('memberId: $memberId, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, homeId, habitId, checkinDate, memberId, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalHabitCheckin &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.habitId == this.habitId &&
          other.checkinDate == this.checkinDate &&
          other.memberId == this.memberId &&
          other.createdAt == this.createdAt);
}

class LocalHabitCheckinsCompanion extends UpdateCompanion<LocalHabitCheckin> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> habitId;
  final Value<String> checkinDate;
  final Value<String> memberId;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const LocalHabitCheckinsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.habitId = const Value.absent(),
    this.checkinDate = const Value.absent(),
    this.memberId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalHabitCheckinsCompanion.insert({
    required String id,
    required String homeId,
    required String habitId,
    required String checkinDate,
    required String memberId,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       habitId = Value(habitId),
       checkinDate = Value(checkinDate),
       memberId = Value(memberId),
       createdAt = Value(createdAt);
  static Insertable<LocalHabitCheckin> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? habitId,
    Expression<String>? checkinDate,
    Expression<String>? memberId,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (habitId != null) 'habit_id': habitId,
      if (checkinDate != null) 'checkin_date': checkinDate,
      if (memberId != null) 'member_id': memberId,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalHabitCheckinsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? habitId,
    Value<String>? checkinDate,
    Value<String>? memberId,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return LocalHabitCheckinsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      habitId: habitId ?? this.habitId,
      checkinDate: checkinDate ?? this.checkinDate,
      memberId: memberId ?? this.memberId,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (habitId.present) {
      map['habit_id'] = Variable<String>(habitId.value);
    }
    if (checkinDate.present) {
      map['checkin_date'] = Variable<String>(checkinDate.value);
    }
    if (memberId.present) {
      map['member_id'] = Variable<String>(memberId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalHabitCheckinsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('habitId: $habitId, ')
          ..write('checkinDate: $checkinDate, ')
          ..write('memberId: $memberId, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalCalendarEventsTable extends LocalCalendarEvents
    with TableInfo<$LocalCalendarEventsTable, LocalCalendarEvent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalCalendarEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _startTimeMeta = const VerificationMeta(
    'startTime',
  );
  @override
  late final GeneratedColumn<DateTime> startTime = GeneratedColumn<DateTime>(
    'start_time',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endTimeMeta = const VerificationMeta(
    'endTime',
  );
  @override
  late final GeneratedColumn<DateTime> endTime = GeneratedColumn<DateTime>(
    'end_time',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isAllDayMeta = const VerificationMeta(
    'isAllDay',
  );
  @override
  late final GeneratedColumn<bool> isAllDay = GeneratedColumn<bool>(
    'is_all_day',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_all_day" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _locationMeta = const VerificationMeta(
    'location',
  );
  @override
  late final GeneratedColumn<String> location = GeneratedColumn<String>(
    'location',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recurrenceMeta = const VerificationMeta(
    'recurrence',
  );
  @override
  late final GeneratedColumn<String> recurrence = GeneratedColumn<String>(
    'recurrence',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ownerMeta = const VerificationMeta('owner');
  @override
  late final GeneratedColumn<String> owner = GeneratedColumn<String>(
    'owner',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('both'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    title,
    description,
    startTime,
    endTime,
    isAllDay,
    location,
    createdAt,
    createdBy,
    recurrence,
    owner,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_calendar_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalCalendarEvent> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('start_time')) {
      context.handle(
        _startTimeMeta,
        startTime.isAcceptableOrUnknown(data['start_time']!, _startTimeMeta),
      );
    } else if (isInserting) {
      context.missing(_startTimeMeta);
    }
    if (data.containsKey('end_time')) {
      context.handle(
        _endTimeMeta,
        endTime.isAcceptableOrUnknown(data['end_time']!, _endTimeMeta),
      );
    } else if (isInserting) {
      context.missing(_endTimeMeta);
    }
    if (data.containsKey('is_all_day')) {
      context.handle(
        _isAllDayMeta,
        isAllDay.isAcceptableOrUnknown(data['is_all_day']!, _isAllDayMeta),
      );
    }
    if (data.containsKey('location')) {
      context.handle(
        _locationMeta,
        location.isAcceptableOrUnknown(data['location']!, _locationMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('recurrence')) {
      context.handle(
        _recurrenceMeta,
        recurrence.isAcceptableOrUnknown(data['recurrence']!, _recurrenceMeta),
      );
    }
    if (data.containsKey('owner')) {
      context.handle(
        _ownerMeta,
        owner.isAcceptableOrUnknown(data['owner']!, _ownerMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalCalendarEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalCalendarEvent(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      startTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}start_time'],
      )!,
      endTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}end_time'],
      )!,
      isAllDay: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_all_day'],
      )!,
      location: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      recurrence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recurrence'],
      ),
      owner: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner'],
      ),
    );
  }

  @override
  $LocalCalendarEventsTable createAlias(String alias) {
    return $LocalCalendarEventsTable(attachedDatabase, alias);
  }
}

class LocalCalendarEvent extends DataClass
    implements Insertable<LocalCalendarEvent> {
  final String id;
  final String homeId;
  final String title;
  final String? description;
  final DateTime startTime;
  final DateTime endTime;
  final bool isAllDay;
  final String? location;
  final DateTime createdAt;
  final String createdBy;
  final String? recurrence;
  final String? owner;
  const LocalCalendarEvent({
    required this.id,
    required this.homeId,
    required this.title,
    this.description,
    required this.startTime,
    required this.endTime,
    required this.isAllDay,
    this.location,
    required this.createdAt,
    required this.createdBy,
    this.recurrence,
    this.owner,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['start_time'] = Variable<DateTime>(startTime);
    map['end_time'] = Variable<DateTime>(endTime);
    map['is_all_day'] = Variable<bool>(isAllDay);
    if (!nullToAbsent || location != null) {
      map['location'] = Variable<String>(location);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    if (!nullToAbsent || recurrence != null) {
      map['recurrence'] = Variable<String>(recurrence);
    }
    if (!nullToAbsent || owner != null) {
      map['owner'] = Variable<String>(owner);
    }
    return map;
  }

  LocalCalendarEventsCompanion toCompanion(bool nullToAbsent) {
    return LocalCalendarEventsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      title: Value(title),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      startTime: Value(startTime),
      endTime: Value(endTime),
      isAllDay: Value(isAllDay),
      location: location == null && nullToAbsent
          ? const Value.absent()
          : Value(location),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
      recurrence: recurrence == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrence),
      owner: owner == null && nullToAbsent
          ? const Value.absent()
          : Value(owner),
    );
  }

  factory LocalCalendarEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalCalendarEvent(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      title: serializer.fromJson<String>(json['title']),
      description: serializer.fromJson<String?>(json['description']),
      startTime: serializer.fromJson<DateTime>(json['startTime']),
      endTime: serializer.fromJson<DateTime>(json['endTime']),
      isAllDay: serializer.fromJson<bool>(json['isAllDay']),
      location: serializer.fromJson<String?>(json['location']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      recurrence: serializer.fromJson<String?>(json['recurrence']),
      owner: serializer.fromJson<String?>(json['owner']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'title': serializer.toJson<String>(title),
      'description': serializer.toJson<String?>(description),
      'startTime': serializer.toJson<DateTime>(startTime),
      'endTime': serializer.toJson<DateTime>(endTime),
      'isAllDay': serializer.toJson<bool>(isAllDay),
      'location': serializer.toJson<String?>(location),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
      'recurrence': serializer.toJson<String?>(recurrence),
      'owner': serializer.toJson<String?>(owner),
    };
  }

  LocalCalendarEvent copyWith({
    String? id,
    String? homeId,
    String? title,
    Value<String?> description = const Value.absent(),
    DateTime? startTime,
    DateTime? endTime,
    bool? isAllDay,
    Value<String?> location = const Value.absent(),
    DateTime? createdAt,
    String? createdBy,
    Value<String?> recurrence = const Value.absent(),
    Value<String?> owner = const Value.absent(),
  }) => LocalCalendarEvent(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    title: title ?? this.title,
    description: description.present ? description.value : this.description,
    startTime: startTime ?? this.startTime,
    endTime: endTime ?? this.endTime,
    isAllDay: isAllDay ?? this.isAllDay,
    location: location.present ? location.value : this.location,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
    recurrence: recurrence.present ? recurrence.value : this.recurrence,
    owner: owner.present ? owner.value : this.owner,
  );
  LocalCalendarEvent copyWithCompanion(LocalCalendarEventsCompanion data) {
    return LocalCalendarEvent(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      title: data.title.present ? data.title.value : this.title,
      description: data.description.present
          ? data.description.value
          : this.description,
      startTime: data.startTime.present ? data.startTime.value : this.startTime,
      endTime: data.endTime.present ? data.endTime.value : this.endTime,
      isAllDay: data.isAllDay.present ? data.isAllDay.value : this.isAllDay,
      location: data.location.present ? data.location.value : this.location,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      recurrence: data.recurrence.present
          ? data.recurrence.value
          : this.recurrence,
      owner: data.owner.present ? data.owner.value : this.owner,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalCalendarEvent(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('isAllDay: $isAllDay, ')
          ..write('location: $location, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('recurrence: $recurrence, ')
          ..write('owner: $owner')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    title,
    description,
    startTime,
    endTime,
    isAllDay,
    location,
    createdAt,
    createdBy,
    recurrence,
    owner,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalCalendarEvent &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.title == this.title &&
          other.description == this.description &&
          other.startTime == this.startTime &&
          other.endTime == this.endTime &&
          other.isAllDay == this.isAllDay &&
          other.location == this.location &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy &&
          other.recurrence == this.recurrence &&
          other.owner == this.owner);
}

class LocalCalendarEventsCompanion extends UpdateCompanion<LocalCalendarEvent> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> title;
  final Value<String?> description;
  final Value<DateTime> startTime;
  final Value<DateTime> endTime;
  final Value<bool> isAllDay;
  final Value<String?> location;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<String?> recurrence;
  final Value<String?> owner;
  final Value<int> rowid;
  const LocalCalendarEventsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.title = const Value.absent(),
    this.description = const Value.absent(),
    this.startTime = const Value.absent(),
    this.endTime = const Value.absent(),
    this.isAllDay = const Value.absent(),
    this.location = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.recurrence = const Value.absent(),
    this.owner = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalCalendarEventsCompanion.insert({
    required String id,
    required String homeId,
    required String title,
    this.description = const Value.absent(),
    required DateTime startTime,
    required DateTime endTime,
    this.isAllDay = const Value.absent(),
    this.location = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    this.recurrence = const Value.absent(),
    this.owner = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       title = Value(title),
       startTime = Value(startTime),
       endTime = Value(endTime),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalCalendarEvent> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? title,
    Expression<String>? description,
    Expression<DateTime>? startTime,
    Expression<DateTime>? endTime,
    Expression<bool>? isAllDay,
    Expression<String>? location,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<String>? recurrence,
    Expression<String>? owner,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (startTime != null) 'start_time': startTime,
      if (endTime != null) 'end_time': endTime,
      if (isAllDay != null) 'is_all_day': isAllDay,
      if (location != null) 'location': location,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (recurrence != null) 'recurrence': recurrence,
      if (owner != null) 'owner': owner,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalCalendarEventsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? title,
    Value<String?>? description,
    Value<DateTime>? startTime,
    Value<DateTime>? endTime,
    Value<bool>? isAllDay,
    Value<String?>? location,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<String?>? recurrence,
    Value<String?>? owner,
    Value<int>? rowid,
  }) {
    return LocalCalendarEventsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      title: title ?? this.title,
      description: description ?? this.description,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      isAllDay: isAllDay ?? this.isAllDay,
      location: location ?? this.location,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      recurrence: recurrence ?? this.recurrence,
      owner: owner ?? this.owner,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (startTime.present) {
      map['start_time'] = Variable<DateTime>(startTime.value);
    }
    if (endTime.present) {
      map['end_time'] = Variable<DateTime>(endTime.value);
    }
    if (isAllDay.present) {
      map['is_all_day'] = Variable<bool>(isAllDay.value);
    }
    if (location.present) {
      map['location'] = Variable<String>(location.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (recurrence.present) {
      map['recurrence'] = Variable<String>(recurrence.value);
    }
    if (owner.present) {
      map['owner'] = Variable<String>(owner.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalCalendarEventsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('isAllDay: $isAllDay, ')
          ..write('location: $location, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('recurrence: $recurrence, ')
          ..write('owner: $owner, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalOutboxEventsTable extends LocalOutboxEvents
    with TableInfo<$LocalOutboxEventsTable, LocalOutboxEvent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalOutboxEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _actorIdMeta = const VerificationMeta(
    'actorId',
  );
  @override
  late final GeneratedColumn<String> actorId = GeneratedColumn<String>(
    'actor_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _eventTypeMeta = const VerificationMeta(
    'eventType',
  );
  @override
  late final GeneratedColumn<String> eventType = GeneratedColumn<String>(
    'event_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _encryptedPayloadMeta = const VerificationMeta(
    'encryptedPayload',
  );
  @override
  late final GeneratedColumn<String> encryptedPayload = GeneratedColumn<String>(
    'encrypted_payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncStatusMeta = const VerificationMeta(
    'syncStatus',
  );
  @override
  late final GeneratedColumn<String> syncStatus = GeneratedColumn<String>(
    'sync_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('savedLocally'),
  );
  static const VerificationMeta _retryCountMeta = const VerificationMeta(
    'retryCount',
  );
  @override
  late final GeneratedColumn<int> retryCount = GeneratedColumn<int>(
    'retry_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastAttemptAtMeta = const VerificationMeta(
    'lastAttemptAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastAttemptAt =
      GeneratedColumn<DateTime>(
        'last_attempt_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    actorId,
    eventType,
    payloadJson,
    encryptedPayload,
    createdAt,
    syncStatus,
    retryCount,
    lastAttemptAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_outbox_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalOutboxEvent> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('actor_id')) {
      context.handle(
        _actorIdMeta,
        actorId.isAcceptableOrUnknown(data['actor_id']!, _actorIdMeta),
      );
    } else if (isInserting) {
      context.missing(_actorIdMeta);
    }
    if (data.containsKey('event_type')) {
      context.handle(
        _eventTypeMeta,
        eventType.isAcceptableOrUnknown(data['event_type']!, _eventTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_eventTypeMeta);
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('encrypted_payload')) {
      context.handle(
        _encryptedPayloadMeta,
        encryptedPayload.isAcceptableOrUnknown(
          data['encrypted_payload']!,
          _encryptedPayloadMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_encryptedPayloadMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('sync_status')) {
      context.handle(
        _syncStatusMeta,
        syncStatus.isAcceptableOrUnknown(data['sync_status']!, _syncStatusMeta),
      );
    }
    if (data.containsKey('retry_count')) {
      context.handle(
        _retryCountMeta,
        retryCount.isAcceptableOrUnknown(data['retry_count']!, _retryCountMeta),
      );
    }
    if (data.containsKey('last_attempt_at')) {
      context.handle(
        _lastAttemptAtMeta,
        lastAttemptAt.isAcceptableOrUnknown(
          data['last_attempt_at']!,
          _lastAttemptAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalOutboxEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalOutboxEvent(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      actorId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}actor_id'],
      )!,
      eventType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}event_type'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      encryptedPayload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}encrypted_payload'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      syncStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_status'],
      )!,
      retryCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}retry_count'],
      )!,
      lastAttemptAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_attempt_at'],
      ),
    );
  }

  @override
  $LocalOutboxEventsTable createAlias(String alias) {
    return $LocalOutboxEventsTable(attachedDatabase, alias);
  }
}

class LocalOutboxEvent extends DataClass
    implements Insertable<LocalOutboxEvent> {
  final String id;
  final String homeId;
  final String actorId;
  final String eventType;
  final String payloadJson;
  final String encryptedPayload;
  final DateTime createdAt;
  final String syncStatus;
  final int retryCount;
  final DateTime? lastAttemptAt;
  const LocalOutboxEvent({
    required this.id,
    required this.homeId,
    required this.actorId,
    required this.eventType,
    required this.payloadJson,
    required this.encryptedPayload,
    required this.createdAt,
    required this.syncStatus,
    required this.retryCount,
    this.lastAttemptAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['actor_id'] = Variable<String>(actorId);
    map['event_type'] = Variable<String>(eventType);
    map['payload_json'] = Variable<String>(payloadJson);
    map['encrypted_payload'] = Variable<String>(encryptedPayload);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['sync_status'] = Variable<String>(syncStatus);
    map['retry_count'] = Variable<int>(retryCount);
    if (!nullToAbsent || lastAttemptAt != null) {
      map['last_attempt_at'] = Variable<DateTime>(lastAttemptAt);
    }
    return map;
  }

  LocalOutboxEventsCompanion toCompanion(bool nullToAbsent) {
    return LocalOutboxEventsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      actorId: Value(actorId),
      eventType: Value(eventType),
      payloadJson: Value(payloadJson),
      encryptedPayload: Value(encryptedPayload),
      createdAt: Value(createdAt),
      syncStatus: Value(syncStatus),
      retryCount: Value(retryCount),
      lastAttemptAt: lastAttemptAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastAttemptAt),
    );
  }

  factory LocalOutboxEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalOutboxEvent(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      actorId: serializer.fromJson<String>(json['actorId']),
      eventType: serializer.fromJson<String>(json['eventType']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      encryptedPayload: serializer.fromJson<String>(json['encryptedPayload']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      syncStatus: serializer.fromJson<String>(json['syncStatus']),
      retryCount: serializer.fromJson<int>(json['retryCount']),
      lastAttemptAt: serializer.fromJson<DateTime?>(json['lastAttemptAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'actorId': serializer.toJson<String>(actorId),
      'eventType': serializer.toJson<String>(eventType),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'encryptedPayload': serializer.toJson<String>(encryptedPayload),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'syncStatus': serializer.toJson<String>(syncStatus),
      'retryCount': serializer.toJson<int>(retryCount),
      'lastAttemptAt': serializer.toJson<DateTime?>(lastAttemptAt),
    };
  }

  LocalOutboxEvent copyWith({
    String? id,
    String? homeId,
    String? actorId,
    String? eventType,
    String? payloadJson,
    String? encryptedPayload,
    DateTime? createdAt,
    String? syncStatus,
    int? retryCount,
    Value<DateTime?> lastAttemptAt = const Value.absent(),
  }) => LocalOutboxEvent(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    actorId: actorId ?? this.actorId,
    eventType: eventType ?? this.eventType,
    payloadJson: payloadJson ?? this.payloadJson,
    encryptedPayload: encryptedPayload ?? this.encryptedPayload,
    createdAt: createdAt ?? this.createdAt,
    syncStatus: syncStatus ?? this.syncStatus,
    retryCount: retryCount ?? this.retryCount,
    lastAttemptAt: lastAttemptAt.present
        ? lastAttemptAt.value
        : this.lastAttemptAt,
  );
  LocalOutboxEvent copyWithCompanion(LocalOutboxEventsCompanion data) {
    return LocalOutboxEvent(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      actorId: data.actorId.present ? data.actorId.value : this.actorId,
      eventType: data.eventType.present ? data.eventType.value : this.eventType,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      encryptedPayload: data.encryptedPayload.present
          ? data.encryptedPayload.value
          : this.encryptedPayload,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      syncStatus: data.syncStatus.present
          ? data.syncStatus.value
          : this.syncStatus,
      retryCount: data.retryCount.present
          ? data.retryCount.value
          : this.retryCount,
      lastAttemptAt: data.lastAttemptAt.present
          ? data.lastAttemptAt.value
          : this.lastAttemptAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalOutboxEvent(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('actorId: $actorId, ')
          ..write('eventType: $eventType, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('encryptedPayload: $encryptedPayload, ')
          ..write('createdAt: $createdAt, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('retryCount: $retryCount, ')
          ..write('lastAttemptAt: $lastAttemptAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    actorId,
    eventType,
    payloadJson,
    encryptedPayload,
    createdAt,
    syncStatus,
    retryCount,
    lastAttemptAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalOutboxEvent &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.actorId == this.actorId &&
          other.eventType == this.eventType &&
          other.payloadJson == this.payloadJson &&
          other.encryptedPayload == this.encryptedPayload &&
          other.createdAt == this.createdAt &&
          other.syncStatus == this.syncStatus &&
          other.retryCount == this.retryCount &&
          other.lastAttemptAt == this.lastAttemptAt);
}

class LocalOutboxEventsCompanion extends UpdateCompanion<LocalOutboxEvent> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> actorId;
  final Value<String> eventType;
  final Value<String> payloadJson;
  final Value<String> encryptedPayload;
  final Value<DateTime> createdAt;
  final Value<String> syncStatus;
  final Value<int> retryCount;
  final Value<DateTime?> lastAttemptAt;
  final Value<int> rowid;
  const LocalOutboxEventsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.actorId = const Value.absent(),
    this.eventType = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.encryptedPayload = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.syncStatus = const Value.absent(),
    this.retryCount = const Value.absent(),
    this.lastAttemptAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalOutboxEventsCompanion.insert({
    required String id,
    required String homeId,
    required String actorId,
    required String eventType,
    required String payloadJson,
    required String encryptedPayload,
    required DateTime createdAt,
    this.syncStatus = const Value.absent(),
    this.retryCount = const Value.absent(),
    this.lastAttemptAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       actorId = Value(actorId),
       eventType = Value(eventType),
       payloadJson = Value(payloadJson),
       encryptedPayload = Value(encryptedPayload),
       createdAt = Value(createdAt);
  static Insertable<LocalOutboxEvent> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? actorId,
    Expression<String>? eventType,
    Expression<String>? payloadJson,
    Expression<String>? encryptedPayload,
    Expression<DateTime>? createdAt,
    Expression<String>? syncStatus,
    Expression<int>? retryCount,
    Expression<DateTime>? lastAttemptAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (actorId != null) 'actor_id': actorId,
      if (eventType != null) 'event_type': eventType,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (encryptedPayload != null) 'encrypted_payload': encryptedPayload,
      if (createdAt != null) 'created_at': createdAt,
      if (syncStatus != null) 'sync_status': syncStatus,
      if (retryCount != null) 'retry_count': retryCount,
      if (lastAttemptAt != null) 'last_attempt_at': lastAttemptAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalOutboxEventsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? actorId,
    Value<String>? eventType,
    Value<String>? payloadJson,
    Value<String>? encryptedPayload,
    Value<DateTime>? createdAt,
    Value<String>? syncStatus,
    Value<int>? retryCount,
    Value<DateTime?>? lastAttemptAt,
    Value<int>? rowid,
  }) {
    return LocalOutboxEventsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      actorId: actorId ?? this.actorId,
      eventType: eventType ?? this.eventType,
      payloadJson: payloadJson ?? this.payloadJson,
      encryptedPayload: encryptedPayload ?? this.encryptedPayload,
      createdAt: createdAt ?? this.createdAt,
      syncStatus: syncStatus ?? this.syncStatus,
      retryCount: retryCount ?? this.retryCount,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (actorId.present) {
      map['actor_id'] = Variable<String>(actorId.value);
    }
    if (eventType.present) {
      map['event_type'] = Variable<String>(eventType.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (encryptedPayload.present) {
      map['encrypted_payload'] = Variable<String>(encryptedPayload.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (syncStatus.present) {
      map['sync_status'] = Variable<String>(syncStatus.value);
    }
    if (retryCount.present) {
      map['retry_count'] = Variable<int>(retryCount.value);
    }
    if (lastAttemptAt.present) {
      map['last_attempt_at'] = Variable<DateTime>(lastAttemptAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalOutboxEventsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('actorId: $actorId, ')
          ..write('eventType: $eventType, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('encryptedPayload: $encryptedPayload, ')
          ..write('createdAt: $createdAt, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('retryCount: $retryCount, ')
          ..write('lastAttemptAt: $lastAttemptAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalActivityEventsTable extends LocalActivityEvents
    with TableInfo<$LocalActivityEventsTable, LocalActivityEvent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalActivityEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _actorIdMeta = const VerificationMeta(
    'actorId',
  );
  @override
  late final GeneratedColumn<String> actorId = GeneratedColumn<String>(
    'actor_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _eventTypeMeta = const VerificationMeta(
    'eventType',
  );
  @override
  late final GeneratedColumn<String> eventType = GeneratedColumn<String>(
    'event_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncStatusMeta = const VerificationMeta(
    'syncStatus',
  );
  @override
  late final GeneratedColumn<String> syncStatus = GeneratedColumn<String>(
    'sync_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('savedLocally'),
  );
  static const VerificationMeta _isPrivateMeta = const VerificationMeta(
    'isPrivate',
  );
  @override
  late final GeneratedColumn<bool> isPrivate = GeneratedColumn<bool>(
    'is_private',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_private" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    actorId,
    eventType,
    payloadJson,
    createdAt,
    syncStatus,
    isPrivate,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_activity_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalActivityEvent> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('actor_id')) {
      context.handle(
        _actorIdMeta,
        actorId.isAcceptableOrUnknown(data['actor_id']!, _actorIdMeta),
      );
    } else if (isInserting) {
      context.missing(_actorIdMeta);
    }
    if (data.containsKey('event_type')) {
      context.handle(
        _eventTypeMeta,
        eventType.isAcceptableOrUnknown(data['event_type']!, _eventTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_eventTypeMeta);
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('sync_status')) {
      context.handle(
        _syncStatusMeta,
        syncStatus.isAcceptableOrUnknown(data['sync_status']!, _syncStatusMeta),
      );
    }
    if (data.containsKey('is_private')) {
      context.handle(
        _isPrivateMeta,
        isPrivate.isAcceptableOrUnknown(data['is_private']!, _isPrivateMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalActivityEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalActivityEvent(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      actorId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}actor_id'],
      )!,
      eventType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}event_type'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      syncStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_status'],
      )!,
      isPrivate: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_private'],
      )!,
    );
  }

  @override
  $LocalActivityEventsTable createAlias(String alias) {
    return $LocalActivityEventsTable(attachedDatabase, alias);
  }
}

class LocalActivityEvent extends DataClass
    implements Insertable<LocalActivityEvent> {
  final String id;
  final String homeId;
  final String actorId;
  final String eventType;
  final String payloadJson;
  final DateTime createdAt;
  final String syncStatus;
  final bool isPrivate;
  const LocalActivityEvent({
    required this.id,
    required this.homeId,
    required this.actorId,
    required this.eventType,
    required this.payloadJson,
    required this.createdAt,
    required this.syncStatus,
    required this.isPrivate,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['actor_id'] = Variable<String>(actorId);
    map['event_type'] = Variable<String>(eventType);
    map['payload_json'] = Variable<String>(payloadJson);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['sync_status'] = Variable<String>(syncStatus);
    map['is_private'] = Variable<bool>(isPrivate);
    return map;
  }

  LocalActivityEventsCompanion toCompanion(bool nullToAbsent) {
    return LocalActivityEventsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      actorId: Value(actorId),
      eventType: Value(eventType),
      payloadJson: Value(payloadJson),
      createdAt: Value(createdAt),
      syncStatus: Value(syncStatus),
      isPrivate: Value(isPrivate),
    );
  }

  factory LocalActivityEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalActivityEvent(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      actorId: serializer.fromJson<String>(json['actorId']),
      eventType: serializer.fromJson<String>(json['eventType']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      syncStatus: serializer.fromJson<String>(json['syncStatus']),
      isPrivate: serializer.fromJson<bool>(json['isPrivate']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'actorId': serializer.toJson<String>(actorId),
      'eventType': serializer.toJson<String>(eventType),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'syncStatus': serializer.toJson<String>(syncStatus),
      'isPrivate': serializer.toJson<bool>(isPrivate),
    };
  }

  LocalActivityEvent copyWith({
    String? id,
    String? homeId,
    String? actorId,
    String? eventType,
    String? payloadJson,
    DateTime? createdAt,
    String? syncStatus,
    bool? isPrivate,
  }) => LocalActivityEvent(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    actorId: actorId ?? this.actorId,
    eventType: eventType ?? this.eventType,
    payloadJson: payloadJson ?? this.payloadJson,
    createdAt: createdAt ?? this.createdAt,
    syncStatus: syncStatus ?? this.syncStatus,
    isPrivate: isPrivate ?? this.isPrivate,
  );
  LocalActivityEvent copyWithCompanion(LocalActivityEventsCompanion data) {
    return LocalActivityEvent(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      actorId: data.actorId.present ? data.actorId.value : this.actorId,
      eventType: data.eventType.present ? data.eventType.value : this.eventType,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      syncStatus: data.syncStatus.present
          ? data.syncStatus.value
          : this.syncStatus,
      isPrivate: data.isPrivate.present ? data.isPrivate.value : this.isPrivate,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalActivityEvent(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('actorId: $actorId, ')
          ..write('eventType: $eventType, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('isPrivate: $isPrivate')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    actorId,
    eventType,
    payloadJson,
    createdAt,
    syncStatus,
    isPrivate,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalActivityEvent &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.actorId == this.actorId &&
          other.eventType == this.eventType &&
          other.payloadJson == this.payloadJson &&
          other.createdAt == this.createdAt &&
          other.syncStatus == this.syncStatus &&
          other.isPrivate == this.isPrivate);
}

class LocalActivityEventsCompanion extends UpdateCompanion<LocalActivityEvent> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> actorId;
  final Value<String> eventType;
  final Value<String> payloadJson;
  final Value<DateTime> createdAt;
  final Value<String> syncStatus;
  final Value<bool> isPrivate;
  final Value<int> rowid;
  const LocalActivityEventsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.actorId = const Value.absent(),
    this.eventType = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.syncStatus = const Value.absent(),
    this.isPrivate = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalActivityEventsCompanion.insert({
    required String id,
    required String homeId,
    required String actorId,
    required String eventType,
    required String payloadJson,
    required DateTime createdAt,
    this.syncStatus = const Value.absent(),
    this.isPrivate = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       actorId = Value(actorId),
       eventType = Value(eventType),
       payloadJson = Value(payloadJson),
       createdAt = Value(createdAt);
  static Insertable<LocalActivityEvent> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? actorId,
    Expression<String>? eventType,
    Expression<String>? payloadJson,
    Expression<DateTime>? createdAt,
    Expression<String>? syncStatus,
    Expression<bool>? isPrivate,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (actorId != null) 'actor_id': actorId,
      if (eventType != null) 'event_type': eventType,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (createdAt != null) 'created_at': createdAt,
      if (syncStatus != null) 'sync_status': syncStatus,
      if (isPrivate != null) 'is_private': isPrivate,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalActivityEventsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? actorId,
    Value<String>? eventType,
    Value<String>? payloadJson,
    Value<DateTime>? createdAt,
    Value<String>? syncStatus,
    Value<bool>? isPrivate,
    Value<int>? rowid,
  }) {
    return LocalActivityEventsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      actorId: actorId ?? this.actorId,
      eventType: eventType ?? this.eventType,
      payloadJson: payloadJson ?? this.payloadJson,
      createdAt: createdAt ?? this.createdAt,
      syncStatus: syncStatus ?? this.syncStatus,
      isPrivate: isPrivate ?? this.isPrivate,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (actorId.present) {
      map['actor_id'] = Variable<String>(actorId.value);
    }
    if (eventType.present) {
      map['event_type'] = Variable<String>(eventType.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (syncStatus.present) {
      map['sync_status'] = Variable<String>(syncStatus.value);
    }
    if (isPrivate.present) {
      map['is_private'] = Variable<bool>(isPrivate.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalActivityEventsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('actorId: $actorId, ')
          ..write('eventType: $eventType, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('isPrivate: $isPrivate, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalNotificationPreferencesTable extends LocalNotificationPreferences
    with
        TableInfo<
          $LocalNotificationPreferencesTable,
          LocalNotificationPreference
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalNotificationPreferencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('default'),
  );
  static const VerificationMeta _muteSubscriptionsMeta = const VerificationMeta(
    'muteSubscriptions',
  );
  @override
  late final GeneratedColumn<bool> muteSubscriptions = GeneratedColumn<bool>(
    'mute_subscriptions',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("mute_subscriptions" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _muteListsMeta = const VerificationMeta(
    'muteLists',
  );
  @override
  late final GeneratedColumn<bool> muteLists = GeneratedColumn<bool>(
    'mute_lists',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("mute_lists" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _muteExpensesMeta = const VerificationMeta(
    'muteExpenses',
  );
  @override
  late final GeneratedColumn<bool> muteExpenses = GeneratedColumn<bool>(
    'mute_expenses',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("mute_expenses" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _muteHabitsMeta = const VerificationMeta(
    'muteHabits',
  );
  @override
  late final GeneratedColumn<bool> muteHabits = GeneratedColumn<bool>(
    'mute_habits',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("mute_habits" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _muteCalendarMeta = const VerificationMeta(
    'muteCalendar',
  );
  @override
  late final GeneratedColumn<bool> muteCalendar = GeneratedColumn<bool>(
    'mute_calendar',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("mute_calendar" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    muteSubscriptions,
    muteLists,
    muteExpenses,
    muteHabits,
    muteCalendar,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_notification_preferences';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalNotificationPreference> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('mute_subscriptions')) {
      context.handle(
        _muteSubscriptionsMeta,
        muteSubscriptions.isAcceptableOrUnknown(
          data['mute_subscriptions']!,
          _muteSubscriptionsMeta,
        ),
      );
    }
    if (data.containsKey('mute_lists')) {
      context.handle(
        _muteListsMeta,
        muteLists.isAcceptableOrUnknown(data['mute_lists']!, _muteListsMeta),
      );
    }
    if (data.containsKey('mute_expenses')) {
      context.handle(
        _muteExpensesMeta,
        muteExpenses.isAcceptableOrUnknown(
          data['mute_expenses']!,
          _muteExpensesMeta,
        ),
      );
    }
    if (data.containsKey('mute_habits')) {
      context.handle(
        _muteHabitsMeta,
        muteHabits.isAcceptableOrUnknown(data['mute_habits']!, _muteHabitsMeta),
      );
    }
    if (data.containsKey('mute_calendar')) {
      context.handle(
        _muteCalendarMeta,
        muteCalendar.isAcceptableOrUnknown(
          data['mute_calendar']!,
          _muteCalendarMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalNotificationPreference map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalNotificationPreference(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      muteSubscriptions: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}mute_subscriptions'],
      )!,
      muteLists: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}mute_lists'],
      )!,
      muteExpenses: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}mute_expenses'],
      )!,
      muteHabits: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}mute_habits'],
      )!,
      muteCalendar: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}mute_calendar'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $LocalNotificationPreferencesTable createAlias(String alias) {
    return $LocalNotificationPreferencesTable(attachedDatabase, alias);
  }
}

class LocalNotificationPreference extends DataClass
    implements Insertable<LocalNotificationPreference> {
  final String id;
  final bool muteSubscriptions;
  final bool muteLists;
  final bool muteExpenses;
  final bool muteHabits;
  final bool muteCalendar;
  final DateTime updatedAt;
  const LocalNotificationPreference({
    required this.id,
    required this.muteSubscriptions,
    required this.muteLists,
    required this.muteExpenses,
    required this.muteHabits,
    required this.muteCalendar,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['mute_subscriptions'] = Variable<bool>(muteSubscriptions);
    map['mute_lists'] = Variable<bool>(muteLists);
    map['mute_expenses'] = Variable<bool>(muteExpenses);
    map['mute_habits'] = Variable<bool>(muteHabits);
    map['mute_calendar'] = Variable<bool>(muteCalendar);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  LocalNotificationPreferencesCompanion toCompanion(bool nullToAbsent) {
    return LocalNotificationPreferencesCompanion(
      id: Value(id),
      muteSubscriptions: Value(muteSubscriptions),
      muteLists: Value(muteLists),
      muteExpenses: Value(muteExpenses),
      muteHabits: Value(muteHabits),
      muteCalendar: Value(muteCalendar),
      updatedAt: Value(updatedAt),
    );
  }

  factory LocalNotificationPreference.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalNotificationPreference(
      id: serializer.fromJson<String>(json['id']),
      muteSubscriptions: serializer.fromJson<bool>(json['muteSubscriptions']),
      muteLists: serializer.fromJson<bool>(json['muteLists']),
      muteExpenses: serializer.fromJson<bool>(json['muteExpenses']),
      muteHabits: serializer.fromJson<bool>(json['muteHabits']),
      muteCalendar: serializer.fromJson<bool>(json['muteCalendar']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'muteSubscriptions': serializer.toJson<bool>(muteSubscriptions),
      'muteLists': serializer.toJson<bool>(muteLists),
      'muteExpenses': serializer.toJson<bool>(muteExpenses),
      'muteHabits': serializer.toJson<bool>(muteHabits),
      'muteCalendar': serializer.toJson<bool>(muteCalendar),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  LocalNotificationPreference copyWith({
    String? id,
    bool? muteSubscriptions,
    bool? muteLists,
    bool? muteExpenses,
    bool? muteHabits,
    bool? muteCalendar,
    DateTime? updatedAt,
  }) => LocalNotificationPreference(
    id: id ?? this.id,
    muteSubscriptions: muteSubscriptions ?? this.muteSubscriptions,
    muteLists: muteLists ?? this.muteLists,
    muteExpenses: muteExpenses ?? this.muteExpenses,
    muteHabits: muteHabits ?? this.muteHabits,
    muteCalendar: muteCalendar ?? this.muteCalendar,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  LocalNotificationPreference copyWithCompanion(
    LocalNotificationPreferencesCompanion data,
  ) {
    return LocalNotificationPreference(
      id: data.id.present ? data.id.value : this.id,
      muteSubscriptions: data.muteSubscriptions.present
          ? data.muteSubscriptions.value
          : this.muteSubscriptions,
      muteLists: data.muteLists.present ? data.muteLists.value : this.muteLists,
      muteExpenses: data.muteExpenses.present
          ? data.muteExpenses.value
          : this.muteExpenses,
      muteHabits: data.muteHabits.present
          ? data.muteHabits.value
          : this.muteHabits,
      muteCalendar: data.muteCalendar.present
          ? data.muteCalendar.value
          : this.muteCalendar,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalNotificationPreference(')
          ..write('id: $id, ')
          ..write('muteSubscriptions: $muteSubscriptions, ')
          ..write('muteLists: $muteLists, ')
          ..write('muteExpenses: $muteExpenses, ')
          ..write('muteHabits: $muteHabits, ')
          ..write('muteCalendar: $muteCalendar, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    muteSubscriptions,
    muteLists,
    muteExpenses,
    muteHabits,
    muteCalendar,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalNotificationPreference &&
          other.id == this.id &&
          other.muteSubscriptions == this.muteSubscriptions &&
          other.muteLists == this.muteLists &&
          other.muteExpenses == this.muteExpenses &&
          other.muteHabits == this.muteHabits &&
          other.muteCalendar == this.muteCalendar &&
          other.updatedAt == this.updatedAt);
}

class LocalNotificationPreferencesCompanion
    extends UpdateCompanion<LocalNotificationPreference> {
  final Value<String> id;
  final Value<bool> muteSubscriptions;
  final Value<bool> muteLists;
  final Value<bool> muteExpenses;
  final Value<bool> muteHabits;
  final Value<bool> muteCalendar;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const LocalNotificationPreferencesCompanion({
    this.id = const Value.absent(),
    this.muteSubscriptions = const Value.absent(),
    this.muteLists = const Value.absent(),
    this.muteExpenses = const Value.absent(),
    this.muteHabits = const Value.absent(),
    this.muteCalendar = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalNotificationPreferencesCompanion.insert({
    this.id = const Value.absent(),
    this.muteSubscriptions = const Value.absent(),
    this.muteLists = const Value.absent(),
    this.muteExpenses = const Value.absent(),
    this.muteHabits = const Value.absent(),
    this.muteCalendar = const Value.absent(),
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : updatedAt = Value(updatedAt);
  static Insertable<LocalNotificationPreference> custom({
    Expression<String>? id,
    Expression<bool>? muteSubscriptions,
    Expression<bool>? muteLists,
    Expression<bool>? muteExpenses,
    Expression<bool>? muteHabits,
    Expression<bool>? muteCalendar,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (muteSubscriptions != null) 'mute_subscriptions': muteSubscriptions,
      if (muteLists != null) 'mute_lists': muteLists,
      if (muteExpenses != null) 'mute_expenses': muteExpenses,
      if (muteHabits != null) 'mute_habits': muteHabits,
      if (muteCalendar != null) 'mute_calendar': muteCalendar,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalNotificationPreferencesCompanion copyWith({
    Value<String>? id,
    Value<bool>? muteSubscriptions,
    Value<bool>? muteLists,
    Value<bool>? muteExpenses,
    Value<bool>? muteHabits,
    Value<bool>? muteCalendar,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return LocalNotificationPreferencesCompanion(
      id: id ?? this.id,
      muteSubscriptions: muteSubscriptions ?? this.muteSubscriptions,
      muteLists: muteLists ?? this.muteLists,
      muteExpenses: muteExpenses ?? this.muteExpenses,
      muteHabits: muteHabits ?? this.muteHabits,
      muteCalendar: muteCalendar ?? this.muteCalendar,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (muteSubscriptions.present) {
      map['mute_subscriptions'] = Variable<bool>(muteSubscriptions.value);
    }
    if (muteLists.present) {
      map['mute_lists'] = Variable<bool>(muteLists.value);
    }
    if (muteExpenses.present) {
      map['mute_expenses'] = Variable<bool>(muteExpenses.value);
    }
    if (muteHabits.present) {
      map['mute_habits'] = Variable<bool>(muteHabits.value);
    }
    if (muteCalendar.present) {
      map['mute_calendar'] = Variable<bool>(muteCalendar.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalNotificationPreferencesCompanion(')
          ..write('id: $id, ')
          ..write('muteSubscriptions: $muteSubscriptions, ')
          ..write('muteLists: $muteLists, ')
          ..write('muteExpenses: $muteExpenses, ')
          ..write('muteHabits: $muteHabits, ')
          ..write('muteCalendar: $muteCalendar, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalRoadmapItemsTable extends LocalRoadmapItems
    with TableInfo<$LocalRoadmapItemsTable, LocalRoadmapItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalRoadmapItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isCompletedMeta = const VerificationMeta(
    'isCompleted',
  );
  @override
  late final GeneratedColumn<bool> isCompleted = GeneratedColumn<bool>(
    'is_completed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_completed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<DateTime> completedAt = GeneratedColumn<DateTime>(
    'completed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    title,
    description,
    isCompleted,
    createdAt,
    createdBy,
    completedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_roadmap_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalRoadmapItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('is_completed')) {
      context.handle(
        _isCompletedMeta,
        isCompleted.isAcceptableOrUnknown(
          data['is_completed']!,
          _isCompletedMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalRoadmapItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalRoadmapItem(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      isCompleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_completed'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}completed_at'],
      ),
    );
  }

  @override
  $LocalRoadmapItemsTable createAlias(String alias) {
    return $LocalRoadmapItemsTable(attachedDatabase, alias);
  }
}

class LocalRoadmapItem extends DataClass
    implements Insertable<LocalRoadmapItem> {
  final String id;
  final String homeId;
  final String title;
  final String? description;
  final bool isCompleted;
  final DateTime createdAt;
  final String createdBy;
  final DateTime? completedAt;
  const LocalRoadmapItem({
    required this.id,
    required this.homeId,
    required this.title,
    this.description,
    required this.isCompleted,
    required this.createdAt,
    required this.createdBy,
    this.completedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['is_completed'] = Variable<bool>(isCompleted);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    if (!nullToAbsent || completedAt != null) {
      map['completed_at'] = Variable<DateTime>(completedAt);
    }
    return map;
  }

  LocalRoadmapItemsCompanion toCompanion(bool nullToAbsent) {
    return LocalRoadmapItemsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      title: Value(title),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      isCompleted: Value(isCompleted),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
      completedAt: completedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(completedAt),
    );
  }

  factory LocalRoadmapItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalRoadmapItem(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      title: serializer.fromJson<String>(json['title']),
      description: serializer.fromJson<String?>(json['description']),
      isCompleted: serializer.fromJson<bool>(json['isCompleted']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      completedAt: serializer.fromJson<DateTime?>(json['completedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'title': serializer.toJson<String>(title),
      'description': serializer.toJson<String?>(description),
      'isCompleted': serializer.toJson<bool>(isCompleted),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
      'completedAt': serializer.toJson<DateTime?>(completedAt),
    };
  }

  LocalRoadmapItem copyWith({
    String? id,
    String? homeId,
    String? title,
    Value<String?> description = const Value.absent(),
    bool? isCompleted,
    DateTime? createdAt,
    String? createdBy,
    Value<DateTime?> completedAt = const Value.absent(),
  }) => LocalRoadmapItem(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    title: title ?? this.title,
    description: description.present ? description.value : this.description,
    isCompleted: isCompleted ?? this.isCompleted,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
    completedAt: completedAt.present ? completedAt.value : this.completedAt,
  );
  LocalRoadmapItem copyWithCompanion(LocalRoadmapItemsCompanion data) {
    return LocalRoadmapItem(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      title: data.title.present ? data.title.value : this.title,
      description: data.description.present
          ? data.description.value
          : this.description,
      isCompleted: data.isCompleted.present
          ? data.isCompleted.value
          : this.isCompleted,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalRoadmapItem(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('isCompleted: $isCompleted, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('completedAt: $completedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    title,
    description,
    isCompleted,
    createdAt,
    createdBy,
    completedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalRoadmapItem &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.title == this.title &&
          other.description == this.description &&
          other.isCompleted == this.isCompleted &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy &&
          other.completedAt == this.completedAt);
}

class LocalRoadmapItemsCompanion extends UpdateCompanion<LocalRoadmapItem> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> title;
  final Value<String?> description;
  final Value<bool> isCompleted;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<DateTime?> completedAt;
  final Value<int> rowid;
  const LocalRoadmapItemsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.title = const Value.absent(),
    this.description = const Value.absent(),
    this.isCompleted = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalRoadmapItemsCompanion.insert({
    required String id,
    required String homeId,
    required String title,
    this.description = const Value.absent(),
    this.isCompleted = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    this.completedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       title = Value(title),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalRoadmapItem> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? title,
    Expression<String>? description,
    Expression<bool>? isCompleted,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<DateTime>? completedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (isCompleted != null) 'is_completed': isCompleted,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (completedAt != null) 'completed_at': completedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalRoadmapItemsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? title,
    Value<String?>? description,
    Value<bool>? isCompleted,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<DateTime?>? completedAt,
    Value<int>? rowid,
  }) {
    return LocalRoadmapItemsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      title: title ?? this.title,
      description: description ?? this.description,
      isCompleted: isCompleted ?? this.isCompleted,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      completedAt: completedAt ?? this.completedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (isCompleted.present) {
      map['is_completed'] = Variable<bool>(isCompleted.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<DateTime>(completedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalRoadmapItemsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('isCompleted: $isCompleted, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('completedAt: $completedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalRoutinesTable extends LocalRoutines
    with TableInfo<$LocalRoutinesTable, LocalRoutine> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalRoutinesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _daysJsonMeta = const VerificationMeta(
    'daysJson',
  );
  @override
  late final GeneratedColumn<String> daysJson = GeneratedColumn<String>(
    'days_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, homeId, name, daysJson, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_routines';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalRoutine> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('days_json')) {
      context.handle(
        _daysJsonMeta,
        daysJson.isAcceptableOrUnknown(data['days_json']!, _daysJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_daysJsonMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalRoutine map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalRoutine(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      daysJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}days_json'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $LocalRoutinesTable createAlias(String alias) {
    return $LocalRoutinesTable(attachedDatabase, alias);
  }
}

class LocalRoutine extends DataClass implements Insertable<LocalRoutine> {
  final String id;
  final String homeId;
  final String name;
  final String daysJson;
  final DateTime createdAt;
  const LocalRoutine({
    required this.id,
    required this.homeId,
    required this.name,
    required this.daysJson,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['name'] = Variable<String>(name);
    map['days_json'] = Variable<String>(daysJson);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  LocalRoutinesCompanion toCompanion(bool nullToAbsent) {
    return LocalRoutinesCompanion(
      id: Value(id),
      homeId: Value(homeId),
      name: Value(name),
      daysJson: Value(daysJson),
      createdAt: Value(createdAt),
    );
  }

  factory LocalRoutine.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalRoutine(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      name: serializer.fromJson<String>(json['name']),
      daysJson: serializer.fromJson<String>(json['daysJson']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'name': serializer.toJson<String>(name),
      'daysJson': serializer.toJson<String>(daysJson),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  LocalRoutine copyWith({
    String? id,
    String? homeId,
    String? name,
    String? daysJson,
    DateTime? createdAt,
  }) => LocalRoutine(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    name: name ?? this.name,
    daysJson: daysJson ?? this.daysJson,
    createdAt: createdAt ?? this.createdAt,
  );
  LocalRoutine copyWithCompanion(LocalRoutinesCompanion data) {
    return LocalRoutine(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      name: data.name.present ? data.name.value : this.name,
      daysJson: data.daysJson.present ? data.daysJson.value : this.daysJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalRoutine(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('daysJson: $daysJson, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, homeId, name, daysJson, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalRoutine &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.name == this.name &&
          other.daysJson == this.daysJson &&
          other.createdAt == this.createdAt);
}

class LocalRoutinesCompanion extends UpdateCompanion<LocalRoutine> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> name;
  final Value<String> daysJson;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const LocalRoutinesCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.name = const Value.absent(),
    this.daysJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalRoutinesCompanion.insert({
    required String id,
    required String homeId,
    required String name,
    required String daysJson,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       name = Value(name),
       daysJson = Value(daysJson),
       createdAt = Value(createdAt);
  static Insertable<LocalRoutine> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? name,
    Expression<String>? daysJson,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (name != null) 'name': name,
      if (daysJson != null) 'days_json': daysJson,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalRoutinesCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? name,
    Value<String>? daysJson,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return LocalRoutinesCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      name: name ?? this.name,
      daysJson: daysJson ?? this.daysJson,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (daysJson.present) {
      map['days_json'] = Variable<String>(daysJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalRoutinesCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('daysJson: $daysJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalRoutineEventsTable extends LocalRoutineEvents
    with TableInfo<$LocalRoutineEventsTable, LocalRoutineEvent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalRoutineEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _routineIdMeta = const VerificationMeta(
    'routineId',
  );
  @override
  late final GeneratedColumn<String> routineId = GeneratedColumn<String>(
    'routine_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startMinutesMeta = const VerificationMeta(
    'startMinutes',
  );
  @override
  late final GeneratedColumn<int> startMinutes = GeneratedColumn<int>(
    'start_minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endMinutesMeta = const VerificationMeta(
    'endMinutes',
  );
  @override
  late final GeneratedColumn<int> endMinutes = GeneratedColumn<int>(
    'end_minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerMeta = const VerificationMeta('owner');
  @override
  late final GeneratedColumn<String> owner = GeneratedColumn<String>(
    'owner',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('both'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    routineId,
    homeId,
    title,
    startMinutes,
    endMinutes,
    category,
    notes,
    createdAt,
    owner,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_routine_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalRoutineEvent> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('routine_id')) {
      context.handle(
        _routineIdMeta,
        routineId.isAcceptableOrUnknown(data['routine_id']!, _routineIdMeta),
      );
    } else if (isInserting) {
      context.missing(_routineIdMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('start_minutes')) {
      context.handle(
        _startMinutesMeta,
        startMinutes.isAcceptableOrUnknown(
          data['start_minutes']!,
          _startMinutesMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_startMinutesMeta);
    }
    if (data.containsKey('end_minutes')) {
      context.handle(
        _endMinutesMeta,
        endMinutes.isAcceptableOrUnknown(data['end_minutes']!, _endMinutesMeta),
      );
    } else if (isInserting) {
      context.missing(_endMinutesMeta);
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('owner')) {
      context.handle(
        _ownerMeta,
        owner.isAcceptableOrUnknown(data['owner']!, _ownerMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalRoutineEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalRoutineEvent(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      routineId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}routine_id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      startMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}start_minutes'],
      )!,
      endMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}end_minutes'],
      )!,
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      ),
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      owner: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner'],
      ),
    );
  }

  @override
  $LocalRoutineEventsTable createAlias(String alias) {
    return $LocalRoutineEventsTable(attachedDatabase, alias);
  }
}

class LocalRoutineEvent extends DataClass
    implements Insertable<LocalRoutineEvent> {
  final String id;
  final String routineId;
  final String homeId;
  final String title;
  final int startMinutes;
  final int endMinutes;
  final String? category;
  final String? notes;
  final DateTime createdAt;
  final String? owner;
  const LocalRoutineEvent({
    required this.id,
    required this.routineId,
    required this.homeId,
    required this.title,
    required this.startMinutes,
    required this.endMinutes,
    this.category,
    this.notes,
    required this.createdAt,
    this.owner,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['routine_id'] = Variable<String>(routineId);
    map['home_id'] = Variable<String>(homeId);
    map['title'] = Variable<String>(title);
    map['start_minutes'] = Variable<int>(startMinutes);
    map['end_minutes'] = Variable<int>(endMinutes);
    if (!nullToAbsent || category != null) {
      map['category'] = Variable<String>(category);
    }
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || owner != null) {
      map['owner'] = Variable<String>(owner);
    }
    return map;
  }

  LocalRoutineEventsCompanion toCompanion(bool nullToAbsent) {
    return LocalRoutineEventsCompanion(
      id: Value(id),
      routineId: Value(routineId),
      homeId: Value(homeId),
      title: Value(title),
      startMinutes: Value(startMinutes),
      endMinutes: Value(endMinutes),
      category: category == null && nullToAbsent
          ? const Value.absent()
          : Value(category),
      notes: notes == null && nullToAbsent
          ? const Value.absent()
          : Value(notes),
      createdAt: Value(createdAt),
      owner: owner == null && nullToAbsent
          ? const Value.absent()
          : Value(owner),
    );
  }

  factory LocalRoutineEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalRoutineEvent(
      id: serializer.fromJson<String>(json['id']),
      routineId: serializer.fromJson<String>(json['routineId']),
      homeId: serializer.fromJson<String>(json['homeId']),
      title: serializer.fromJson<String>(json['title']),
      startMinutes: serializer.fromJson<int>(json['startMinutes']),
      endMinutes: serializer.fromJson<int>(json['endMinutes']),
      category: serializer.fromJson<String?>(json['category']),
      notes: serializer.fromJson<String?>(json['notes']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      owner: serializer.fromJson<String?>(json['owner']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'routineId': serializer.toJson<String>(routineId),
      'homeId': serializer.toJson<String>(homeId),
      'title': serializer.toJson<String>(title),
      'startMinutes': serializer.toJson<int>(startMinutes),
      'endMinutes': serializer.toJson<int>(endMinutes),
      'category': serializer.toJson<String?>(category),
      'notes': serializer.toJson<String?>(notes),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'owner': serializer.toJson<String?>(owner),
    };
  }

  LocalRoutineEvent copyWith({
    String? id,
    String? routineId,
    String? homeId,
    String? title,
    int? startMinutes,
    int? endMinutes,
    Value<String?> category = const Value.absent(),
    Value<String?> notes = const Value.absent(),
    DateTime? createdAt,
    Value<String?> owner = const Value.absent(),
  }) => LocalRoutineEvent(
    id: id ?? this.id,
    routineId: routineId ?? this.routineId,
    homeId: homeId ?? this.homeId,
    title: title ?? this.title,
    startMinutes: startMinutes ?? this.startMinutes,
    endMinutes: endMinutes ?? this.endMinutes,
    category: category.present ? category.value : this.category,
    notes: notes.present ? notes.value : this.notes,
    createdAt: createdAt ?? this.createdAt,
    owner: owner.present ? owner.value : this.owner,
  );
  LocalRoutineEvent copyWithCompanion(LocalRoutineEventsCompanion data) {
    return LocalRoutineEvent(
      id: data.id.present ? data.id.value : this.id,
      routineId: data.routineId.present ? data.routineId.value : this.routineId,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      title: data.title.present ? data.title.value : this.title,
      startMinutes: data.startMinutes.present
          ? data.startMinutes.value
          : this.startMinutes,
      endMinutes: data.endMinutes.present
          ? data.endMinutes.value
          : this.endMinutes,
      category: data.category.present ? data.category.value : this.category,
      notes: data.notes.present ? data.notes.value : this.notes,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      owner: data.owner.present ? data.owner.value : this.owner,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalRoutineEvent(')
          ..write('id: $id, ')
          ..write('routineId: $routineId, ')
          ..write('homeId: $homeId, ')
          ..write('title: $title, ')
          ..write('startMinutes: $startMinutes, ')
          ..write('endMinutes: $endMinutes, ')
          ..write('category: $category, ')
          ..write('notes: $notes, ')
          ..write('createdAt: $createdAt, ')
          ..write('owner: $owner')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    routineId,
    homeId,
    title,
    startMinutes,
    endMinutes,
    category,
    notes,
    createdAt,
    owner,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalRoutineEvent &&
          other.id == this.id &&
          other.routineId == this.routineId &&
          other.homeId == this.homeId &&
          other.title == this.title &&
          other.startMinutes == this.startMinutes &&
          other.endMinutes == this.endMinutes &&
          other.category == this.category &&
          other.notes == this.notes &&
          other.createdAt == this.createdAt &&
          other.owner == this.owner);
}

class LocalRoutineEventsCompanion extends UpdateCompanion<LocalRoutineEvent> {
  final Value<String> id;
  final Value<String> routineId;
  final Value<String> homeId;
  final Value<String> title;
  final Value<int> startMinutes;
  final Value<int> endMinutes;
  final Value<String?> category;
  final Value<String?> notes;
  final Value<DateTime> createdAt;
  final Value<String?> owner;
  final Value<int> rowid;
  const LocalRoutineEventsCompanion({
    this.id = const Value.absent(),
    this.routineId = const Value.absent(),
    this.homeId = const Value.absent(),
    this.title = const Value.absent(),
    this.startMinutes = const Value.absent(),
    this.endMinutes = const Value.absent(),
    this.category = const Value.absent(),
    this.notes = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.owner = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalRoutineEventsCompanion.insert({
    required String id,
    required String routineId,
    required String homeId,
    required String title,
    required int startMinutes,
    required int endMinutes,
    this.category = const Value.absent(),
    this.notes = const Value.absent(),
    required DateTime createdAt,
    this.owner = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       routineId = Value(routineId),
       homeId = Value(homeId),
       title = Value(title),
       startMinutes = Value(startMinutes),
       endMinutes = Value(endMinutes),
       createdAt = Value(createdAt);
  static Insertable<LocalRoutineEvent> custom({
    Expression<String>? id,
    Expression<String>? routineId,
    Expression<String>? homeId,
    Expression<String>? title,
    Expression<int>? startMinutes,
    Expression<int>? endMinutes,
    Expression<String>? category,
    Expression<String>? notes,
    Expression<DateTime>? createdAt,
    Expression<String>? owner,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (routineId != null) 'routine_id': routineId,
      if (homeId != null) 'home_id': homeId,
      if (title != null) 'title': title,
      if (startMinutes != null) 'start_minutes': startMinutes,
      if (endMinutes != null) 'end_minutes': endMinutes,
      if (category != null) 'category': category,
      if (notes != null) 'notes': notes,
      if (createdAt != null) 'created_at': createdAt,
      if (owner != null) 'owner': owner,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalRoutineEventsCompanion copyWith({
    Value<String>? id,
    Value<String>? routineId,
    Value<String>? homeId,
    Value<String>? title,
    Value<int>? startMinutes,
    Value<int>? endMinutes,
    Value<String?>? category,
    Value<String?>? notes,
    Value<DateTime>? createdAt,
    Value<String?>? owner,
    Value<int>? rowid,
  }) {
    return LocalRoutineEventsCompanion(
      id: id ?? this.id,
      routineId: routineId ?? this.routineId,
      homeId: homeId ?? this.homeId,
      title: title ?? this.title,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      category: category ?? this.category,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      owner: owner ?? this.owner,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (routineId.present) {
      map['routine_id'] = Variable<String>(routineId.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (startMinutes.present) {
      map['start_minutes'] = Variable<int>(startMinutes.value);
    }
    if (endMinutes.present) {
      map['end_minutes'] = Variable<int>(endMinutes.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (owner.present) {
      map['owner'] = Variable<String>(owner.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalRoutineEventsCompanion(')
          ..write('id: $id, ')
          ..write('routineId: $routineId, ')
          ..write('homeId: $homeId, ')
          ..write('title: $title, ')
          ..write('startMinutes: $startMinutes, ')
          ..write('endMinutes: $endMinutes, ')
          ..write('category: $category, ')
          ..write('notes: $notes, ')
          ..write('createdAt: $createdAt, ')
          ..write('owner: $owner, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalAppliedEventsTable extends LocalAppliedEvents
    with TableInfo<$LocalAppliedEventsTable, LocalAppliedEvent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalAppliedEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _appliedAtMeta = const VerificationMeta(
    'appliedAt',
  );
  @override
  late final GeneratedColumn<DateTime> appliedAt = GeneratedColumn<DateTime>(
    'applied_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, appliedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_applied_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalAppliedEvent> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('applied_at')) {
      context.handle(
        _appliedAtMeta,
        appliedAt.isAcceptableOrUnknown(data['applied_at']!, _appliedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_appliedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalAppliedEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalAppliedEvent(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      appliedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}applied_at'],
      )!,
    );
  }

  @override
  $LocalAppliedEventsTable createAlias(String alias) {
    return $LocalAppliedEventsTable(attachedDatabase, alias);
  }
}

class LocalAppliedEvent extends DataClass
    implements Insertable<LocalAppliedEvent> {
  final String id;
  final DateTime appliedAt;
  const LocalAppliedEvent({required this.id, required this.appliedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['applied_at'] = Variable<DateTime>(appliedAt);
    return map;
  }

  LocalAppliedEventsCompanion toCompanion(bool nullToAbsent) {
    return LocalAppliedEventsCompanion(
      id: Value(id),
      appliedAt: Value(appliedAt),
    );
  }

  factory LocalAppliedEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalAppliedEvent(
      id: serializer.fromJson<String>(json['id']),
      appliedAt: serializer.fromJson<DateTime>(json['appliedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'appliedAt': serializer.toJson<DateTime>(appliedAt),
    };
  }

  LocalAppliedEvent copyWith({String? id, DateTime? appliedAt}) =>
      LocalAppliedEvent(
        id: id ?? this.id,
        appliedAt: appliedAt ?? this.appliedAt,
      );
  LocalAppliedEvent copyWithCompanion(LocalAppliedEventsCompanion data) {
    return LocalAppliedEvent(
      id: data.id.present ? data.id.value : this.id,
      appliedAt: data.appliedAt.present ? data.appliedAt.value : this.appliedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalAppliedEvent(')
          ..write('id: $id, ')
          ..write('appliedAt: $appliedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, appliedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalAppliedEvent &&
          other.id == this.id &&
          other.appliedAt == this.appliedAt);
}

class LocalAppliedEventsCompanion extends UpdateCompanion<LocalAppliedEvent> {
  final Value<String> id;
  final Value<DateTime> appliedAt;
  final Value<int> rowid;
  const LocalAppliedEventsCompanion({
    this.id = const Value.absent(),
    this.appliedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalAppliedEventsCompanion.insert({
    required String id,
    required DateTime appliedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       appliedAt = Value(appliedAt);
  static Insertable<LocalAppliedEvent> custom({
    Expression<String>? id,
    Expression<DateTime>? appliedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (appliedAt != null) 'applied_at': appliedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalAppliedEventsCompanion copyWith({
    Value<String>? id,
    Value<DateTime>? appliedAt,
    Value<int>? rowid,
  }) {
    return LocalAppliedEventsCompanion(
      id: id ?? this.id,
      appliedAt: appliedAt ?? this.appliedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (appliedAt.present) {
      map['applied_at'] = Variable<DateTime>(appliedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalAppliedEventsCompanion(')
          ..write('id: $id, ')
          ..write('appliedAt: $appliedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalDeletedTombstonesTable extends LocalDeletedTombstones
    with TableInfo<$LocalDeletedTombstonesTable, LocalDeletedTombstone> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalDeletedTombstonesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityTypeMeta = const VerificationMeta(
    'entityType',
  );
  @override
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
    'entity_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<DateTime> deletedAt = GeneratedColumn<DateTime>(
    'deleted_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, entityType, deletedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_deleted_tombstones';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalDeletedTombstone> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_deletedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalDeletedTombstone map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalDeletedTombstone(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}deleted_at'],
      )!,
    );
  }

  @override
  $LocalDeletedTombstonesTable createAlias(String alias) {
    return $LocalDeletedTombstonesTable(attachedDatabase, alias);
  }
}

class LocalDeletedTombstone extends DataClass
    implements Insertable<LocalDeletedTombstone> {
  final String id;
  final String entityType;
  final DateTime deletedAt;
  const LocalDeletedTombstone({
    required this.id,
    required this.entityType,
    required this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['entity_type'] = Variable<String>(entityType);
    map['deleted_at'] = Variable<DateTime>(deletedAt);
    return map;
  }

  LocalDeletedTombstonesCompanion toCompanion(bool nullToAbsent) {
    return LocalDeletedTombstonesCompanion(
      id: Value(id),
      entityType: Value(entityType),
      deletedAt: Value(deletedAt),
    );
  }

  factory LocalDeletedTombstone.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalDeletedTombstone(
      id: serializer.fromJson<String>(json['id']),
      entityType: serializer.fromJson<String>(json['entityType']),
      deletedAt: serializer.fromJson<DateTime>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'entityType': serializer.toJson<String>(entityType),
      'deletedAt': serializer.toJson<DateTime>(deletedAt),
    };
  }

  LocalDeletedTombstone copyWith({
    String? id,
    String? entityType,
    DateTime? deletedAt,
  }) => LocalDeletedTombstone(
    id: id ?? this.id,
    entityType: entityType ?? this.entityType,
    deletedAt: deletedAt ?? this.deletedAt,
  );
  LocalDeletedTombstone copyWithCompanion(
    LocalDeletedTombstonesCompanion data,
  ) {
    return LocalDeletedTombstone(
      id: data.id.present ? data.id.value : this.id,
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalDeletedTombstone(')
          ..write('id: $id, ')
          ..write('entityType: $entityType, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, entityType, deletedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalDeletedTombstone &&
          other.id == this.id &&
          other.entityType == this.entityType &&
          other.deletedAt == this.deletedAt);
}

class LocalDeletedTombstonesCompanion
    extends UpdateCompanion<LocalDeletedTombstone> {
  final Value<String> id;
  final Value<String> entityType;
  final Value<DateTime> deletedAt;
  final Value<int> rowid;
  const LocalDeletedTombstonesCompanion({
    this.id = const Value.absent(),
    this.entityType = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalDeletedTombstonesCompanion.insert({
    required String id,
    required String entityType,
    required DateTime deletedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       entityType = Value(entityType),
       deletedAt = Value(deletedAt);
  static Insertable<LocalDeletedTombstone> custom({
    Expression<String>? id,
    Expression<String>? entityType,
    Expression<DateTime>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (entityType != null) 'entity_type': entityType,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalDeletedTombstonesCompanion copyWith({
    Value<String>? id,
    Value<String>? entityType,
    Value<DateTime>? deletedAt,
    Value<int>? rowid,
  }) {
    return LocalDeletedTombstonesCompanion(
      id: id ?? this.id,
      entityType: entityType ?? this.entityType,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<DateTime>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalDeletedTombstonesCompanion(')
          ..write('id: $id, ')
          ..write('entityType: $entityType, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalCheckinRemindersTable extends LocalCheckinReminders
    with TableInfo<$LocalCheckinRemindersTable, LocalCheckinReminder> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalCheckinRemindersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hourMeta = const VerificationMeta('hour');
  @override
  late final GeneratedColumn<int> hour = GeneratedColumn<int>(
    'hour',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _minuteMeta = const VerificationMeta('minute');
  @override
  late final GeneratedColumn<int> minute = GeneratedColumn<int>(
    'minute',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _messageMeta = const VerificationMeta(
    'message',
  );
  @override
  late final GeneratedColumn<String> message = GeneratedColumn<String>(
    'message',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isEnabledMeta = const VerificationMeta(
    'isEnabled',
  );
  @override
  late final GeneratedColumn<bool> isEnabled = GeneratedColumn<bool>(
    'is_enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    hour,
    minute,
    message,
    isEnabled,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_checkin_reminders';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalCheckinReminder> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('hour')) {
      context.handle(
        _hourMeta,
        hour.isAcceptableOrUnknown(data['hour']!, _hourMeta),
      );
    } else if (isInserting) {
      context.missing(_hourMeta);
    }
    if (data.containsKey('minute')) {
      context.handle(
        _minuteMeta,
        minute.isAcceptableOrUnknown(data['minute']!, _minuteMeta),
      );
    } else if (isInserting) {
      context.missing(_minuteMeta);
    }
    if (data.containsKey('message')) {
      context.handle(
        _messageMeta,
        message.isAcceptableOrUnknown(data['message']!, _messageMeta),
      );
    } else if (isInserting) {
      context.missing(_messageMeta);
    }
    if (data.containsKey('is_enabled')) {
      context.handle(
        _isEnabledMeta,
        isEnabled.isAcceptableOrUnknown(data['is_enabled']!, _isEnabledMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalCheckinReminder map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalCheckinReminder(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      hour: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}hour'],
      )!,
      minute: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}minute'],
      )!,
      message: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message'],
      )!,
      isEnabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_enabled'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $LocalCheckinRemindersTable createAlias(String alias) {
    return $LocalCheckinRemindersTable(attachedDatabase, alias);
  }
}

class LocalCheckinReminder extends DataClass
    implements Insertable<LocalCheckinReminder> {
  final String id;
  final String homeId;
  final int hour;
  final int minute;
  final String message;
  final bool isEnabled;
  final DateTime createdAt;
  const LocalCheckinReminder({
    required this.id,
    required this.homeId,
    required this.hour,
    required this.minute,
    required this.message,
    required this.isEnabled,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['hour'] = Variable<int>(hour);
    map['minute'] = Variable<int>(minute);
    map['message'] = Variable<String>(message);
    map['is_enabled'] = Variable<bool>(isEnabled);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  LocalCheckinRemindersCompanion toCompanion(bool nullToAbsent) {
    return LocalCheckinRemindersCompanion(
      id: Value(id),
      homeId: Value(homeId),
      hour: Value(hour),
      minute: Value(minute),
      message: Value(message),
      isEnabled: Value(isEnabled),
      createdAt: Value(createdAt),
    );
  }

  factory LocalCheckinReminder.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalCheckinReminder(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      hour: serializer.fromJson<int>(json['hour']),
      minute: serializer.fromJson<int>(json['minute']),
      message: serializer.fromJson<String>(json['message']),
      isEnabled: serializer.fromJson<bool>(json['isEnabled']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'hour': serializer.toJson<int>(hour),
      'minute': serializer.toJson<int>(minute),
      'message': serializer.toJson<String>(message),
      'isEnabled': serializer.toJson<bool>(isEnabled),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  LocalCheckinReminder copyWith({
    String? id,
    String? homeId,
    int? hour,
    int? minute,
    String? message,
    bool? isEnabled,
    DateTime? createdAt,
  }) => LocalCheckinReminder(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    message: message ?? this.message,
    isEnabled: isEnabled ?? this.isEnabled,
    createdAt: createdAt ?? this.createdAt,
  );
  LocalCheckinReminder copyWithCompanion(LocalCheckinRemindersCompanion data) {
    return LocalCheckinReminder(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      hour: data.hour.present ? data.hour.value : this.hour,
      minute: data.minute.present ? data.minute.value : this.minute,
      message: data.message.present ? data.message.value : this.message,
      isEnabled: data.isEnabled.present ? data.isEnabled.value : this.isEnabled,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalCheckinReminder(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('hour: $hour, ')
          ..write('minute: $minute, ')
          ..write('message: $message, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, homeId, hour, minute, message, isEnabled, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalCheckinReminder &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.hour == this.hour &&
          other.minute == this.minute &&
          other.message == this.message &&
          other.isEnabled == this.isEnabled &&
          other.createdAt == this.createdAt);
}

class LocalCheckinRemindersCompanion
    extends UpdateCompanion<LocalCheckinReminder> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<int> hour;
  final Value<int> minute;
  final Value<String> message;
  final Value<bool> isEnabled;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const LocalCheckinRemindersCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.hour = const Value.absent(),
    this.minute = const Value.absent(),
    this.message = const Value.absent(),
    this.isEnabled = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalCheckinRemindersCompanion.insert({
    required String id,
    required String homeId,
    required int hour,
    required int minute,
    required String message,
    this.isEnabled = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       hour = Value(hour),
       minute = Value(minute),
       message = Value(message),
       createdAt = Value(createdAt);
  static Insertable<LocalCheckinReminder> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<int>? hour,
    Expression<int>? minute,
    Expression<String>? message,
    Expression<bool>? isEnabled,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (hour != null) 'hour': hour,
      if (minute != null) 'minute': minute,
      if (message != null) 'message': message,
      if (isEnabled != null) 'is_enabled': isEnabled,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalCheckinRemindersCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<int>? hour,
    Value<int>? minute,
    Value<String>? message,
    Value<bool>? isEnabled,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return LocalCheckinRemindersCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      message: message ?? this.message,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (hour.present) {
      map['hour'] = Variable<int>(hour.value);
    }
    if (minute.present) {
      map['minute'] = Variable<int>(minute.value);
    }
    if (message.present) {
      map['message'] = Variable<String>(message.value);
    }
    if (isEnabled.present) {
      map['is_enabled'] = Variable<bool>(isEnabled.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalCheckinRemindersCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('hour: $hour, ')
          ..write('minute: $minute, ')
          ..write('message: $message, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalPetsTable extends LocalPets
    with TableInfo<$LocalPetsTable, LocalPet> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalPetsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isArchivedMeta = const VerificationMeta(
    'isArchived',
  );
  @override
  late final GeneratedColumn<bool> isArchived = GeneratedColumn<bool>(
    'is_archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    name,
    createdAt,
    createdBy,
    isArchived,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_pets';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalPet> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('is_archived')) {
      context.handle(
        _isArchivedMeta,
        isArchived.isAcceptableOrUnknown(data['is_archived']!, _isArchivedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalPet map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalPet(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      isArchived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_archived'],
      )!,
    );
  }

  @override
  $LocalPetsTable createAlias(String alias) {
    return $LocalPetsTable(attachedDatabase, alias);
  }
}

class LocalPet extends DataClass implements Insertable<LocalPet> {
  final String id;
  final String homeId;
  final String name;
  final DateTime createdAt;
  final String createdBy;
  final bool isArchived;
  const LocalPet({
    required this.id,
    required this.homeId,
    required this.name,
    required this.createdAt,
    required this.createdBy,
    required this.isArchived,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['name'] = Variable<String>(name);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    map['is_archived'] = Variable<bool>(isArchived);
    return map;
  }

  LocalPetsCompanion toCompanion(bool nullToAbsent) {
    return LocalPetsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      name: Value(name),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
      isArchived: Value(isArchived),
    );
  }

  factory LocalPet.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalPet(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      name: serializer.fromJson<String>(json['name']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      isArchived: serializer.fromJson<bool>(json['isArchived']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'name': serializer.toJson<String>(name),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
      'isArchived': serializer.toJson<bool>(isArchived),
    };
  }

  LocalPet copyWith({
    String? id,
    String? homeId,
    String? name,
    DateTime? createdAt,
    String? createdBy,
    bool? isArchived,
  }) => LocalPet(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    name: name ?? this.name,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
    isArchived: isArchived ?? this.isArchived,
  );
  LocalPet copyWithCompanion(LocalPetsCompanion data) {
    return LocalPet(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      name: data.name.present ? data.name.value : this.name,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      isArchived: data.isArchived.present
          ? data.isArchived.value
          : this.isArchived,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalPet(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('isArchived: $isArchived')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, homeId, name, createdAt, createdBy, isArchived);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalPet &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.name == this.name &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy &&
          other.isArchived == this.isArchived);
}

class LocalPetsCompanion extends UpdateCompanion<LocalPet> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> name;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<bool> isArchived;
  final Value<int> rowid;
  const LocalPetsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.name = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.isArchived = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalPetsCompanion.insert({
    required String id,
    required String homeId,
    required String name,
    required DateTime createdAt,
    required String createdBy,
    this.isArchived = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       name = Value(name),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalPet> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? name,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<bool>? isArchived,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (name != null) 'name': name,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (isArchived != null) 'is_archived': isArchived,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalPetsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? name,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<bool>? isArchived,
    Value<int>? rowid,
  }) {
    return LocalPetsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      isArchived: isArchived ?? this.isArchived,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (isArchived.present) {
      map['is_archived'] = Variable<bool>(isArchived.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalPetsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('isArchived: $isArchived, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalPetTagsTable extends LocalPetTags
    with TableInfo<$LocalPetTagsTable, LocalPetTag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalPetTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _petIdMeta = const VerificationMeta('petId');
  @override
  late final GeneratedColumn<String> petId = GeneratedColumn<String>(
    'pet_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordKindMeta = const VerificationMeta(
    'recordKind',
  );
  @override
  late final GeneratedColumn<String> recordKind = GeneratedColumn<String>(
    'record_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordIdMeta = const VerificationMeta(
    'recordId',
  );
  @override
  late final GeneratedColumn<String> recordId = GeneratedColumn<String>(
    'record_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    petId,
    recordKind,
    recordId,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_pet_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalPetTag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('pet_id')) {
      context.handle(
        _petIdMeta,
        petId.isAcceptableOrUnknown(data['pet_id']!, _petIdMeta),
      );
    } else if (isInserting) {
      context.missing(_petIdMeta);
    }
    if (data.containsKey('record_kind')) {
      context.handle(
        _recordKindMeta,
        recordKind.isAcceptableOrUnknown(data['record_kind']!, _recordKindMeta),
      );
    } else if (isInserting) {
      context.missing(_recordKindMeta);
    }
    if (data.containsKey('record_id')) {
      context.handle(
        _recordIdMeta,
        recordId.isAcceptableOrUnknown(data['record_id']!, _recordIdMeta),
      );
    } else if (isInserting) {
      context.missing(_recordIdMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {petId, recordKind, recordId},
  ];
  @override
  LocalPetTag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalPetTag(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      petId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pet_id'],
      )!,
      recordKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}record_kind'],
      )!,
      recordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}record_id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $LocalPetTagsTable createAlias(String alias) {
    return $LocalPetTagsTable(attachedDatabase, alias);
  }
}

class LocalPetTag extends DataClass implements Insertable<LocalPetTag> {
  final String id;
  final String homeId;
  final String petId;
  final String recordKind;
  final String recordId;
  final DateTime createdAt;
  const LocalPetTag({
    required this.id,
    required this.homeId,
    required this.petId,
    required this.recordKind,
    required this.recordId,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['pet_id'] = Variable<String>(petId);
    map['record_kind'] = Variable<String>(recordKind);
    map['record_id'] = Variable<String>(recordId);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  LocalPetTagsCompanion toCompanion(bool nullToAbsent) {
    return LocalPetTagsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      petId: Value(petId),
      recordKind: Value(recordKind),
      recordId: Value(recordId),
      createdAt: Value(createdAt),
    );
  }

  factory LocalPetTag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalPetTag(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      petId: serializer.fromJson<String>(json['petId']),
      recordKind: serializer.fromJson<String>(json['recordKind']),
      recordId: serializer.fromJson<String>(json['recordId']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'petId': serializer.toJson<String>(petId),
      'recordKind': serializer.toJson<String>(recordKind),
      'recordId': serializer.toJson<String>(recordId),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  LocalPetTag copyWith({
    String? id,
    String? homeId,
    String? petId,
    String? recordKind,
    String? recordId,
    DateTime? createdAt,
  }) => LocalPetTag(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    petId: petId ?? this.petId,
    recordKind: recordKind ?? this.recordKind,
    recordId: recordId ?? this.recordId,
    createdAt: createdAt ?? this.createdAt,
  );
  LocalPetTag copyWithCompanion(LocalPetTagsCompanion data) {
    return LocalPetTag(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      petId: data.petId.present ? data.petId.value : this.petId,
      recordKind: data.recordKind.present
          ? data.recordKind.value
          : this.recordKind,
      recordId: data.recordId.present ? data.recordId.value : this.recordId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalPetTag(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('petId: $petId, ')
          ..write('recordKind: $recordKind, ')
          ..write('recordId: $recordId, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, homeId, petId, recordKind, recordId, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalPetTag &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.petId == this.petId &&
          other.recordKind == this.recordKind &&
          other.recordId == this.recordId &&
          other.createdAt == this.createdAt);
}

class LocalPetTagsCompanion extends UpdateCompanion<LocalPetTag> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> petId;
  final Value<String> recordKind;
  final Value<String> recordId;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const LocalPetTagsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.petId = const Value.absent(),
    this.recordKind = const Value.absent(),
    this.recordId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalPetTagsCompanion.insert({
    required String id,
    required String homeId,
    required String petId,
    required String recordKind,
    required String recordId,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       petId = Value(petId),
       recordKind = Value(recordKind),
       recordId = Value(recordId),
       createdAt = Value(createdAt);
  static Insertable<LocalPetTag> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? petId,
    Expression<String>? recordKind,
    Expression<String>? recordId,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (petId != null) 'pet_id': petId,
      if (recordKind != null) 'record_kind': recordKind,
      if (recordId != null) 'record_id': recordId,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalPetTagsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? petId,
    Value<String>? recordKind,
    Value<String>? recordId,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return LocalPetTagsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      petId: petId ?? this.petId,
      recordKind: recordKind ?? this.recordKind,
      recordId: recordId ?? this.recordId,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (petId.present) {
      map['pet_id'] = Variable<String>(petId.value);
    }
    if (recordKind.present) {
      map['record_kind'] = Variable<String>(recordKind.value);
    }
    if (recordId.present) {
      map['record_id'] = Variable<String>(recordId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalPetTagsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('petId: $petId, ')
          ..write('recordKind: $recordKind, ')
          ..write('recordId: $recordId, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalHomeLayoutsTable extends LocalHomeLayouts
    with TableInfo<$LocalHomeLayoutsTable, LocalHomeLayout> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalHomeLayoutsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _memberIdMeta = const VerificationMeta(
    'memberId',
  );
  @override
  late final GeneratedColumn<String> memberId = GeneratedColumn<String>(
    'member_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _layoutJsonMeta = const VerificationMeta(
    'layoutJson',
  );
  @override
  late final GeneratedColumn<String> layoutJson = GeneratedColumn<String>(
    'layout_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    memberId,
    layoutJson,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_home_layouts';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalHomeLayout> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('member_id')) {
      context.handle(
        _memberIdMeta,
        memberId.isAcceptableOrUnknown(data['member_id']!, _memberIdMeta),
      );
    } else if (isInserting) {
      context.missing(_memberIdMeta);
    }
    if (data.containsKey('layout_json')) {
      context.handle(
        _layoutJsonMeta,
        layoutJson.isAcceptableOrUnknown(data['layout_json']!, _layoutJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_layoutJsonMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {homeId, memberId},
  ];
  @override
  LocalHomeLayout map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalHomeLayout(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      memberId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}member_id'],
      )!,
      layoutJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}layout_json'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $LocalHomeLayoutsTable createAlias(String alias) {
    return $LocalHomeLayoutsTable(attachedDatabase, alias);
  }
}

class LocalHomeLayout extends DataClass implements Insertable<LocalHomeLayout> {
  final String id;
  final String homeId;
  final String memberId;
  final String layoutJson;
  final DateTime updatedAt;
  const LocalHomeLayout({
    required this.id,
    required this.homeId,
    required this.memberId,
    required this.layoutJson,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['member_id'] = Variable<String>(memberId);
    map['layout_json'] = Variable<String>(layoutJson);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  LocalHomeLayoutsCompanion toCompanion(bool nullToAbsent) {
    return LocalHomeLayoutsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      memberId: Value(memberId),
      layoutJson: Value(layoutJson),
      updatedAt: Value(updatedAt),
    );
  }

  factory LocalHomeLayout.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalHomeLayout(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      memberId: serializer.fromJson<String>(json['memberId']),
      layoutJson: serializer.fromJson<String>(json['layoutJson']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'memberId': serializer.toJson<String>(memberId),
      'layoutJson': serializer.toJson<String>(layoutJson),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  LocalHomeLayout copyWith({
    String? id,
    String? homeId,
    String? memberId,
    String? layoutJson,
    DateTime? updatedAt,
  }) => LocalHomeLayout(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    memberId: memberId ?? this.memberId,
    layoutJson: layoutJson ?? this.layoutJson,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  LocalHomeLayout copyWithCompanion(LocalHomeLayoutsCompanion data) {
    return LocalHomeLayout(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      memberId: data.memberId.present ? data.memberId.value : this.memberId,
      layoutJson: data.layoutJson.present
          ? data.layoutJson.value
          : this.layoutJson,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalHomeLayout(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('memberId: $memberId, ')
          ..write('layoutJson: $layoutJson, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, homeId, memberId, layoutJson, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalHomeLayout &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.memberId == this.memberId &&
          other.layoutJson == this.layoutJson &&
          other.updatedAt == this.updatedAt);
}

class LocalHomeLayoutsCompanion extends UpdateCompanion<LocalHomeLayout> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> memberId;
  final Value<String> layoutJson;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const LocalHomeLayoutsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.memberId = const Value.absent(),
    this.layoutJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalHomeLayoutsCompanion.insert({
    required String id,
    required String homeId,
    required String memberId,
    required String layoutJson,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       memberId = Value(memberId),
       layoutJson = Value(layoutJson),
       updatedAt = Value(updatedAt);
  static Insertable<LocalHomeLayout> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? memberId,
    Expression<String>? layoutJson,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (memberId != null) 'member_id': memberId,
      if (layoutJson != null) 'layout_json': layoutJson,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalHomeLayoutsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? memberId,
    Value<String>? layoutJson,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return LocalHomeLayoutsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      memberId: memberId ?? this.memberId,
      layoutJson: layoutJson ?? this.layoutJson,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (memberId.present) {
      map['member_id'] = Variable<String>(memberId.value);
    }
    if (layoutJson.present) {
      map['layout_json'] = Variable<String>(layoutJson.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalHomeLayoutsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('memberId: $memberId, ')
          ..write('layoutJson: $layoutJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalBudgetMonthsTable extends LocalBudgetMonths
    with TableInfo<$LocalBudgetMonthsTable, LocalBudgetMonth> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalBudgetMonthsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _monthMeta = const VerificationMeta('month');
  @override
  late final GeneratedColumn<String> month = GeneratedColumn<String>(
    'month',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _totalMeta = const VerificationMeta('total');
  @override
  late final GeneratedColumn<double> total = GeneratedColumn<double>(
    'total',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryJsonMeta = const VerificationMeta(
    'categoryJson',
  );
  @override
  late final GeneratedColumn<String> categoryJson = GeneratedColumn<String>(
    'category_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedByMeta = const VerificationMeta(
    'updatedBy',
  );
  @override
  late final GeneratedColumn<String> updatedBy = GeneratedColumn<String>(
    'updated_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    homeId,
    month,
    total,
    categoryJson,
    updatedAt,
    updatedBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_budget_months';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalBudgetMonth> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('month')) {
      context.handle(
        _monthMeta,
        month.isAcceptableOrUnknown(data['month']!, _monthMeta),
      );
    } else if (isInserting) {
      context.missing(_monthMeta);
    }
    if (data.containsKey('total')) {
      context.handle(
        _totalMeta,
        total.isAcceptableOrUnknown(data['total']!, _totalMeta),
      );
    }
    if (data.containsKey('category_json')) {
      context.handle(
        _categoryJsonMeta,
        categoryJson.isAcceptableOrUnknown(
          data['category_json']!,
          _categoryJsonMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('updated_by')) {
      context.handle(
        _updatedByMeta,
        updatedBy.isAcceptableOrUnknown(data['updated_by']!, _updatedByMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedByMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {homeId, month};
  @override
  LocalBudgetMonth map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalBudgetMonth(
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      month: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}month'],
      )!,
      total: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}total'],
      ),
      categoryJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_json'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      updatedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_by'],
      )!,
    );
  }

  @override
  $LocalBudgetMonthsTable createAlias(String alias) {
    return $LocalBudgetMonthsTable(attachedDatabase, alias);
  }
}

class LocalBudgetMonth extends DataClass
    implements Insertable<LocalBudgetMonth> {
  final String homeId;
  final String month;
  final double? total;
  final String categoryJson;
  final DateTime updatedAt;
  final String updatedBy;
  const LocalBudgetMonth({
    required this.homeId,
    required this.month,
    this.total,
    required this.categoryJson,
    required this.updatedAt,
    required this.updatedBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['home_id'] = Variable<String>(homeId);
    map['month'] = Variable<String>(month);
    if (!nullToAbsent || total != null) {
      map['total'] = Variable<double>(total);
    }
    map['category_json'] = Variable<String>(categoryJson);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    map['updated_by'] = Variable<String>(updatedBy);
    return map;
  }

  LocalBudgetMonthsCompanion toCompanion(bool nullToAbsent) {
    return LocalBudgetMonthsCompanion(
      homeId: Value(homeId),
      month: Value(month),
      total: total == null && nullToAbsent
          ? const Value.absent()
          : Value(total),
      categoryJson: Value(categoryJson),
      updatedAt: Value(updatedAt),
      updatedBy: Value(updatedBy),
    );
  }

  factory LocalBudgetMonth.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalBudgetMonth(
      homeId: serializer.fromJson<String>(json['homeId']),
      month: serializer.fromJson<String>(json['month']),
      total: serializer.fromJson<double?>(json['total']),
      categoryJson: serializer.fromJson<String>(json['categoryJson']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      updatedBy: serializer.fromJson<String>(json['updatedBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'homeId': serializer.toJson<String>(homeId),
      'month': serializer.toJson<String>(month),
      'total': serializer.toJson<double?>(total),
      'categoryJson': serializer.toJson<String>(categoryJson),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'updatedBy': serializer.toJson<String>(updatedBy),
    };
  }

  LocalBudgetMonth copyWith({
    String? homeId,
    String? month,
    Value<double?> total = const Value.absent(),
    String? categoryJson,
    DateTime? updatedAt,
    String? updatedBy,
  }) => LocalBudgetMonth(
    homeId: homeId ?? this.homeId,
    month: month ?? this.month,
    total: total.present ? total.value : this.total,
    categoryJson: categoryJson ?? this.categoryJson,
    updatedAt: updatedAt ?? this.updatedAt,
    updatedBy: updatedBy ?? this.updatedBy,
  );
  LocalBudgetMonth copyWithCompanion(LocalBudgetMonthsCompanion data) {
    return LocalBudgetMonth(
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      month: data.month.present ? data.month.value : this.month,
      total: data.total.present ? data.total.value : this.total,
      categoryJson: data.categoryJson.present
          ? data.categoryJson.value
          : this.categoryJson,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      updatedBy: data.updatedBy.present ? data.updatedBy.value : this.updatedBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalBudgetMonth(')
          ..write('homeId: $homeId, ')
          ..write('month: $month, ')
          ..write('total: $total, ')
          ..write('categoryJson: $categoryJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('updatedBy: $updatedBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(homeId, month, total, categoryJson, updatedAt, updatedBy);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalBudgetMonth &&
          other.homeId == this.homeId &&
          other.month == this.month &&
          other.total == this.total &&
          other.categoryJson == this.categoryJson &&
          other.updatedAt == this.updatedAt &&
          other.updatedBy == this.updatedBy);
}

class LocalBudgetMonthsCompanion extends UpdateCompanion<LocalBudgetMonth> {
  final Value<String> homeId;
  final Value<String> month;
  final Value<double?> total;
  final Value<String> categoryJson;
  final Value<DateTime> updatedAt;
  final Value<String> updatedBy;
  final Value<int> rowid;
  const LocalBudgetMonthsCompanion({
    this.homeId = const Value.absent(),
    this.month = const Value.absent(),
    this.total = const Value.absent(),
    this.categoryJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.updatedBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalBudgetMonthsCompanion.insert({
    required String homeId,
    required String month,
    this.total = const Value.absent(),
    this.categoryJson = const Value.absent(),
    required DateTime updatedAt,
    required String updatedBy,
    this.rowid = const Value.absent(),
  }) : homeId = Value(homeId),
       month = Value(month),
       updatedAt = Value(updatedAt),
       updatedBy = Value(updatedBy);
  static Insertable<LocalBudgetMonth> custom({
    Expression<String>? homeId,
    Expression<String>? month,
    Expression<double>? total,
    Expression<String>? categoryJson,
    Expression<DateTime>? updatedAt,
    Expression<String>? updatedBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (homeId != null) 'home_id': homeId,
      if (month != null) 'month': month,
      if (total != null) 'total': total,
      if (categoryJson != null) 'category_json': categoryJson,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (updatedBy != null) 'updated_by': updatedBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalBudgetMonthsCompanion copyWith({
    Value<String>? homeId,
    Value<String>? month,
    Value<double?>? total,
    Value<String>? categoryJson,
    Value<DateTime>? updatedAt,
    Value<String>? updatedBy,
    Value<int>? rowid,
  }) {
    return LocalBudgetMonthsCompanion(
      homeId: homeId ?? this.homeId,
      month: month ?? this.month,
      total: total ?? this.total,
      categoryJson: categoryJson ?? this.categoryJson,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (month.present) {
      map['month'] = Variable<String>(month.value);
    }
    if (total.present) {
      map['total'] = Variable<double>(total.value);
    }
    if (categoryJson.present) {
      map['category_json'] = Variable<String>(categoryJson.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (updatedBy.present) {
      map['updated_by'] = Variable<String>(updatedBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalBudgetMonthsCompanion(')
          ..write('homeId: $homeId, ')
          ..write('month: $month, ')
          ..write('total: $total, ')
          ..write('categoryJson: $categoryJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('updatedBy: $updatedBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalIncomesTable extends LocalIncomes
    with TableInfo<$LocalIncomesTable, LocalIncome> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalIncomesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _whoUserIdMeta = const VerificationMeta(
    'whoUserId',
  );
  @override
  late final GeneratedColumn<String> whoUserId = GeneratedColumn<String>(
    'who_user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayOfMonthMeta = const VerificationMeta(
    'dayOfMonth',
  );
  @override
  late final GeneratedColumn<int> dayOfMonth = GeneratedColumn<int>(
    'day_of_month',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _markedHowMeta = const VerificationMeta(
    'markedHow',
  );
  @override
  late final GeneratedColumn<String> markedHow = GeneratedColumn<String>(
    'marked_how',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('auto'),
  );
  static const VerificationMeta _startsOnMeta = const VerificationMeta(
    'startsOn',
  );
  @override
  late final GeneratedColumn<String> startsOn = GeneratedColumn<String>(
    'starts_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stoppedOnMeta = const VerificationMeta(
    'stoppedOn',
  );
  @override
  late final GeneratedColumn<String> stoppedOn = GeneratedColumn<String>(
    'stopped_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _receivedOnMeta = const VerificationMeta(
    'receivedOn',
  );
  @override
  late final GeneratedColumn<String> receivedOn = GeneratedColumn<String>(
    'received_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _visibilityMeta = const VerificationMeta(
    'visibility',
  );
  @override
  late final GeneratedColumn<String> visibility = GeneratedColumn<String>(
    'visibility',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('amount'),
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _accountRefMeta = const VerificationMeta(
    'accountRef',
  );
  @override
  late final GeneratedColumn<String> accountRef = GeneratedColumn<String>(
    'account_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _goalRefMeta = const VerificationMeta(
    'goalRef',
  );
  @override
  late final GeneratedColumn<String> goalRef = GeneratedColumn<String>(
    'goal_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedByMeta = const VerificationMeta(
    'updatedBy',
  );
  @override
  late final GeneratedColumn<String> updatedBy = GeneratedColumn<String>(
    'updated_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    name,
    kind,
    category,
    source,
    whoUserId,
    dayOfMonth,
    markedHow,
    startsOn,
    stoppedOn,
    receivedOn,
    visibility,
    note,
    accountRef,
    goalRef,
    createdAt,
    createdBy,
    updatedAt,
    updatedBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_incomes';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalIncome> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('who_user_id')) {
      context.handle(
        _whoUserIdMeta,
        whoUserId.isAcceptableOrUnknown(data['who_user_id']!, _whoUserIdMeta),
      );
    } else if (isInserting) {
      context.missing(_whoUserIdMeta);
    }
    if (data.containsKey('day_of_month')) {
      context.handle(
        _dayOfMonthMeta,
        dayOfMonth.isAcceptableOrUnknown(
          data['day_of_month']!,
          _dayOfMonthMeta,
        ),
      );
    }
    if (data.containsKey('marked_how')) {
      context.handle(
        _markedHowMeta,
        markedHow.isAcceptableOrUnknown(data['marked_how']!, _markedHowMeta),
      );
    }
    if (data.containsKey('starts_on')) {
      context.handle(
        _startsOnMeta,
        startsOn.isAcceptableOrUnknown(data['starts_on']!, _startsOnMeta),
      );
    }
    if (data.containsKey('stopped_on')) {
      context.handle(
        _stoppedOnMeta,
        stoppedOn.isAcceptableOrUnknown(data['stopped_on']!, _stoppedOnMeta),
      );
    }
    if (data.containsKey('received_on')) {
      context.handle(
        _receivedOnMeta,
        receivedOn.isAcceptableOrUnknown(data['received_on']!, _receivedOnMeta),
      );
    }
    if (data.containsKey('visibility')) {
      context.handle(
        _visibilityMeta,
        visibility.isAcceptableOrUnknown(data['visibility']!, _visibilityMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('account_ref')) {
      context.handle(
        _accountRefMeta,
        accountRef.isAcceptableOrUnknown(data['account_ref']!, _accountRefMeta),
      );
    }
    if (data.containsKey('goal_ref')) {
      context.handle(
        _goalRefMeta,
        goalRef.isAcceptableOrUnknown(data['goal_ref']!, _goalRefMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('updated_by')) {
      context.handle(
        _updatedByMeta,
        updatedBy.isAcceptableOrUnknown(data['updated_by']!, _updatedByMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedByMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalIncome map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalIncome(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      whoUserId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}who_user_id'],
      )!,
      dayOfMonth: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}day_of_month'],
      ),
      markedHow: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}marked_how'],
      )!,
      startsOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}starts_on'],
      ),
      stoppedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stopped_on'],
      ),
      receivedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}received_on'],
      ),
      visibility: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}visibility'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      accountRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_ref'],
      ),
      goalRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}goal_ref'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      updatedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_by'],
      )!,
    );
  }

  @override
  $LocalIncomesTable createAlias(String alias) {
    return $LocalIncomesTable(attachedDatabase, alias);
  }
}

class LocalIncome extends DataClass implements Insertable<LocalIncome> {
  final String id;
  final String homeId;
  final String name;
  final String kind;
  final String category;
  final String source;
  final String whoUserId;
  final int? dayOfMonth;
  final String markedHow;
  final String? startsOn;
  final String? stoppedOn;
  final String? receivedOn;
  final String visibility;
  final String? note;
  final String? accountRef;
  final String? goalRef;
  final DateTime createdAt;
  final String createdBy;
  final DateTime updatedAt;
  final String updatedBy;
  const LocalIncome({
    required this.id,
    required this.homeId,
    required this.name,
    required this.kind,
    required this.category,
    required this.source,
    required this.whoUserId,
    this.dayOfMonth,
    required this.markedHow,
    this.startsOn,
    this.stoppedOn,
    this.receivedOn,
    required this.visibility,
    this.note,
    this.accountRef,
    this.goalRef,
    required this.createdAt,
    required this.createdBy,
    required this.updatedAt,
    required this.updatedBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['name'] = Variable<String>(name);
    map['kind'] = Variable<String>(kind);
    map['category'] = Variable<String>(category);
    map['source'] = Variable<String>(source);
    map['who_user_id'] = Variable<String>(whoUserId);
    if (!nullToAbsent || dayOfMonth != null) {
      map['day_of_month'] = Variable<int>(dayOfMonth);
    }
    map['marked_how'] = Variable<String>(markedHow);
    if (!nullToAbsent || startsOn != null) {
      map['starts_on'] = Variable<String>(startsOn);
    }
    if (!nullToAbsent || stoppedOn != null) {
      map['stopped_on'] = Variable<String>(stoppedOn);
    }
    if (!nullToAbsent || receivedOn != null) {
      map['received_on'] = Variable<String>(receivedOn);
    }
    map['visibility'] = Variable<String>(visibility);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    if (!nullToAbsent || accountRef != null) {
      map['account_ref'] = Variable<String>(accountRef);
    }
    if (!nullToAbsent || goalRef != null) {
      map['goal_ref'] = Variable<String>(goalRef);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    map['updated_by'] = Variable<String>(updatedBy);
    return map;
  }

  LocalIncomesCompanion toCompanion(bool nullToAbsent) {
    return LocalIncomesCompanion(
      id: Value(id),
      homeId: Value(homeId),
      name: Value(name),
      kind: Value(kind),
      category: Value(category),
      source: Value(source),
      whoUserId: Value(whoUserId),
      dayOfMonth: dayOfMonth == null && nullToAbsent
          ? const Value.absent()
          : Value(dayOfMonth),
      markedHow: Value(markedHow),
      startsOn: startsOn == null && nullToAbsent
          ? const Value.absent()
          : Value(startsOn),
      stoppedOn: stoppedOn == null && nullToAbsent
          ? const Value.absent()
          : Value(stoppedOn),
      receivedOn: receivedOn == null && nullToAbsent
          ? const Value.absent()
          : Value(receivedOn),
      visibility: Value(visibility),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      accountRef: accountRef == null && nullToAbsent
          ? const Value.absent()
          : Value(accountRef),
      goalRef: goalRef == null && nullToAbsent
          ? const Value.absent()
          : Value(goalRef),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
      updatedAt: Value(updatedAt),
      updatedBy: Value(updatedBy),
    );
  }

  factory LocalIncome.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalIncome(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      name: serializer.fromJson<String>(json['name']),
      kind: serializer.fromJson<String>(json['kind']),
      category: serializer.fromJson<String>(json['category']),
      source: serializer.fromJson<String>(json['source']),
      whoUserId: serializer.fromJson<String>(json['whoUserId']),
      dayOfMonth: serializer.fromJson<int?>(json['dayOfMonth']),
      markedHow: serializer.fromJson<String>(json['markedHow']),
      startsOn: serializer.fromJson<String?>(json['startsOn']),
      stoppedOn: serializer.fromJson<String?>(json['stoppedOn']),
      receivedOn: serializer.fromJson<String?>(json['receivedOn']),
      visibility: serializer.fromJson<String>(json['visibility']),
      note: serializer.fromJson<String?>(json['note']),
      accountRef: serializer.fromJson<String?>(json['accountRef']),
      goalRef: serializer.fromJson<String?>(json['goalRef']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      updatedBy: serializer.fromJson<String>(json['updatedBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'name': serializer.toJson<String>(name),
      'kind': serializer.toJson<String>(kind),
      'category': serializer.toJson<String>(category),
      'source': serializer.toJson<String>(source),
      'whoUserId': serializer.toJson<String>(whoUserId),
      'dayOfMonth': serializer.toJson<int?>(dayOfMonth),
      'markedHow': serializer.toJson<String>(markedHow),
      'startsOn': serializer.toJson<String?>(startsOn),
      'stoppedOn': serializer.toJson<String?>(stoppedOn),
      'receivedOn': serializer.toJson<String?>(receivedOn),
      'visibility': serializer.toJson<String>(visibility),
      'note': serializer.toJson<String?>(note),
      'accountRef': serializer.toJson<String?>(accountRef),
      'goalRef': serializer.toJson<String?>(goalRef),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'updatedBy': serializer.toJson<String>(updatedBy),
    };
  }

  LocalIncome copyWith({
    String? id,
    String? homeId,
    String? name,
    String? kind,
    String? category,
    String? source,
    String? whoUserId,
    Value<int?> dayOfMonth = const Value.absent(),
    String? markedHow,
    Value<String?> startsOn = const Value.absent(),
    Value<String?> stoppedOn = const Value.absent(),
    Value<String?> receivedOn = const Value.absent(),
    String? visibility,
    Value<String?> note = const Value.absent(),
    Value<String?> accountRef = const Value.absent(),
    Value<String?> goalRef = const Value.absent(),
    DateTime? createdAt,
    String? createdBy,
    DateTime? updatedAt,
    String? updatedBy,
  }) => LocalIncome(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    category: category ?? this.category,
    source: source ?? this.source,
    whoUserId: whoUserId ?? this.whoUserId,
    dayOfMonth: dayOfMonth.present ? dayOfMonth.value : this.dayOfMonth,
    markedHow: markedHow ?? this.markedHow,
    startsOn: startsOn.present ? startsOn.value : this.startsOn,
    stoppedOn: stoppedOn.present ? stoppedOn.value : this.stoppedOn,
    receivedOn: receivedOn.present ? receivedOn.value : this.receivedOn,
    visibility: visibility ?? this.visibility,
    note: note.present ? note.value : this.note,
    accountRef: accountRef.present ? accountRef.value : this.accountRef,
    goalRef: goalRef.present ? goalRef.value : this.goalRef,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
    updatedAt: updatedAt ?? this.updatedAt,
    updatedBy: updatedBy ?? this.updatedBy,
  );
  LocalIncome copyWithCompanion(LocalIncomesCompanion data) {
    return LocalIncome(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      name: data.name.present ? data.name.value : this.name,
      kind: data.kind.present ? data.kind.value : this.kind,
      category: data.category.present ? data.category.value : this.category,
      source: data.source.present ? data.source.value : this.source,
      whoUserId: data.whoUserId.present ? data.whoUserId.value : this.whoUserId,
      dayOfMonth: data.dayOfMonth.present
          ? data.dayOfMonth.value
          : this.dayOfMonth,
      markedHow: data.markedHow.present ? data.markedHow.value : this.markedHow,
      startsOn: data.startsOn.present ? data.startsOn.value : this.startsOn,
      stoppedOn: data.stoppedOn.present ? data.stoppedOn.value : this.stoppedOn,
      receivedOn: data.receivedOn.present
          ? data.receivedOn.value
          : this.receivedOn,
      visibility: data.visibility.present
          ? data.visibility.value
          : this.visibility,
      note: data.note.present ? data.note.value : this.note,
      accountRef: data.accountRef.present
          ? data.accountRef.value
          : this.accountRef,
      goalRef: data.goalRef.present ? data.goalRef.value : this.goalRef,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      updatedBy: data.updatedBy.present ? data.updatedBy.value : this.updatedBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalIncome(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('category: $category, ')
          ..write('source: $source, ')
          ..write('whoUserId: $whoUserId, ')
          ..write('dayOfMonth: $dayOfMonth, ')
          ..write('markedHow: $markedHow, ')
          ..write('startsOn: $startsOn, ')
          ..write('stoppedOn: $stoppedOn, ')
          ..write('receivedOn: $receivedOn, ')
          ..write('visibility: $visibility, ')
          ..write('note: $note, ')
          ..write('accountRef: $accountRef, ')
          ..write('goalRef: $goalRef, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('updatedBy: $updatedBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    name,
    kind,
    category,
    source,
    whoUserId,
    dayOfMonth,
    markedHow,
    startsOn,
    stoppedOn,
    receivedOn,
    visibility,
    note,
    accountRef,
    goalRef,
    createdAt,
    createdBy,
    updatedAt,
    updatedBy,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalIncome &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.name == this.name &&
          other.kind == this.kind &&
          other.category == this.category &&
          other.source == this.source &&
          other.whoUserId == this.whoUserId &&
          other.dayOfMonth == this.dayOfMonth &&
          other.markedHow == this.markedHow &&
          other.startsOn == this.startsOn &&
          other.stoppedOn == this.stoppedOn &&
          other.receivedOn == this.receivedOn &&
          other.visibility == this.visibility &&
          other.note == this.note &&
          other.accountRef == this.accountRef &&
          other.goalRef == this.goalRef &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy &&
          other.updatedAt == this.updatedAt &&
          other.updatedBy == this.updatedBy);
}

class LocalIncomesCompanion extends UpdateCompanion<LocalIncome> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> name;
  final Value<String> kind;
  final Value<String> category;
  final Value<String> source;
  final Value<String> whoUserId;
  final Value<int?> dayOfMonth;
  final Value<String> markedHow;
  final Value<String?> startsOn;
  final Value<String?> stoppedOn;
  final Value<String?> receivedOn;
  final Value<String> visibility;
  final Value<String?> note;
  final Value<String?> accountRef;
  final Value<String?> goalRef;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<DateTime> updatedAt;
  final Value<String> updatedBy;
  final Value<int> rowid;
  const LocalIncomesCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.name = const Value.absent(),
    this.kind = const Value.absent(),
    this.category = const Value.absent(),
    this.source = const Value.absent(),
    this.whoUserId = const Value.absent(),
    this.dayOfMonth = const Value.absent(),
    this.markedHow = const Value.absent(),
    this.startsOn = const Value.absent(),
    this.stoppedOn = const Value.absent(),
    this.receivedOn = const Value.absent(),
    this.visibility = const Value.absent(),
    this.note = const Value.absent(),
    this.accountRef = const Value.absent(),
    this.goalRef = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.updatedBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalIncomesCompanion.insert({
    required String id,
    required String homeId,
    required String name,
    required String kind,
    required String category,
    this.source = const Value.absent(),
    required String whoUserId,
    this.dayOfMonth = const Value.absent(),
    this.markedHow = const Value.absent(),
    this.startsOn = const Value.absent(),
    this.stoppedOn = const Value.absent(),
    this.receivedOn = const Value.absent(),
    this.visibility = const Value.absent(),
    this.note = const Value.absent(),
    this.accountRef = const Value.absent(),
    this.goalRef = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    required DateTime updatedAt,
    required String updatedBy,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       name = Value(name),
       kind = Value(kind),
       category = Value(category),
       whoUserId = Value(whoUserId),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy),
       updatedAt = Value(updatedAt),
       updatedBy = Value(updatedBy);
  static Insertable<LocalIncome> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? name,
    Expression<String>? kind,
    Expression<String>? category,
    Expression<String>? source,
    Expression<String>? whoUserId,
    Expression<int>? dayOfMonth,
    Expression<String>? markedHow,
    Expression<String>? startsOn,
    Expression<String>? stoppedOn,
    Expression<String>? receivedOn,
    Expression<String>? visibility,
    Expression<String>? note,
    Expression<String>? accountRef,
    Expression<String>? goalRef,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<DateTime>? updatedAt,
    Expression<String>? updatedBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (name != null) 'name': name,
      if (kind != null) 'kind': kind,
      if (category != null) 'category': category,
      if (source != null) 'source': source,
      if (whoUserId != null) 'who_user_id': whoUserId,
      if (dayOfMonth != null) 'day_of_month': dayOfMonth,
      if (markedHow != null) 'marked_how': markedHow,
      if (startsOn != null) 'starts_on': startsOn,
      if (stoppedOn != null) 'stopped_on': stoppedOn,
      if (receivedOn != null) 'received_on': receivedOn,
      if (visibility != null) 'visibility': visibility,
      if (note != null) 'note': note,
      if (accountRef != null) 'account_ref': accountRef,
      if (goalRef != null) 'goal_ref': goalRef,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (updatedBy != null) 'updated_by': updatedBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalIncomesCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? name,
    Value<String>? kind,
    Value<String>? category,
    Value<String>? source,
    Value<String>? whoUserId,
    Value<int?>? dayOfMonth,
    Value<String>? markedHow,
    Value<String?>? startsOn,
    Value<String?>? stoppedOn,
    Value<String?>? receivedOn,
    Value<String>? visibility,
    Value<String?>? note,
    Value<String?>? accountRef,
    Value<String?>? goalRef,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<DateTime>? updatedAt,
    Value<String>? updatedBy,
    Value<int>? rowid,
  }) {
    return LocalIncomesCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      category: category ?? this.category,
      source: source ?? this.source,
      whoUserId: whoUserId ?? this.whoUserId,
      dayOfMonth: dayOfMonth ?? this.dayOfMonth,
      markedHow: markedHow ?? this.markedHow,
      startsOn: startsOn ?? this.startsOn,
      stoppedOn: stoppedOn ?? this.stoppedOn,
      receivedOn: receivedOn ?? this.receivedOn,
      visibility: visibility ?? this.visibility,
      note: note ?? this.note,
      accountRef: accountRef ?? this.accountRef,
      goalRef: goalRef ?? this.goalRef,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (whoUserId.present) {
      map['who_user_id'] = Variable<String>(whoUserId.value);
    }
    if (dayOfMonth.present) {
      map['day_of_month'] = Variable<int>(dayOfMonth.value);
    }
    if (markedHow.present) {
      map['marked_how'] = Variable<String>(markedHow.value);
    }
    if (startsOn.present) {
      map['starts_on'] = Variable<String>(startsOn.value);
    }
    if (stoppedOn.present) {
      map['stopped_on'] = Variable<String>(stoppedOn.value);
    }
    if (receivedOn.present) {
      map['received_on'] = Variable<String>(receivedOn.value);
    }
    if (visibility.present) {
      map['visibility'] = Variable<String>(visibility.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (accountRef.present) {
      map['account_ref'] = Variable<String>(accountRef.value);
    }
    if (goalRef.present) {
      map['goal_ref'] = Variable<String>(goalRef.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (updatedBy.present) {
      map['updated_by'] = Variable<String>(updatedBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalIncomesCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('category: $category, ')
          ..write('source: $source, ')
          ..write('whoUserId: $whoUserId, ')
          ..write('dayOfMonth: $dayOfMonth, ')
          ..write('markedHow: $markedHow, ')
          ..write('startsOn: $startsOn, ')
          ..write('stoppedOn: $stoppedOn, ')
          ..write('receivedOn: $receivedOn, ')
          ..write('visibility: $visibility, ')
          ..write('note: $note, ')
          ..write('accountRef: $accountRef, ')
          ..write('goalRef: $goalRef, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('updatedBy: $updatedBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalIncomeAmountsTable extends LocalIncomeAmounts
    with TableInfo<$LocalIncomeAmountsTable, LocalIncomeAmount> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalIncomeAmountsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _incomeIdMeta = const VerificationMeta(
    'incomeId',
  );
  @override
  late final GeneratedColumn<String> incomeId = GeneratedColumn<String>(
    'income_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _effectiveFromMeta = const VerificationMeta(
    'effectiveFrom',
  );
  @override
  late final GeneratedColumn<String> effectiveFrom = GeneratedColumn<String>(
    'effective_from',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  @override
  late final GeneratedColumn<double> amount = GeneratedColumn<double>(
    'amount',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedByMeta = const VerificationMeta(
    'updatedBy',
  );
  @override
  late final GeneratedColumn<String> updatedBy = GeneratedColumn<String>(
    'updated_by',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    incomeId,
    effectiveFrom,
    amount,
    updatedAt,
    updatedBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_income_amounts';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalIncomeAmount> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('income_id')) {
      context.handle(
        _incomeIdMeta,
        incomeId.isAcceptableOrUnknown(data['income_id']!, _incomeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_incomeIdMeta);
    }
    if (data.containsKey('effective_from')) {
      context.handle(
        _effectiveFromMeta,
        effectiveFrom.isAcceptableOrUnknown(
          data['effective_from']!,
          _effectiveFromMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_effectiveFromMeta);
    }
    if (data.containsKey('amount')) {
      context.handle(
        _amountMeta,
        amount.isAcceptableOrUnknown(data['amount']!, _amountMeta),
      );
    } else if (isInserting) {
      context.missing(_amountMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    if (data.containsKey('updated_by')) {
      context.handle(
        _updatedByMeta,
        updatedBy.isAcceptableOrUnknown(data['updated_by']!, _updatedByMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {incomeId, effectiveFrom};
  @override
  LocalIncomeAmount map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalIncomeAmount(
      incomeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}income_id'],
      )!,
      effectiveFrom: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}effective_from'],
      )!,
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}amount'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      ),
      updatedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_by'],
      ),
    );
  }

  @override
  $LocalIncomeAmountsTable createAlias(String alias) {
    return $LocalIncomeAmountsTable(attachedDatabase, alias);
  }
}

class LocalIncomeAmount extends DataClass
    implements Insertable<LocalIncomeAmount> {
  final String incomeId;
  final String effectiveFrom;
  final double amount;
  final DateTime? updatedAt;
  final String? updatedBy;
  const LocalIncomeAmount({
    required this.incomeId,
    required this.effectiveFrom,
    required this.amount,
    this.updatedAt,
    this.updatedBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['income_id'] = Variable<String>(incomeId);
    map['effective_from'] = Variable<String>(effectiveFrom);
    map['amount'] = Variable<double>(amount);
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<DateTime>(updatedAt);
    }
    if (!nullToAbsent || updatedBy != null) {
      map['updated_by'] = Variable<String>(updatedBy);
    }
    return map;
  }

  LocalIncomeAmountsCompanion toCompanion(bool nullToAbsent) {
    return LocalIncomeAmountsCompanion(
      incomeId: Value(incomeId),
      effectiveFrom: Value(effectiveFrom),
      amount: Value(amount),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
      updatedBy: updatedBy == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedBy),
    );
  }

  factory LocalIncomeAmount.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalIncomeAmount(
      incomeId: serializer.fromJson<String>(json['incomeId']),
      effectiveFrom: serializer.fromJson<String>(json['effectiveFrom']),
      amount: serializer.fromJson<double>(json['amount']),
      updatedAt: serializer.fromJson<DateTime?>(json['updatedAt']),
      updatedBy: serializer.fromJson<String?>(json['updatedBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'incomeId': serializer.toJson<String>(incomeId),
      'effectiveFrom': serializer.toJson<String>(effectiveFrom),
      'amount': serializer.toJson<double>(amount),
      'updatedAt': serializer.toJson<DateTime?>(updatedAt),
      'updatedBy': serializer.toJson<String?>(updatedBy),
    };
  }

  LocalIncomeAmount copyWith({
    String? incomeId,
    String? effectiveFrom,
    double? amount,
    Value<DateTime?> updatedAt = const Value.absent(),
    Value<String?> updatedBy = const Value.absent(),
  }) => LocalIncomeAmount(
    incomeId: incomeId ?? this.incomeId,
    effectiveFrom: effectiveFrom ?? this.effectiveFrom,
    amount: amount ?? this.amount,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
    updatedBy: updatedBy.present ? updatedBy.value : this.updatedBy,
  );
  LocalIncomeAmount copyWithCompanion(LocalIncomeAmountsCompanion data) {
    return LocalIncomeAmount(
      incomeId: data.incomeId.present ? data.incomeId.value : this.incomeId,
      effectiveFrom: data.effectiveFrom.present
          ? data.effectiveFrom.value
          : this.effectiveFrom,
      amount: data.amount.present ? data.amount.value : this.amount,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      updatedBy: data.updatedBy.present ? data.updatedBy.value : this.updatedBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalIncomeAmount(')
          ..write('incomeId: $incomeId, ')
          ..write('effectiveFrom: $effectiveFrom, ')
          ..write('amount: $amount, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('updatedBy: $updatedBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(incomeId, effectiveFrom, amount, updatedAt, updatedBy);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalIncomeAmount &&
          other.incomeId == this.incomeId &&
          other.effectiveFrom == this.effectiveFrom &&
          other.amount == this.amount &&
          other.updatedAt == this.updatedAt &&
          other.updatedBy == this.updatedBy);
}

class LocalIncomeAmountsCompanion extends UpdateCompanion<LocalIncomeAmount> {
  final Value<String> incomeId;
  final Value<String> effectiveFrom;
  final Value<double> amount;
  final Value<DateTime?> updatedAt;
  final Value<String?> updatedBy;
  final Value<int> rowid;
  const LocalIncomeAmountsCompanion({
    this.incomeId = const Value.absent(),
    this.effectiveFrom = const Value.absent(),
    this.amount = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.updatedBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalIncomeAmountsCompanion.insert({
    required String incomeId,
    required String effectiveFrom,
    required double amount,
    this.updatedAt = const Value.absent(),
    this.updatedBy = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : incomeId = Value(incomeId),
       effectiveFrom = Value(effectiveFrom),
       amount = Value(amount);
  static Insertable<LocalIncomeAmount> custom({
    Expression<String>? incomeId,
    Expression<String>? effectiveFrom,
    Expression<double>? amount,
    Expression<DateTime>? updatedAt,
    Expression<String>? updatedBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (incomeId != null) 'income_id': incomeId,
      if (effectiveFrom != null) 'effective_from': effectiveFrom,
      if (amount != null) 'amount': amount,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (updatedBy != null) 'updated_by': updatedBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalIncomeAmountsCompanion copyWith({
    Value<String>? incomeId,
    Value<String>? effectiveFrom,
    Value<double>? amount,
    Value<DateTime?>? updatedAt,
    Value<String?>? updatedBy,
    Value<int>? rowid,
  }) {
    return LocalIncomeAmountsCompanion(
      incomeId: incomeId ?? this.incomeId,
      effectiveFrom: effectiveFrom ?? this.effectiveFrom,
      amount: amount ?? this.amount,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (incomeId.present) {
      map['income_id'] = Variable<String>(incomeId.value);
    }
    if (effectiveFrom.present) {
      map['effective_from'] = Variable<String>(effectiveFrom.value);
    }
    if (amount.present) {
      map['amount'] = Variable<double>(amount.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (updatedBy.present) {
      map['updated_by'] = Variable<String>(updatedBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalIncomeAmountsCompanion(')
          ..write('incomeId: $incomeId, ')
          ..write('effectiveFrom: $effectiveFrom, ')
          ..write('amount: $amount, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('updatedBy: $updatedBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalIncomeReceiptsTable extends LocalIncomeReceipts
    with TableInfo<$LocalIncomeReceiptsTable, LocalIncomeReceipt> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalIncomeReceiptsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _incomeIdMeta = const VerificationMeta(
    'incomeId',
  );
  @override
  late final GeneratedColumn<String> incomeId = GeneratedColumn<String>(
    'income_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _monthMeta = const VerificationMeta('month');
  @override
  late final GeneratedColumn<String> month = GeneratedColumn<String>(
    'month',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _landedOnMeta = const VerificationMeta(
    'landedOn',
  );
  @override
  late final GeneratedColumn<String> landedOn = GeneratedColumn<String>(
    'landed_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  @override
  late final GeneratedColumn<double> amount = GeneratedColumn<double>(
    'amount',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _markedByMeta = const VerificationMeta(
    'markedBy',
  );
  @override
  late final GeneratedColumn<String> markedBy = GeneratedColumn<String>(
    'marked_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    incomeId,
    month,
    state,
    landedOn,
    amount,
    markedBy,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_income_receipts';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalIncomeReceipt> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('income_id')) {
      context.handle(
        _incomeIdMeta,
        incomeId.isAcceptableOrUnknown(data['income_id']!, _incomeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_incomeIdMeta);
    }
    if (data.containsKey('month')) {
      context.handle(
        _monthMeta,
        month.isAcceptableOrUnknown(data['month']!, _monthMeta),
      );
    } else if (isInserting) {
      context.missing(_monthMeta);
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    } else if (isInserting) {
      context.missing(_stateMeta);
    }
    if (data.containsKey('landed_on')) {
      context.handle(
        _landedOnMeta,
        landedOn.isAcceptableOrUnknown(data['landed_on']!, _landedOnMeta),
      );
    }
    if (data.containsKey('amount')) {
      context.handle(
        _amountMeta,
        amount.isAcceptableOrUnknown(data['amount']!, _amountMeta),
      );
    }
    if (data.containsKey('marked_by')) {
      context.handle(
        _markedByMeta,
        markedBy.isAcceptableOrUnknown(data['marked_by']!, _markedByMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {incomeId, month};
  @override
  LocalIncomeReceipt map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalIncomeReceipt(
      incomeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}income_id'],
      )!,
      month: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}month'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      landedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}landed_on'],
      ),
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}amount'],
      ),
      markedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}marked_by'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      ),
    );
  }

  @override
  $LocalIncomeReceiptsTable createAlias(String alias) {
    return $LocalIncomeReceiptsTable(attachedDatabase, alias);
  }
}

class LocalIncomeReceipt extends DataClass
    implements Insertable<LocalIncomeReceipt> {
  final String incomeId;
  final String month;
  final String state;
  final String? landedOn;
  final double? amount;
  final String markedBy;
  final DateTime? updatedAt;
  const LocalIncomeReceipt({
    required this.incomeId,
    required this.month,
    required this.state,
    this.landedOn,
    this.amount,
    required this.markedBy,
    this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['income_id'] = Variable<String>(incomeId);
    map['month'] = Variable<String>(month);
    map['state'] = Variable<String>(state);
    if (!nullToAbsent || landedOn != null) {
      map['landed_on'] = Variable<String>(landedOn);
    }
    if (!nullToAbsent || amount != null) {
      map['amount'] = Variable<double>(amount);
    }
    map['marked_by'] = Variable<String>(markedBy);
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<DateTime>(updatedAt);
    }
    return map;
  }

  LocalIncomeReceiptsCompanion toCompanion(bool nullToAbsent) {
    return LocalIncomeReceiptsCompanion(
      incomeId: Value(incomeId),
      month: Value(month),
      state: Value(state),
      landedOn: landedOn == null && nullToAbsent
          ? const Value.absent()
          : Value(landedOn),
      amount: amount == null && nullToAbsent
          ? const Value.absent()
          : Value(amount),
      markedBy: Value(markedBy),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
    );
  }

  factory LocalIncomeReceipt.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalIncomeReceipt(
      incomeId: serializer.fromJson<String>(json['incomeId']),
      month: serializer.fromJson<String>(json['month']),
      state: serializer.fromJson<String>(json['state']),
      landedOn: serializer.fromJson<String?>(json['landedOn']),
      amount: serializer.fromJson<double?>(json['amount']),
      markedBy: serializer.fromJson<String>(json['markedBy']),
      updatedAt: serializer.fromJson<DateTime?>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'incomeId': serializer.toJson<String>(incomeId),
      'month': serializer.toJson<String>(month),
      'state': serializer.toJson<String>(state),
      'landedOn': serializer.toJson<String?>(landedOn),
      'amount': serializer.toJson<double?>(amount),
      'markedBy': serializer.toJson<String>(markedBy),
      'updatedAt': serializer.toJson<DateTime?>(updatedAt),
    };
  }

  LocalIncomeReceipt copyWith({
    String? incomeId,
    String? month,
    String? state,
    Value<String?> landedOn = const Value.absent(),
    Value<double?> amount = const Value.absent(),
    String? markedBy,
    Value<DateTime?> updatedAt = const Value.absent(),
  }) => LocalIncomeReceipt(
    incomeId: incomeId ?? this.incomeId,
    month: month ?? this.month,
    state: state ?? this.state,
    landedOn: landedOn.present ? landedOn.value : this.landedOn,
    amount: amount.present ? amount.value : this.amount,
    markedBy: markedBy ?? this.markedBy,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
  );
  LocalIncomeReceipt copyWithCompanion(LocalIncomeReceiptsCompanion data) {
    return LocalIncomeReceipt(
      incomeId: data.incomeId.present ? data.incomeId.value : this.incomeId,
      month: data.month.present ? data.month.value : this.month,
      state: data.state.present ? data.state.value : this.state,
      landedOn: data.landedOn.present ? data.landedOn.value : this.landedOn,
      amount: data.amount.present ? data.amount.value : this.amount,
      markedBy: data.markedBy.present ? data.markedBy.value : this.markedBy,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalIncomeReceipt(')
          ..write('incomeId: $incomeId, ')
          ..write('month: $month, ')
          ..write('state: $state, ')
          ..write('landedOn: $landedOn, ')
          ..write('amount: $amount, ')
          ..write('markedBy: $markedBy, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    incomeId,
    month,
    state,
    landedOn,
    amount,
    markedBy,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalIncomeReceipt &&
          other.incomeId == this.incomeId &&
          other.month == this.month &&
          other.state == this.state &&
          other.landedOn == this.landedOn &&
          other.amount == this.amount &&
          other.markedBy == this.markedBy &&
          other.updatedAt == this.updatedAt);
}

class LocalIncomeReceiptsCompanion extends UpdateCompanion<LocalIncomeReceipt> {
  final Value<String> incomeId;
  final Value<String> month;
  final Value<String> state;
  final Value<String?> landedOn;
  final Value<double?> amount;
  final Value<String> markedBy;
  final Value<DateTime?> updatedAt;
  final Value<int> rowid;
  const LocalIncomeReceiptsCompanion({
    this.incomeId = const Value.absent(),
    this.month = const Value.absent(),
    this.state = const Value.absent(),
    this.landedOn = const Value.absent(),
    this.amount = const Value.absent(),
    this.markedBy = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalIncomeReceiptsCompanion.insert({
    required String incomeId,
    required String month,
    required String state,
    this.landedOn = const Value.absent(),
    this.amount = const Value.absent(),
    this.markedBy = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : incomeId = Value(incomeId),
       month = Value(month),
       state = Value(state);
  static Insertable<LocalIncomeReceipt> custom({
    Expression<String>? incomeId,
    Expression<String>? month,
    Expression<String>? state,
    Expression<String>? landedOn,
    Expression<double>? amount,
    Expression<String>? markedBy,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (incomeId != null) 'income_id': incomeId,
      if (month != null) 'month': month,
      if (state != null) 'state': state,
      if (landedOn != null) 'landed_on': landedOn,
      if (amount != null) 'amount': amount,
      if (markedBy != null) 'marked_by': markedBy,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalIncomeReceiptsCompanion copyWith({
    Value<String>? incomeId,
    Value<String>? month,
    Value<String>? state,
    Value<String?>? landedOn,
    Value<double?>? amount,
    Value<String>? markedBy,
    Value<DateTime?>? updatedAt,
    Value<int>? rowid,
  }) {
    return LocalIncomeReceiptsCompanion(
      incomeId: incomeId ?? this.incomeId,
      month: month ?? this.month,
      state: state ?? this.state,
      landedOn: landedOn ?? this.landedOn,
      amount: amount ?? this.amount,
      markedBy: markedBy ?? this.markedBy,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (incomeId.present) {
      map['income_id'] = Variable<String>(incomeId.value);
    }
    if (month.present) {
      map['month'] = Variable<String>(month.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (landedOn.present) {
      map['landed_on'] = Variable<String>(landedOn.value);
    }
    if (amount.present) {
      map['amount'] = Variable<double>(amount.value);
    }
    if (markedBy.present) {
      map['marked_by'] = Variable<String>(markedBy.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalIncomeReceiptsCompanion(')
          ..write('incomeId: $incomeId, ')
          ..write('month: $month, ')
          ..write('state: $state, ')
          ..write('landedOn: $landedOn, ')
          ..write('amount: $amount, ')
          ..write('markedBy: $markedBy, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalMoneyDateMarksTable extends LocalMoneyDateMarks
    with TableInfo<$LocalMoneyDateMarksTable, LocalMoneyDateMark> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalMoneyDateMarksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _monthMeta = const VerificationMeta('month');
  @override
  late final GeneratedColumn<String> month = GeneratedColumn<String>(
    'month',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seenAtMeta = const VerificationMeta('seenAt');
  @override
  late final GeneratedColumn<DateTime> seenAt = GeneratedColumn<DateTime>(
    'seen_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [homeId, month, userId, seenAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_money_date_marks';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalMoneyDateMark> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('month')) {
      context.handle(
        _monthMeta,
        month.isAcceptableOrUnknown(data['month']!, _monthMeta),
      );
    } else if (isInserting) {
      context.missing(_monthMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('seen_at')) {
      context.handle(
        _seenAtMeta,
        seenAt.isAcceptableOrUnknown(data['seen_at']!, _seenAtMeta),
      );
    } else if (isInserting) {
      context.missing(_seenAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {homeId, month, userId};
  @override
  LocalMoneyDateMark map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalMoneyDateMark(
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      month: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}month'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      seenAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}seen_at'],
      )!,
    );
  }

  @override
  $LocalMoneyDateMarksTable createAlias(String alias) {
    return $LocalMoneyDateMarksTable(attachedDatabase, alias);
  }
}

class LocalMoneyDateMark extends DataClass
    implements Insertable<LocalMoneyDateMark> {
  final String homeId;
  final String month;
  final String userId;
  final DateTime seenAt;
  const LocalMoneyDateMark({
    required this.homeId,
    required this.month,
    required this.userId,
    required this.seenAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['home_id'] = Variable<String>(homeId);
    map['month'] = Variable<String>(month);
    map['user_id'] = Variable<String>(userId);
    map['seen_at'] = Variable<DateTime>(seenAt);
    return map;
  }

  LocalMoneyDateMarksCompanion toCompanion(bool nullToAbsent) {
    return LocalMoneyDateMarksCompanion(
      homeId: Value(homeId),
      month: Value(month),
      userId: Value(userId),
      seenAt: Value(seenAt),
    );
  }

  factory LocalMoneyDateMark.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalMoneyDateMark(
      homeId: serializer.fromJson<String>(json['homeId']),
      month: serializer.fromJson<String>(json['month']),
      userId: serializer.fromJson<String>(json['userId']),
      seenAt: serializer.fromJson<DateTime>(json['seenAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'homeId': serializer.toJson<String>(homeId),
      'month': serializer.toJson<String>(month),
      'userId': serializer.toJson<String>(userId),
      'seenAt': serializer.toJson<DateTime>(seenAt),
    };
  }

  LocalMoneyDateMark copyWith({
    String? homeId,
    String? month,
    String? userId,
    DateTime? seenAt,
  }) => LocalMoneyDateMark(
    homeId: homeId ?? this.homeId,
    month: month ?? this.month,
    userId: userId ?? this.userId,
    seenAt: seenAt ?? this.seenAt,
  );
  LocalMoneyDateMark copyWithCompanion(LocalMoneyDateMarksCompanion data) {
    return LocalMoneyDateMark(
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      month: data.month.present ? data.month.value : this.month,
      userId: data.userId.present ? data.userId.value : this.userId,
      seenAt: data.seenAt.present ? data.seenAt.value : this.seenAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalMoneyDateMark(')
          ..write('homeId: $homeId, ')
          ..write('month: $month, ')
          ..write('userId: $userId, ')
          ..write('seenAt: $seenAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(homeId, month, userId, seenAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalMoneyDateMark &&
          other.homeId == this.homeId &&
          other.month == this.month &&
          other.userId == this.userId &&
          other.seenAt == this.seenAt);
}

class LocalMoneyDateMarksCompanion extends UpdateCompanion<LocalMoneyDateMark> {
  final Value<String> homeId;
  final Value<String> month;
  final Value<String> userId;
  final Value<DateTime> seenAt;
  final Value<int> rowid;
  const LocalMoneyDateMarksCompanion({
    this.homeId = const Value.absent(),
    this.month = const Value.absent(),
    this.userId = const Value.absent(),
    this.seenAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalMoneyDateMarksCompanion.insert({
    required String homeId,
    required String month,
    required String userId,
    required DateTime seenAt,
    this.rowid = const Value.absent(),
  }) : homeId = Value(homeId),
       month = Value(month),
       userId = Value(userId),
       seenAt = Value(seenAt);
  static Insertable<LocalMoneyDateMark> custom({
    Expression<String>? homeId,
    Expression<String>? month,
    Expression<String>? userId,
    Expression<DateTime>? seenAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (homeId != null) 'home_id': homeId,
      if (month != null) 'month': month,
      if (userId != null) 'user_id': userId,
      if (seenAt != null) 'seen_at': seenAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalMoneyDateMarksCompanion copyWith({
    Value<String>? homeId,
    Value<String>? month,
    Value<String>? userId,
    Value<DateTime>? seenAt,
    Value<int>? rowid,
  }) {
    return LocalMoneyDateMarksCompanion(
      homeId: homeId ?? this.homeId,
      month: month ?? this.month,
      userId: userId ?? this.userId,
      seenAt: seenAt ?? this.seenAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (month.present) {
      map['month'] = Variable<String>(month.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (seenAt.present) {
      map['seen_at'] = Variable<DateTime>(seenAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalMoneyDateMarksCompanion(')
          ..write('homeId: $homeId, ')
          ..write('month: $month, ')
          ..write('userId: $userId, ')
          ..write('seenAt: $seenAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalPayAllocationsTable extends LocalPayAllocations
    with TableInfo<$LocalPayAllocationsTable, LocalPayAllocation> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalPayAllocationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _monthMeta = const VerificationMeta('month');
  @override
  late final GeneratedColumn<String> month = GeneratedColumn<String>(
    'month',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _goalRefMeta = const VerificationMeta(
    'goalRef',
  );
  @override
  late final GeneratedColumn<String> goalRef = GeneratedColumn<String>(
    'goal_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _labelMeta = const VerificationMeta('label');
  @override
  late final GeneratedColumn<String> label = GeneratedColumn<String>(
    'label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountPerMonthMeta = const VerificationMeta(
    'amountPerMonth',
  );
  @override
  late final GeneratedColumn<double> amountPerMonth = GeneratedColumn<double>(
    'amount_per_month',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('active'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedByMeta = const VerificationMeta(
    'updatedBy',
  );
  @override
  late final GeneratedColumn<String> updatedBy = GeneratedColumn<String>(
    'updated_by',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    month,
    goalRef,
    label,
    amountPerMonth,
    status,
    createdAt,
    createdBy,
    updatedAt,
    updatedBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_pay_allocations';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalPayAllocation> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('month')) {
      context.handle(
        _monthMeta,
        month.isAcceptableOrUnknown(data['month']!, _monthMeta),
      );
    } else if (isInserting) {
      context.missing(_monthMeta);
    }
    if (data.containsKey('goal_ref')) {
      context.handle(
        _goalRefMeta,
        goalRef.isAcceptableOrUnknown(data['goal_ref']!, _goalRefMeta),
      );
    }
    if (data.containsKey('label')) {
      context.handle(
        _labelMeta,
        label.isAcceptableOrUnknown(data['label']!, _labelMeta),
      );
    } else if (isInserting) {
      context.missing(_labelMeta);
    }
    if (data.containsKey('amount_per_month')) {
      context.handle(
        _amountPerMonthMeta,
        amountPerMonth.isAcceptableOrUnknown(
          data['amount_per_month']!,
          _amountPerMonthMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountPerMonthMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    if (data.containsKey('updated_by')) {
      context.handle(
        _updatedByMeta,
        updatedBy.isAcceptableOrUnknown(data['updated_by']!, _updatedByMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalPayAllocation map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalPayAllocation(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      month: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}month'],
      )!,
      goalRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}goal_ref'],
      ),
      label: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}label'],
      )!,
      amountPerMonth: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}amount_per_month'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      ),
      updatedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_by'],
      ),
    );
  }

  @override
  $LocalPayAllocationsTable createAlias(String alias) {
    return $LocalPayAllocationsTable(attachedDatabase, alias);
  }
}

class LocalPayAllocation extends DataClass
    implements Insertable<LocalPayAllocation> {
  final String id;
  final String homeId;
  final String month;
  final String? goalRef;
  final String label;
  final double amountPerMonth;
  final String status;
  final DateTime createdAt;
  final String createdBy;
  final DateTime? updatedAt;
  final String? updatedBy;
  const LocalPayAllocation({
    required this.id,
    required this.homeId,
    required this.month,
    this.goalRef,
    required this.label,
    required this.amountPerMonth,
    required this.status,
    required this.createdAt,
    required this.createdBy,
    this.updatedAt,
    this.updatedBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['month'] = Variable<String>(month);
    if (!nullToAbsent || goalRef != null) {
      map['goal_ref'] = Variable<String>(goalRef);
    }
    map['label'] = Variable<String>(label);
    map['amount_per_month'] = Variable<double>(amountPerMonth);
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<DateTime>(updatedAt);
    }
    if (!nullToAbsent || updatedBy != null) {
      map['updated_by'] = Variable<String>(updatedBy);
    }
    return map;
  }

  LocalPayAllocationsCompanion toCompanion(bool nullToAbsent) {
    return LocalPayAllocationsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      month: Value(month),
      goalRef: goalRef == null && nullToAbsent
          ? const Value.absent()
          : Value(goalRef),
      label: Value(label),
      amountPerMonth: Value(amountPerMonth),
      status: Value(status),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
      updatedBy: updatedBy == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedBy),
    );
  }

  factory LocalPayAllocation.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalPayAllocation(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      month: serializer.fromJson<String>(json['month']),
      goalRef: serializer.fromJson<String?>(json['goalRef']),
      label: serializer.fromJson<String>(json['label']),
      amountPerMonth: serializer.fromJson<double>(json['amountPerMonth']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      updatedAt: serializer.fromJson<DateTime?>(json['updatedAt']),
      updatedBy: serializer.fromJson<String?>(json['updatedBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'month': serializer.toJson<String>(month),
      'goalRef': serializer.toJson<String?>(goalRef),
      'label': serializer.toJson<String>(label),
      'amountPerMonth': serializer.toJson<double>(amountPerMonth),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
      'updatedAt': serializer.toJson<DateTime?>(updatedAt),
      'updatedBy': serializer.toJson<String?>(updatedBy),
    };
  }

  LocalPayAllocation copyWith({
    String? id,
    String? homeId,
    String? month,
    Value<String?> goalRef = const Value.absent(),
    String? label,
    double? amountPerMonth,
    String? status,
    DateTime? createdAt,
    String? createdBy,
    Value<DateTime?> updatedAt = const Value.absent(),
    Value<String?> updatedBy = const Value.absent(),
  }) => LocalPayAllocation(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    month: month ?? this.month,
    goalRef: goalRef.present ? goalRef.value : this.goalRef,
    label: label ?? this.label,
    amountPerMonth: amountPerMonth ?? this.amountPerMonth,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
    updatedBy: updatedBy.present ? updatedBy.value : this.updatedBy,
  );
  LocalPayAllocation copyWithCompanion(LocalPayAllocationsCompanion data) {
    return LocalPayAllocation(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      month: data.month.present ? data.month.value : this.month,
      goalRef: data.goalRef.present ? data.goalRef.value : this.goalRef,
      label: data.label.present ? data.label.value : this.label,
      amountPerMonth: data.amountPerMonth.present
          ? data.amountPerMonth.value
          : this.amountPerMonth,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      updatedBy: data.updatedBy.present ? data.updatedBy.value : this.updatedBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalPayAllocation(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('month: $month, ')
          ..write('goalRef: $goalRef, ')
          ..write('label: $label, ')
          ..write('amountPerMonth: $amountPerMonth, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('updatedBy: $updatedBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    month,
    goalRef,
    label,
    amountPerMonth,
    status,
    createdAt,
    createdBy,
    updatedAt,
    updatedBy,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalPayAllocation &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.month == this.month &&
          other.goalRef == this.goalRef &&
          other.label == this.label &&
          other.amountPerMonth == this.amountPerMonth &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy &&
          other.updatedAt == this.updatedAt &&
          other.updatedBy == this.updatedBy);
}

class LocalPayAllocationsCompanion extends UpdateCompanion<LocalPayAllocation> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> month;
  final Value<String?> goalRef;
  final Value<String> label;
  final Value<double> amountPerMonth;
  final Value<String> status;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<DateTime?> updatedAt;
  final Value<String?> updatedBy;
  final Value<int> rowid;
  const LocalPayAllocationsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.month = const Value.absent(),
    this.goalRef = const Value.absent(),
    this.label = const Value.absent(),
    this.amountPerMonth = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.updatedBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalPayAllocationsCompanion.insert({
    required String id,
    required String homeId,
    required String month,
    this.goalRef = const Value.absent(),
    required String label,
    required double amountPerMonth,
    this.status = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    this.updatedAt = const Value.absent(),
    this.updatedBy = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       month = Value(month),
       label = Value(label),
       amountPerMonth = Value(amountPerMonth),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalPayAllocation> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? month,
    Expression<String>? goalRef,
    Expression<String>? label,
    Expression<double>? amountPerMonth,
    Expression<String>? status,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<DateTime>? updatedAt,
    Expression<String>? updatedBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (month != null) 'month': month,
      if (goalRef != null) 'goal_ref': goalRef,
      if (label != null) 'label': label,
      if (amountPerMonth != null) 'amount_per_month': amountPerMonth,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (updatedBy != null) 'updated_by': updatedBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalPayAllocationsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? month,
    Value<String?>? goalRef,
    Value<String>? label,
    Value<double>? amountPerMonth,
    Value<String>? status,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<DateTime?>? updatedAt,
    Value<String?>? updatedBy,
    Value<int>? rowid,
  }) {
    return LocalPayAllocationsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      month: month ?? this.month,
      goalRef: goalRef ?? this.goalRef,
      label: label ?? this.label,
      amountPerMonth: amountPerMonth ?? this.amountPerMonth,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (month.present) {
      map['month'] = Variable<String>(month.value);
    }
    if (goalRef.present) {
      map['goal_ref'] = Variable<String>(goalRef.value);
    }
    if (label.present) {
      map['label'] = Variable<String>(label.value);
    }
    if (amountPerMonth.present) {
      map['amount_per_month'] = Variable<double>(amountPerMonth.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (updatedBy.present) {
      map['updated_by'] = Variable<String>(updatedBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalPayAllocationsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('month: $month, ')
          ..write('goalRef: $goalRef, ')
          ..write('label: $label, ')
          ..write('amountPerMonth: $amountPerMonth, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('updatedBy: $updatedBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalCommitmentPaymentsTable extends LocalCommitmentPayments
    with TableInfo<$LocalCommitmentPaymentsTable, LocalCommitmentPayment> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalCommitmentPaymentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subscriptionIdMeta = const VerificationMeta(
    'subscriptionId',
  );
  @override
  late final GeneratedColumn<String> subscriptionId = GeneratedColumn<String>(
    'subscription_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dueOnMeta = const VerificationMeta('dueOn');
  @override
  late final GeneratedColumn<String> dueOn = GeneratedColumn<String>(
    'due_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _paidOnMeta = const VerificationMeta('paidOn');
  @override
  late final GeneratedColumn<String> paidOn = GeneratedColumn<String>(
    'paid_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  @override
  late final GeneratedColumn<double> amount = GeneratedColumn<double>(
    'amount',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _markedByMeta = const VerificationMeta(
    'markedBy',
  );
  @override
  late final GeneratedColumn<String> markedBy = GeneratedColumn<String>(
    'marked_by',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _markedAtMeta = const VerificationMeta(
    'markedAt',
  );
  @override
  late final GeneratedColumn<DateTime> markedAt = GeneratedColumn<DateTime>(
    'marked_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    subscriptionId,
    dueOn,
    state,
    paidOn,
    amount,
    source,
    markedBy,
    markedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_commitment_payments';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalCommitmentPayment> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('subscription_id')) {
      context.handle(
        _subscriptionIdMeta,
        subscriptionId.isAcceptableOrUnknown(
          data['subscription_id']!,
          _subscriptionIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_subscriptionIdMeta);
    }
    if (data.containsKey('due_on')) {
      context.handle(
        _dueOnMeta,
        dueOn.isAcceptableOrUnknown(data['due_on']!, _dueOnMeta),
      );
    } else if (isInserting) {
      context.missing(_dueOnMeta);
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    } else if (isInserting) {
      context.missing(_stateMeta);
    }
    if (data.containsKey('paid_on')) {
      context.handle(
        _paidOnMeta,
        paidOn.isAcceptableOrUnknown(data['paid_on']!, _paidOnMeta),
      );
    }
    if (data.containsKey('amount')) {
      context.handle(
        _amountMeta,
        amount.isAcceptableOrUnknown(data['amount']!, _amountMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('marked_by')) {
      context.handle(
        _markedByMeta,
        markedBy.isAcceptableOrUnknown(data['marked_by']!, _markedByMeta),
      );
    }
    if (data.containsKey('marked_at')) {
      context.handle(
        _markedAtMeta,
        markedAt.isAcceptableOrUnknown(data['marked_at']!, _markedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_markedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {subscriptionId, dueOn},
  ];
  @override
  LocalCommitmentPayment map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalCommitmentPayment(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      subscriptionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subscription_id'],
      )!,
      dueOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_on'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      paidOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paid_on'],
      ),
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}amount'],
      ),
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      markedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}marked_by'],
      ),
      markedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}marked_at'],
      )!,
    );
  }

  @override
  $LocalCommitmentPaymentsTable createAlias(String alias) {
    return $LocalCommitmentPaymentsTable(attachedDatabase, alias);
  }
}

class LocalCommitmentPayment extends DataClass
    implements Insertable<LocalCommitmentPayment> {
  final String id;
  final String subscriptionId;
  final String dueOn;
  final String state;
  final String? paidOn;
  final double? amount;
  final String source;
  final String? markedBy;
  final DateTime markedAt;
  const LocalCommitmentPayment({
    required this.id,
    required this.subscriptionId,
    required this.dueOn,
    required this.state,
    this.paidOn,
    this.amount,
    required this.source,
    this.markedBy,
    required this.markedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['subscription_id'] = Variable<String>(subscriptionId);
    map['due_on'] = Variable<String>(dueOn);
    map['state'] = Variable<String>(state);
    if (!nullToAbsent || paidOn != null) {
      map['paid_on'] = Variable<String>(paidOn);
    }
    if (!nullToAbsent || amount != null) {
      map['amount'] = Variable<double>(amount);
    }
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || markedBy != null) {
      map['marked_by'] = Variable<String>(markedBy);
    }
    map['marked_at'] = Variable<DateTime>(markedAt);
    return map;
  }

  LocalCommitmentPaymentsCompanion toCompanion(bool nullToAbsent) {
    return LocalCommitmentPaymentsCompanion(
      id: Value(id),
      subscriptionId: Value(subscriptionId),
      dueOn: Value(dueOn),
      state: Value(state),
      paidOn: paidOn == null && nullToAbsent
          ? const Value.absent()
          : Value(paidOn),
      amount: amount == null && nullToAbsent
          ? const Value.absent()
          : Value(amount),
      source: Value(source),
      markedBy: markedBy == null && nullToAbsent
          ? const Value.absent()
          : Value(markedBy),
      markedAt: Value(markedAt),
    );
  }

  factory LocalCommitmentPayment.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalCommitmentPayment(
      id: serializer.fromJson<String>(json['id']),
      subscriptionId: serializer.fromJson<String>(json['subscriptionId']),
      dueOn: serializer.fromJson<String>(json['dueOn']),
      state: serializer.fromJson<String>(json['state']),
      paidOn: serializer.fromJson<String?>(json['paidOn']),
      amount: serializer.fromJson<double?>(json['amount']),
      source: serializer.fromJson<String>(json['source']),
      markedBy: serializer.fromJson<String?>(json['markedBy']),
      markedAt: serializer.fromJson<DateTime>(json['markedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'subscriptionId': serializer.toJson<String>(subscriptionId),
      'dueOn': serializer.toJson<String>(dueOn),
      'state': serializer.toJson<String>(state),
      'paidOn': serializer.toJson<String?>(paidOn),
      'amount': serializer.toJson<double?>(amount),
      'source': serializer.toJson<String>(source),
      'markedBy': serializer.toJson<String?>(markedBy),
      'markedAt': serializer.toJson<DateTime>(markedAt),
    };
  }

  LocalCommitmentPayment copyWith({
    String? id,
    String? subscriptionId,
    String? dueOn,
    String? state,
    Value<String?> paidOn = const Value.absent(),
    Value<double?> amount = const Value.absent(),
    String? source,
    Value<String?> markedBy = const Value.absent(),
    DateTime? markedAt,
  }) => LocalCommitmentPayment(
    id: id ?? this.id,
    subscriptionId: subscriptionId ?? this.subscriptionId,
    dueOn: dueOn ?? this.dueOn,
    state: state ?? this.state,
    paidOn: paidOn.present ? paidOn.value : this.paidOn,
    amount: amount.present ? amount.value : this.amount,
    source: source ?? this.source,
    markedBy: markedBy.present ? markedBy.value : this.markedBy,
    markedAt: markedAt ?? this.markedAt,
  );
  LocalCommitmentPayment copyWithCompanion(
    LocalCommitmentPaymentsCompanion data,
  ) {
    return LocalCommitmentPayment(
      id: data.id.present ? data.id.value : this.id,
      subscriptionId: data.subscriptionId.present
          ? data.subscriptionId.value
          : this.subscriptionId,
      dueOn: data.dueOn.present ? data.dueOn.value : this.dueOn,
      state: data.state.present ? data.state.value : this.state,
      paidOn: data.paidOn.present ? data.paidOn.value : this.paidOn,
      amount: data.amount.present ? data.amount.value : this.amount,
      source: data.source.present ? data.source.value : this.source,
      markedBy: data.markedBy.present ? data.markedBy.value : this.markedBy,
      markedAt: data.markedAt.present ? data.markedAt.value : this.markedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalCommitmentPayment(')
          ..write('id: $id, ')
          ..write('subscriptionId: $subscriptionId, ')
          ..write('dueOn: $dueOn, ')
          ..write('state: $state, ')
          ..write('paidOn: $paidOn, ')
          ..write('amount: $amount, ')
          ..write('source: $source, ')
          ..write('markedBy: $markedBy, ')
          ..write('markedAt: $markedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    subscriptionId,
    dueOn,
    state,
    paidOn,
    amount,
    source,
    markedBy,
    markedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalCommitmentPayment &&
          other.id == this.id &&
          other.subscriptionId == this.subscriptionId &&
          other.dueOn == this.dueOn &&
          other.state == this.state &&
          other.paidOn == this.paidOn &&
          other.amount == this.amount &&
          other.source == this.source &&
          other.markedBy == this.markedBy &&
          other.markedAt == this.markedAt);
}

class LocalCommitmentPaymentsCompanion
    extends UpdateCompanion<LocalCommitmentPayment> {
  final Value<String> id;
  final Value<String> subscriptionId;
  final Value<String> dueOn;
  final Value<String> state;
  final Value<String?> paidOn;
  final Value<double?> amount;
  final Value<String> source;
  final Value<String?> markedBy;
  final Value<DateTime> markedAt;
  final Value<int> rowid;
  const LocalCommitmentPaymentsCompanion({
    this.id = const Value.absent(),
    this.subscriptionId = const Value.absent(),
    this.dueOn = const Value.absent(),
    this.state = const Value.absent(),
    this.paidOn = const Value.absent(),
    this.amount = const Value.absent(),
    this.source = const Value.absent(),
    this.markedBy = const Value.absent(),
    this.markedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalCommitmentPaymentsCompanion.insert({
    required String id,
    required String subscriptionId,
    required String dueOn,
    required String state,
    this.paidOn = const Value.absent(),
    this.amount = const Value.absent(),
    required String source,
    this.markedBy = const Value.absent(),
    required DateTime markedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       subscriptionId = Value(subscriptionId),
       dueOn = Value(dueOn),
       state = Value(state),
       source = Value(source),
       markedAt = Value(markedAt);
  static Insertable<LocalCommitmentPayment> custom({
    Expression<String>? id,
    Expression<String>? subscriptionId,
    Expression<String>? dueOn,
    Expression<String>? state,
    Expression<String>? paidOn,
    Expression<double>? amount,
    Expression<String>? source,
    Expression<String>? markedBy,
    Expression<DateTime>? markedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (subscriptionId != null) 'subscription_id': subscriptionId,
      if (dueOn != null) 'due_on': dueOn,
      if (state != null) 'state': state,
      if (paidOn != null) 'paid_on': paidOn,
      if (amount != null) 'amount': amount,
      if (source != null) 'source': source,
      if (markedBy != null) 'marked_by': markedBy,
      if (markedAt != null) 'marked_at': markedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalCommitmentPaymentsCompanion copyWith({
    Value<String>? id,
    Value<String>? subscriptionId,
    Value<String>? dueOn,
    Value<String>? state,
    Value<String?>? paidOn,
    Value<double?>? amount,
    Value<String>? source,
    Value<String?>? markedBy,
    Value<DateTime>? markedAt,
    Value<int>? rowid,
  }) {
    return LocalCommitmentPaymentsCompanion(
      id: id ?? this.id,
      subscriptionId: subscriptionId ?? this.subscriptionId,
      dueOn: dueOn ?? this.dueOn,
      state: state ?? this.state,
      paidOn: paidOn ?? this.paidOn,
      amount: amount ?? this.amount,
      source: source ?? this.source,
      markedBy: markedBy ?? this.markedBy,
      markedAt: markedAt ?? this.markedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (subscriptionId.present) {
      map['subscription_id'] = Variable<String>(subscriptionId.value);
    }
    if (dueOn.present) {
      map['due_on'] = Variable<String>(dueOn.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (paidOn.present) {
      map['paid_on'] = Variable<String>(paidOn.value);
    }
    if (amount.present) {
      map['amount'] = Variable<double>(amount.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (markedBy.present) {
      map['marked_by'] = Variable<String>(markedBy.value);
    }
    if (markedAt.present) {
      map['marked_at'] = Variable<DateTime>(markedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalCommitmentPaymentsCompanion(')
          ..write('id: $id, ')
          ..write('subscriptionId: $subscriptionId, ')
          ..write('dueOn: $dueOn, ')
          ..write('state: $state, ')
          ..write('paidOn: $paidOn, ')
          ..write('amount: $amount, ')
          ..write('source: $source, ')
          ..write('markedBy: $markedBy, ')
          ..write('markedAt: $markedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalAccountsTable extends LocalAccounts
    with TableInfo<$LocalAccountsTable, LocalAccount> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalAccountsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nicknameMeta = const VerificationMeta(
    'nickname',
  );
  @override
  late final GeneratedColumn<String> nickname = GeneratedColumn<String>(
    'nickname',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _last4Meta = const VerificationMeta('last4');
  @override
  late final GeneratedColumn<String> last4 = GeneratedColumn<String>(
    'last4',
    aliasedName,
    false,
    check: () =>
        const CustomExpression<bool>("last4 GLOB '[0-9][0-9][0-9][0-9]'"),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerUserIdMeta = const VerificationMeta(
    'ownerUserId',
  );
  @override
  late final GeneratedColumn<String> ownerUserId = GeneratedColumn<String>(
    'owner_user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statementDayMeta = const VerificationMeta(
    'statementDay',
  );
  @override
  late final GeneratedColumn<int> statementDay = GeneratedColumn<int>(
    'statement_day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueDayMeta = const VerificationMeta('dueDay');
  @override
  late final GeneratedColumn<int> dueDay = GeneratedColumn<int>(
    'due_day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _topUpDayMeta = const VerificationMeta(
    'topUpDay',
  );
  @override
  late final GeneratedColumn<int> topUpDay = GeneratedColumn<int>(
    'top_up_day',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(28),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _closedAtMeta = const VerificationMeta(
    'closedAt',
  );
  @override
  late final GeneratedColumn<DateTime> closedAt = GeneratedColumn<DateTime>(
    'closed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    kind,
    nickname,
    last4,
    ownerUserId,
    statementDay,
    dueDay,
    topUpDay,
    createdAt,
    createdBy,
    updatedAt,
    closedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_accounts';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalAccount> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('nickname')) {
      context.handle(
        _nicknameMeta,
        nickname.isAcceptableOrUnknown(data['nickname']!, _nicknameMeta),
      );
    } else if (isInserting) {
      context.missing(_nicknameMeta);
    }
    if (data.containsKey('last4')) {
      context.handle(
        _last4Meta,
        last4.isAcceptableOrUnknown(data['last4']!, _last4Meta),
      );
    } else if (isInserting) {
      context.missing(_last4Meta);
    }
    if (data.containsKey('owner_user_id')) {
      context.handle(
        _ownerUserIdMeta,
        ownerUserId.isAcceptableOrUnknown(
          data['owner_user_id']!,
          _ownerUserIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_ownerUserIdMeta);
    }
    if (data.containsKey('statement_day')) {
      context.handle(
        _statementDayMeta,
        statementDay.isAcceptableOrUnknown(
          data['statement_day']!,
          _statementDayMeta,
        ),
      );
    }
    if (data.containsKey('due_day')) {
      context.handle(
        _dueDayMeta,
        dueDay.isAcceptableOrUnknown(data['due_day']!, _dueDayMeta),
      );
    }
    if (data.containsKey('top_up_day')) {
      context.handle(
        _topUpDayMeta,
        topUpDay.isAcceptableOrUnknown(data['top_up_day']!, _topUpDayMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('closed_at')) {
      context.handle(
        _closedAtMeta,
        closedAt.isAcceptableOrUnknown(data['closed_at']!, _closedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalAccount map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalAccount(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      nickname: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nickname'],
      )!,
      last4: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last4'],
      )!,
      ownerUserId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_user_id'],
      )!,
      statementDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}statement_day'],
      ),
      dueDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}due_day'],
      ),
      topUpDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}top_up_day'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      closedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}closed_at'],
      ),
    );
  }

  @override
  $LocalAccountsTable createAlias(String alias) {
    return $LocalAccountsTable(attachedDatabase, alias);
  }
}

class LocalAccount extends DataClass implements Insertable<LocalAccount> {
  final String id;
  final String homeId;
  final String kind;
  final String nickname;
  final String last4;
  final String ownerUserId;
  final int? statementDay;
  final int? dueDay;
  final int topUpDay;
  final DateTime createdAt;
  final String createdBy;
  final DateTime updatedAt;
  final DateTime? closedAt;
  const LocalAccount({
    required this.id,
    required this.homeId,
    required this.kind,
    required this.nickname,
    required this.last4,
    required this.ownerUserId,
    this.statementDay,
    this.dueDay,
    required this.topUpDay,
    required this.createdAt,
    required this.createdBy,
    required this.updatedAt,
    this.closedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['kind'] = Variable<String>(kind);
    map['nickname'] = Variable<String>(nickname);
    map['last4'] = Variable<String>(last4);
    map['owner_user_id'] = Variable<String>(ownerUserId);
    if (!nullToAbsent || statementDay != null) {
      map['statement_day'] = Variable<int>(statementDay);
    }
    if (!nullToAbsent || dueDay != null) {
      map['due_day'] = Variable<int>(dueDay);
    }
    map['top_up_day'] = Variable<int>(topUpDay);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || closedAt != null) {
      map['closed_at'] = Variable<DateTime>(closedAt);
    }
    return map;
  }

  LocalAccountsCompanion toCompanion(bool nullToAbsent) {
    return LocalAccountsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      kind: Value(kind),
      nickname: Value(nickname),
      last4: Value(last4),
      ownerUserId: Value(ownerUserId),
      statementDay: statementDay == null && nullToAbsent
          ? const Value.absent()
          : Value(statementDay),
      dueDay: dueDay == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDay),
      topUpDay: Value(topUpDay),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
      updatedAt: Value(updatedAt),
      closedAt: closedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(closedAt),
    );
  }

  factory LocalAccount.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalAccount(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      kind: serializer.fromJson<String>(json['kind']),
      nickname: serializer.fromJson<String>(json['nickname']),
      last4: serializer.fromJson<String>(json['last4']),
      ownerUserId: serializer.fromJson<String>(json['ownerUserId']),
      statementDay: serializer.fromJson<int?>(json['statementDay']),
      dueDay: serializer.fromJson<int?>(json['dueDay']),
      topUpDay: serializer.fromJson<int>(json['topUpDay']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      closedAt: serializer.fromJson<DateTime?>(json['closedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'kind': serializer.toJson<String>(kind),
      'nickname': serializer.toJson<String>(nickname),
      'last4': serializer.toJson<String>(last4),
      'ownerUserId': serializer.toJson<String>(ownerUserId),
      'statementDay': serializer.toJson<int?>(statementDay),
      'dueDay': serializer.toJson<int?>(dueDay),
      'topUpDay': serializer.toJson<int>(topUpDay),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'closedAt': serializer.toJson<DateTime?>(closedAt),
    };
  }

  LocalAccount copyWith({
    String? id,
    String? homeId,
    String? kind,
    String? nickname,
    String? last4,
    String? ownerUserId,
    Value<int?> statementDay = const Value.absent(),
    Value<int?> dueDay = const Value.absent(),
    int? topUpDay,
    DateTime? createdAt,
    String? createdBy,
    DateTime? updatedAt,
    Value<DateTime?> closedAt = const Value.absent(),
  }) => LocalAccount(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    kind: kind ?? this.kind,
    nickname: nickname ?? this.nickname,
    last4: last4 ?? this.last4,
    ownerUserId: ownerUserId ?? this.ownerUserId,
    statementDay: statementDay.present ? statementDay.value : this.statementDay,
    dueDay: dueDay.present ? dueDay.value : this.dueDay,
    topUpDay: topUpDay ?? this.topUpDay,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
    updatedAt: updatedAt ?? this.updatedAt,
    closedAt: closedAt.present ? closedAt.value : this.closedAt,
  );
  LocalAccount copyWithCompanion(LocalAccountsCompanion data) {
    return LocalAccount(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      kind: data.kind.present ? data.kind.value : this.kind,
      nickname: data.nickname.present ? data.nickname.value : this.nickname,
      last4: data.last4.present ? data.last4.value : this.last4,
      ownerUserId: data.ownerUserId.present
          ? data.ownerUserId.value
          : this.ownerUserId,
      statementDay: data.statementDay.present
          ? data.statementDay.value
          : this.statementDay,
      dueDay: data.dueDay.present ? data.dueDay.value : this.dueDay,
      topUpDay: data.topUpDay.present ? data.topUpDay.value : this.topUpDay,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      closedAt: data.closedAt.present ? data.closedAt.value : this.closedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalAccount(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('kind: $kind, ')
          ..write('nickname: $nickname, ')
          ..write('last4: $last4, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('statementDay: $statementDay, ')
          ..write('dueDay: $dueDay, ')
          ..write('topUpDay: $topUpDay, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('closedAt: $closedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    kind,
    nickname,
    last4,
    ownerUserId,
    statementDay,
    dueDay,
    topUpDay,
    createdAt,
    createdBy,
    updatedAt,
    closedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalAccount &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.kind == this.kind &&
          other.nickname == this.nickname &&
          other.last4 == this.last4 &&
          other.ownerUserId == this.ownerUserId &&
          other.statementDay == this.statementDay &&
          other.dueDay == this.dueDay &&
          other.topUpDay == this.topUpDay &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy &&
          other.updatedAt == this.updatedAt &&
          other.closedAt == this.closedAt);
}

class LocalAccountsCompanion extends UpdateCompanion<LocalAccount> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> kind;
  final Value<String> nickname;
  final Value<String> last4;
  final Value<String> ownerUserId;
  final Value<int?> statementDay;
  final Value<int?> dueDay;
  final Value<int> topUpDay;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> closedAt;
  final Value<int> rowid;
  const LocalAccountsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.kind = const Value.absent(),
    this.nickname = const Value.absent(),
    this.last4 = const Value.absent(),
    this.ownerUserId = const Value.absent(),
    this.statementDay = const Value.absent(),
    this.dueDay = const Value.absent(),
    this.topUpDay = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.closedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalAccountsCompanion.insert({
    required String id,
    required String homeId,
    required String kind,
    required String nickname,
    required String last4,
    required String ownerUserId,
    this.statementDay = const Value.absent(),
    this.dueDay = const Value.absent(),
    this.topUpDay = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    required DateTime updatedAt,
    this.closedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       kind = Value(kind),
       nickname = Value(nickname),
       last4 = Value(last4),
       ownerUserId = Value(ownerUserId),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy),
       updatedAt = Value(updatedAt);
  static Insertable<LocalAccount> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? kind,
    Expression<String>? nickname,
    Expression<String>? last4,
    Expression<String>? ownerUserId,
    Expression<int>? statementDay,
    Expression<int>? dueDay,
    Expression<int>? topUpDay,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? closedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (kind != null) 'kind': kind,
      if (nickname != null) 'nickname': nickname,
      if (last4 != null) 'last4': last4,
      if (ownerUserId != null) 'owner_user_id': ownerUserId,
      if (statementDay != null) 'statement_day': statementDay,
      if (dueDay != null) 'due_day': dueDay,
      if (topUpDay != null) 'top_up_day': topUpDay,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (closedAt != null) 'closed_at': closedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalAccountsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? kind,
    Value<String>? nickname,
    Value<String>? last4,
    Value<String>? ownerUserId,
    Value<int?>? statementDay,
    Value<int?>? dueDay,
    Value<int>? topUpDay,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? closedAt,
    Value<int>? rowid,
  }) {
    return LocalAccountsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      kind: kind ?? this.kind,
      nickname: nickname ?? this.nickname,
      last4: last4 ?? this.last4,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      statementDay: statementDay ?? this.statementDay,
      dueDay: dueDay ?? this.dueDay,
      topUpDay: topUpDay ?? this.topUpDay,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      updatedAt: updatedAt ?? this.updatedAt,
      closedAt: closedAt ?? this.closedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (nickname.present) {
      map['nickname'] = Variable<String>(nickname.value);
    }
    if (last4.present) {
      map['last4'] = Variable<String>(last4.value);
    }
    if (ownerUserId.present) {
      map['owner_user_id'] = Variable<String>(ownerUserId.value);
    }
    if (statementDay.present) {
      map['statement_day'] = Variable<int>(statementDay.value);
    }
    if (dueDay.present) {
      map['due_day'] = Variable<int>(dueDay.value);
    }
    if (topUpDay.present) {
      map['top_up_day'] = Variable<int>(topUpDay.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (closedAt.present) {
      map['closed_at'] = Variable<DateTime>(closedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalAccountsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('kind: $kind, ')
          ..write('nickname: $nickname, ')
          ..write('last4: $last4, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('statementDay: $statementDay, ')
          ..write('dueDay: $dueDay, ')
          ..write('topUpDay: $topUpDay, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('closedAt: $closedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalStatementChecksTable extends LocalStatementChecks
    with TableInfo<$LocalStatementChecksTable, LocalStatementCheck> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalStatementChecksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statementOnMeta = const VerificationMeta(
    'statementOn',
  );
  @override
  late final GeneratedColumn<String> statementOn = GeneratedColumn<String>(
    'statement_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cycleFromMeta = const VerificationMeta(
    'cycleFrom',
  );
  @override
  late final GeneratedColumn<String> cycleFrom = GeneratedColumn<String>(
    'cycle_from',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cycleToMeta = const VerificationMeta(
    'cycleTo',
  );
  @override
  late final GeneratedColumn<String> cycleTo = GeneratedColumn<String>(
    'cycle_to',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coveTotalMeta = const VerificationMeta(
    'coveTotal',
  );
  @override
  late final GeneratedColumn<double> coveTotal = GeneratedColumn<double>(
    'cove_total',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _spendCountMeta = const VerificationMeta(
    'spendCount',
  );
  @override
  late final GeneratedColumn<int> spendCount = GeneratedColumn<int>(
    'spend_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _emiCountMeta = const VerificationMeta(
    'emiCount',
  );
  @override
  late final GeneratedColumn<int> emiCount = GeneratedColumn<int>(
    'emi_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _resultMeta = const VerificationMeta('result');
  @override
  late final GeneratedColumn<String> result = GeneratedColumn<String>(
    'result',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _checkedAtMeta = const VerificationMeta(
    'checkedAt',
  );
  @override
  late final GeneratedColumn<DateTime> checkedAt = GeneratedColumn<DateTime>(
    'checked_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _checkedByMeta = const VerificationMeta(
    'checkedBy',
  );
  @override
  late final GeneratedColumn<String> checkedBy = GeneratedColumn<String>(
    'checked_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    accountId,
    statementOn,
    cycleFrom,
    cycleTo,
    coveTotal,
    spendCount,
    emiCount,
    result,
    checkedAt,
    checkedBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_statement_checks';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalStatementCheck> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('statement_on')) {
      context.handle(
        _statementOnMeta,
        statementOn.isAcceptableOrUnknown(
          data['statement_on']!,
          _statementOnMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_statementOnMeta);
    }
    if (data.containsKey('cycle_from')) {
      context.handle(
        _cycleFromMeta,
        cycleFrom.isAcceptableOrUnknown(data['cycle_from']!, _cycleFromMeta),
      );
    } else if (isInserting) {
      context.missing(_cycleFromMeta);
    }
    if (data.containsKey('cycle_to')) {
      context.handle(
        _cycleToMeta,
        cycleTo.isAcceptableOrUnknown(data['cycle_to']!, _cycleToMeta),
      );
    } else if (isInserting) {
      context.missing(_cycleToMeta);
    }
    if (data.containsKey('cove_total')) {
      context.handle(
        _coveTotalMeta,
        coveTotal.isAcceptableOrUnknown(data['cove_total']!, _coveTotalMeta),
      );
    } else if (isInserting) {
      context.missing(_coveTotalMeta);
    }
    if (data.containsKey('spend_count')) {
      context.handle(
        _spendCountMeta,
        spendCount.isAcceptableOrUnknown(data['spend_count']!, _spendCountMeta),
      );
    } else if (isInserting) {
      context.missing(_spendCountMeta);
    }
    if (data.containsKey('emi_count')) {
      context.handle(
        _emiCountMeta,
        emiCount.isAcceptableOrUnknown(data['emi_count']!, _emiCountMeta),
      );
    } else if (isInserting) {
      context.missing(_emiCountMeta);
    }
    if (data.containsKey('result')) {
      context.handle(
        _resultMeta,
        result.isAcceptableOrUnknown(data['result']!, _resultMeta),
      );
    } else if (isInserting) {
      context.missing(_resultMeta);
    }
    if (data.containsKey('checked_at')) {
      context.handle(
        _checkedAtMeta,
        checkedAt.isAcceptableOrUnknown(data['checked_at']!, _checkedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_checkedAtMeta);
    }
    if (data.containsKey('checked_by')) {
      context.handle(
        _checkedByMeta,
        checkedBy.isAcceptableOrUnknown(data['checked_by']!, _checkedByMeta),
      );
    } else if (isInserting) {
      context.missing(_checkedByMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {accountId, statementOn},
  ];
  @override
  LocalStatementCheck map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalStatementCheck(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      statementOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}statement_on'],
      )!,
      cycleFrom: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cycle_from'],
      )!,
      cycleTo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cycle_to'],
      )!,
      coveTotal: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}cove_total'],
      )!,
      spendCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}spend_count'],
      )!,
      emiCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}emi_count'],
      )!,
      result: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}result'],
      )!,
      checkedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}checked_at'],
      )!,
      checkedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}checked_by'],
      )!,
    );
  }

  @override
  $LocalStatementChecksTable createAlias(String alias) {
    return $LocalStatementChecksTable(attachedDatabase, alias);
  }
}

class LocalStatementCheck extends DataClass
    implements Insertable<LocalStatementCheck> {
  final String id;
  final String accountId;
  final String statementOn;
  final String cycleFrom;
  final String cycleTo;
  final double coveTotal;
  final int spendCount;
  final int emiCount;
  final String result;
  final DateTime checkedAt;
  final String checkedBy;
  const LocalStatementCheck({
    required this.id,
    required this.accountId,
    required this.statementOn,
    required this.cycleFrom,
    required this.cycleTo,
    required this.coveTotal,
    required this.spendCount,
    required this.emiCount,
    required this.result,
    required this.checkedAt,
    required this.checkedBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['account_id'] = Variable<String>(accountId);
    map['statement_on'] = Variable<String>(statementOn);
    map['cycle_from'] = Variable<String>(cycleFrom);
    map['cycle_to'] = Variable<String>(cycleTo);
    map['cove_total'] = Variable<double>(coveTotal);
    map['spend_count'] = Variable<int>(spendCount);
    map['emi_count'] = Variable<int>(emiCount);
    map['result'] = Variable<String>(result);
    map['checked_at'] = Variable<DateTime>(checkedAt);
    map['checked_by'] = Variable<String>(checkedBy);
    return map;
  }

  LocalStatementChecksCompanion toCompanion(bool nullToAbsent) {
    return LocalStatementChecksCompanion(
      id: Value(id),
      accountId: Value(accountId),
      statementOn: Value(statementOn),
      cycleFrom: Value(cycleFrom),
      cycleTo: Value(cycleTo),
      coveTotal: Value(coveTotal),
      spendCount: Value(spendCount),
      emiCount: Value(emiCount),
      result: Value(result),
      checkedAt: Value(checkedAt),
      checkedBy: Value(checkedBy),
    );
  }

  factory LocalStatementCheck.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalStatementCheck(
      id: serializer.fromJson<String>(json['id']),
      accountId: serializer.fromJson<String>(json['accountId']),
      statementOn: serializer.fromJson<String>(json['statementOn']),
      cycleFrom: serializer.fromJson<String>(json['cycleFrom']),
      cycleTo: serializer.fromJson<String>(json['cycleTo']),
      coveTotal: serializer.fromJson<double>(json['coveTotal']),
      spendCount: serializer.fromJson<int>(json['spendCount']),
      emiCount: serializer.fromJson<int>(json['emiCount']),
      result: serializer.fromJson<String>(json['result']),
      checkedAt: serializer.fromJson<DateTime>(json['checkedAt']),
      checkedBy: serializer.fromJson<String>(json['checkedBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'accountId': serializer.toJson<String>(accountId),
      'statementOn': serializer.toJson<String>(statementOn),
      'cycleFrom': serializer.toJson<String>(cycleFrom),
      'cycleTo': serializer.toJson<String>(cycleTo),
      'coveTotal': serializer.toJson<double>(coveTotal),
      'spendCount': serializer.toJson<int>(spendCount),
      'emiCount': serializer.toJson<int>(emiCount),
      'result': serializer.toJson<String>(result),
      'checkedAt': serializer.toJson<DateTime>(checkedAt),
      'checkedBy': serializer.toJson<String>(checkedBy),
    };
  }

  LocalStatementCheck copyWith({
    String? id,
    String? accountId,
    String? statementOn,
    String? cycleFrom,
    String? cycleTo,
    double? coveTotal,
    int? spendCount,
    int? emiCount,
    String? result,
    DateTime? checkedAt,
    String? checkedBy,
  }) => LocalStatementCheck(
    id: id ?? this.id,
    accountId: accountId ?? this.accountId,
    statementOn: statementOn ?? this.statementOn,
    cycleFrom: cycleFrom ?? this.cycleFrom,
    cycleTo: cycleTo ?? this.cycleTo,
    coveTotal: coveTotal ?? this.coveTotal,
    spendCount: spendCount ?? this.spendCount,
    emiCount: emiCount ?? this.emiCount,
    result: result ?? this.result,
    checkedAt: checkedAt ?? this.checkedAt,
    checkedBy: checkedBy ?? this.checkedBy,
  );
  LocalStatementCheck copyWithCompanion(LocalStatementChecksCompanion data) {
    return LocalStatementCheck(
      id: data.id.present ? data.id.value : this.id,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      statementOn: data.statementOn.present
          ? data.statementOn.value
          : this.statementOn,
      cycleFrom: data.cycleFrom.present ? data.cycleFrom.value : this.cycleFrom,
      cycleTo: data.cycleTo.present ? data.cycleTo.value : this.cycleTo,
      coveTotal: data.coveTotal.present ? data.coveTotal.value : this.coveTotal,
      spendCount: data.spendCount.present
          ? data.spendCount.value
          : this.spendCount,
      emiCount: data.emiCount.present ? data.emiCount.value : this.emiCount,
      result: data.result.present ? data.result.value : this.result,
      checkedAt: data.checkedAt.present ? data.checkedAt.value : this.checkedAt,
      checkedBy: data.checkedBy.present ? data.checkedBy.value : this.checkedBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalStatementCheck(')
          ..write('id: $id, ')
          ..write('accountId: $accountId, ')
          ..write('statementOn: $statementOn, ')
          ..write('cycleFrom: $cycleFrom, ')
          ..write('cycleTo: $cycleTo, ')
          ..write('coveTotal: $coveTotal, ')
          ..write('spendCount: $spendCount, ')
          ..write('emiCount: $emiCount, ')
          ..write('result: $result, ')
          ..write('checkedAt: $checkedAt, ')
          ..write('checkedBy: $checkedBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    accountId,
    statementOn,
    cycleFrom,
    cycleTo,
    coveTotal,
    spendCount,
    emiCount,
    result,
    checkedAt,
    checkedBy,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalStatementCheck &&
          other.id == this.id &&
          other.accountId == this.accountId &&
          other.statementOn == this.statementOn &&
          other.cycleFrom == this.cycleFrom &&
          other.cycleTo == this.cycleTo &&
          other.coveTotal == this.coveTotal &&
          other.spendCount == this.spendCount &&
          other.emiCount == this.emiCount &&
          other.result == this.result &&
          other.checkedAt == this.checkedAt &&
          other.checkedBy == this.checkedBy);
}

class LocalStatementChecksCompanion
    extends UpdateCompanion<LocalStatementCheck> {
  final Value<String> id;
  final Value<String> accountId;
  final Value<String> statementOn;
  final Value<String> cycleFrom;
  final Value<String> cycleTo;
  final Value<double> coveTotal;
  final Value<int> spendCount;
  final Value<int> emiCount;
  final Value<String> result;
  final Value<DateTime> checkedAt;
  final Value<String> checkedBy;
  final Value<int> rowid;
  const LocalStatementChecksCompanion({
    this.id = const Value.absent(),
    this.accountId = const Value.absent(),
    this.statementOn = const Value.absent(),
    this.cycleFrom = const Value.absent(),
    this.cycleTo = const Value.absent(),
    this.coveTotal = const Value.absent(),
    this.spendCount = const Value.absent(),
    this.emiCount = const Value.absent(),
    this.result = const Value.absent(),
    this.checkedAt = const Value.absent(),
    this.checkedBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalStatementChecksCompanion.insert({
    required String id,
    required String accountId,
    required String statementOn,
    required String cycleFrom,
    required String cycleTo,
    required double coveTotal,
    required int spendCount,
    required int emiCount,
    required String result,
    required DateTime checkedAt,
    required String checkedBy,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       accountId = Value(accountId),
       statementOn = Value(statementOn),
       cycleFrom = Value(cycleFrom),
       cycleTo = Value(cycleTo),
       coveTotal = Value(coveTotal),
       spendCount = Value(spendCount),
       emiCount = Value(emiCount),
       result = Value(result),
       checkedAt = Value(checkedAt),
       checkedBy = Value(checkedBy);
  static Insertable<LocalStatementCheck> custom({
    Expression<String>? id,
    Expression<String>? accountId,
    Expression<String>? statementOn,
    Expression<String>? cycleFrom,
    Expression<String>? cycleTo,
    Expression<double>? coveTotal,
    Expression<int>? spendCount,
    Expression<int>? emiCount,
    Expression<String>? result,
    Expression<DateTime>? checkedAt,
    Expression<String>? checkedBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (accountId != null) 'account_id': accountId,
      if (statementOn != null) 'statement_on': statementOn,
      if (cycleFrom != null) 'cycle_from': cycleFrom,
      if (cycleTo != null) 'cycle_to': cycleTo,
      if (coveTotal != null) 'cove_total': coveTotal,
      if (spendCount != null) 'spend_count': spendCount,
      if (emiCount != null) 'emi_count': emiCount,
      if (result != null) 'result': result,
      if (checkedAt != null) 'checked_at': checkedAt,
      if (checkedBy != null) 'checked_by': checkedBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalStatementChecksCompanion copyWith({
    Value<String>? id,
    Value<String>? accountId,
    Value<String>? statementOn,
    Value<String>? cycleFrom,
    Value<String>? cycleTo,
    Value<double>? coveTotal,
    Value<int>? spendCount,
    Value<int>? emiCount,
    Value<String>? result,
    Value<DateTime>? checkedAt,
    Value<String>? checkedBy,
    Value<int>? rowid,
  }) {
    return LocalStatementChecksCompanion(
      id: id ?? this.id,
      accountId: accountId ?? this.accountId,
      statementOn: statementOn ?? this.statementOn,
      cycleFrom: cycleFrom ?? this.cycleFrom,
      cycleTo: cycleTo ?? this.cycleTo,
      coveTotal: coveTotal ?? this.coveTotal,
      spendCount: spendCount ?? this.spendCount,
      emiCount: emiCount ?? this.emiCount,
      result: result ?? this.result,
      checkedAt: checkedAt ?? this.checkedAt,
      checkedBy: checkedBy ?? this.checkedBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (statementOn.present) {
      map['statement_on'] = Variable<String>(statementOn.value);
    }
    if (cycleFrom.present) {
      map['cycle_from'] = Variable<String>(cycleFrom.value);
    }
    if (cycleTo.present) {
      map['cycle_to'] = Variable<String>(cycleTo.value);
    }
    if (coveTotal.present) {
      map['cove_total'] = Variable<double>(coveTotal.value);
    }
    if (spendCount.present) {
      map['spend_count'] = Variable<int>(spendCount.value);
    }
    if (emiCount.present) {
      map['emi_count'] = Variable<int>(emiCount.value);
    }
    if (result.present) {
      map['result'] = Variable<String>(result.value);
    }
    if (checkedAt.present) {
      map['checked_at'] = Variable<DateTime>(checkedAt.value);
    }
    if (checkedBy.present) {
      map['checked_by'] = Variable<String>(checkedBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalStatementChecksCompanion(')
          ..write('id: $id, ')
          ..write('accountId: $accountId, ')
          ..write('statementOn: $statementOn, ')
          ..write('cycleFrom: $cycleFrom, ')
          ..write('cycleTo: $cycleTo, ')
          ..write('coveTotal: $coveTotal, ')
          ..write('spendCount: $spendCount, ')
          ..write('emiCount: $emiCount, ')
          ..write('result: $result, ')
          ..write('checkedAt: $checkedAt, ')
          ..write('checkedBy: $checkedBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSavingKindsTable extends LocalSavingKinds
    with TableInfo<$LocalSavingKindsTable, LocalSavingKind> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSavingKindsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ratePctMeta = const VerificationMeta(
    'ratePct',
  );
  @override
  late final GeneratedColumn<double> ratePct = GeneratedColumn<double>(
    'rate_pct',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  @override
  late final GeneratedColumn<DateTime> archivedAt = GeneratedColumn<DateTime>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    key,
    name,
    ratePct,
    createdAt,
    createdBy,
    archivedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_saving_kinds';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalSavingKind> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('rate_pct')) {
      context.handle(
        _ratePctMeta,
        ratePct.isAcceptableOrUnknown(data['rate_pct']!, _ratePctMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {homeId, key},
  ];
  @override
  LocalSavingKind map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSavingKind(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      ratePct: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}rate_pct'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}archived_at'],
      ),
    );
  }

  @override
  $LocalSavingKindsTable createAlias(String alias) {
    return $LocalSavingKindsTable(attachedDatabase, alias);
  }
}

class LocalSavingKind extends DataClass implements Insertable<LocalSavingKind> {
  final String id;
  final String homeId;
  final String key;
  final String name;
  final double? ratePct;
  final DateTime createdAt;
  final String createdBy;
  final DateTime? archivedAt;
  const LocalSavingKind({
    required this.id,
    required this.homeId,
    required this.key,
    required this.name,
    this.ratePct,
    required this.createdAt,
    required this.createdBy,
    this.archivedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['key'] = Variable<String>(key);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || ratePct != null) {
      map['rate_pct'] = Variable<double>(ratePct);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<DateTime>(archivedAt);
    }
    return map;
  }

  LocalSavingKindsCompanion toCompanion(bool nullToAbsent) {
    return LocalSavingKindsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      key: Value(key),
      name: Value(name),
      ratePct: ratePct == null && nullToAbsent
          ? const Value.absent()
          : Value(ratePct),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
    );
  }

  factory LocalSavingKind.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSavingKind(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      key: serializer.fromJson<String>(json['key']),
      name: serializer.fromJson<String>(json['name']),
      ratePct: serializer.fromJson<double?>(json['ratePct']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      archivedAt: serializer.fromJson<DateTime?>(json['archivedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'key': serializer.toJson<String>(key),
      'name': serializer.toJson<String>(name),
      'ratePct': serializer.toJson<double?>(ratePct),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
      'archivedAt': serializer.toJson<DateTime?>(archivedAt),
    };
  }

  LocalSavingKind copyWith({
    String? id,
    String? homeId,
    String? key,
    String? name,
    Value<double?> ratePct = const Value.absent(),
    DateTime? createdAt,
    String? createdBy,
    Value<DateTime?> archivedAt = const Value.absent(),
  }) => LocalSavingKind(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    key: key ?? this.key,
    name: name ?? this.name,
    ratePct: ratePct.present ? ratePct.value : this.ratePct,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
  );
  LocalSavingKind copyWithCompanion(LocalSavingKindsCompanion data) {
    return LocalSavingKind(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      key: data.key.present ? data.key.value : this.key,
      name: data.name.present ? data.name.value : this.name,
      ratePct: data.ratePct.present ? data.ratePct.value : this.ratePct,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingKind(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('key: $key, ')
          ..write('name: $name, ')
          ..write('ratePct: $ratePct, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('archivedAt: $archivedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    key,
    name,
    ratePct,
    createdAt,
    createdBy,
    archivedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSavingKind &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.key == this.key &&
          other.name == this.name &&
          other.ratePct == this.ratePct &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy &&
          other.archivedAt == this.archivedAt);
}

class LocalSavingKindsCompanion extends UpdateCompanion<LocalSavingKind> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> key;
  final Value<String> name;
  final Value<double?> ratePct;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<DateTime?> archivedAt;
  final Value<int> rowid;
  const LocalSavingKindsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.key = const Value.absent(),
    this.name = const Value.absent(),
    this.ratePct = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSavingKindsCompanion.insert({
    required String id,
    required String homeId,
    required String key,
    required String name,
    this.ratePct = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    this.archivedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       key = Value(key),
       name = Value(name),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalSavingKind> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? key,
    Expression<String>? name,
    Expression<double>? ratePct,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<DateTime>? archivedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (key != null) 'key': key,
      if (name != null) 'name': name,
      if (ratePct != null) 'rate_pct': ratePct,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSavingKindsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? key,
    Value<String>? name,
    Value<double?>? ratePct,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<DateTime?>? archivedAt,
    Value<int>? rowid,
  }) {
    return LocalSavingKindsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      key: key ?? this.key,
      name: name ?? this.name,
      ratePct: ratePct ?? this.ratePct,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      archivedAt: archivedAt ?? this.archivedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (ratePct.present) {
      map['rate_pct'] = Variable<double>(ratePct.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<DateTime>(archivedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingKindsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('key: $key, ')
          ..write('name: $name, ')
          ..write('ratePct: $ratePct, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSavingGoalsTable extends LocalSavingGoals
    with TableInfo<$LocalSavingGoalsTable, LocalSavingGoal> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSavingGoalsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetAmountMeta = const VerificationMeta(
    'targetAmount',
  );
  @override
  late final GeneratedColumn<double> targetAmount = GeneratedColumn<double>(
    'target_amount',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetMonthMeta = const VerificationMeta(
    'targetMonth',
  );
  @override
  late final GeneratedColumn<String> targetMonth = GeneratedColumn<String>(
    'target_month',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _putInByMeta = const VerificationMeta(
    'putInBy',
  );
  @override
  late final GeneratedColumn<String> putInBy = GeneratedColumn<String>(
    'put_in_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('both'),
  );
  static const VerificationMeta _isEmergencyFundMeta = const VerificationMeta(
    'isEmergencyFund',
  );
  @override
  late final GeneratedColumn<bool> isEmergencyFund = GeneratedColumn<bool>(
    'is_emergency_fund',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_emergency_fund" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _startedOnMeta = const VerificationMeta(
    'startedOn',
  );
  @override
  late final GeneratedColumn<String> startedOn = GeneratedColumn<String>(
    'started_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reachedOnMeta = const VerificationMeta(
    'reachedOn',
  );
  @override
  late final GeneratedColumn<String> reachedOn = GeneratedColumn<String>(
    'reached_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _usedOnMeta = const VerificationMeta('usedOn');
  @override
  late final GeneratedColumn<String> usedOn = GeneratedColumn<String>(
    'used_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _closedAtMeta = const VerificationMeta(
    'closedAt',
  );
  @override
  late final GeneratedColumn<DateTime> closedAt = GeneratedColumn<DateTime>(
    'closed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    name,
    targetAmount,
    targetMonth,
    putInBy,
    isEmergencyFund,
    startedOn,
    note,
    reachedOn,
    usedOn,
    closedAt,
    createdAt,
    createdBy,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_saving_goals';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalSavingGoal> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('target_amount')) {
      context.handle(
        _targetAmountMeta,
        targetAmount.isAcceptableOrUnknown(
          data['target_amount']!,
          _targetAmountMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_targetAmountMeta);
    }
    if (data.containsKey('target_month')) {
      context.handle(
        _targetMonthMeta,
        targetMonth.isAcceptableOrUnknown(
          data['target_month']!,
          _targetMonthMeta,
        ),
      );
    }
    if (data.containsKey('put_in_by')) {
      context.handle(
        _putInByMeta,
        putInBy.isAcceptableOrUnknown(data['put_in_by']!, _putInByMeta),
      );
    }
    if (data.containsKey('is_emergency_fund')) {
      context.handle(
        _isEmergencyFundMeta,
        isEmergencyFund.isAcceptableOrUnknown(
          data['is_emergency_fund']!,
          _isEmergencyFundMeta,
        ),
      );
    }
    if (data.containsKey('started_on')) {
      context.handle(
        _startedOnMeta,
        startedOn.isAcceptableOrUnknown(data['started_on']!, _startedOnMeta),
      );
    } else if (isInserting) {
      context.missing(_startedOnMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('reached_on')) {
      context.handle(
        _reachedOnMeta,
        reachedOn.isAcceptableOrUnknown(data['reached_on']!, _reachedOnMeta),
      );
    }
    if (data.containsKey('used_on')) {
      context.handle(
        _usedOnMeta,
        usedOn.isAcceptableOrUnknown(data['used_on']!, _usedOnMeta),
      );
    }
    if (data.containsKey('closed_at')) {
      context.handle(
        _closedAtMeta,
        closedAt.isAcceptableOrUnknown(data['closed_at']!, _closedAtMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalSavingGoal map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSavingGoal(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      targetAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}target_amount'],
      )!,
      targetMonth: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_month'],
      ),
      putInBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}put_in_by'],
      )!,
      isEmergencyFund: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_emergency_fund'],
      )!,
      startedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}started_on'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      reachedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reached_on'],
      ),
      usedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}used_on'],
      ),
      closedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}closed_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $LocalSavingGoalsTable createAlias(String alias) {
    return $LocalSavingGoalsTable(attachedDatabase, alias);
  }
}

class LocalSavingGoal extends DataClass implements Insertable<LocalSavingGoal> {
  final String id;
  final String homeId;
  final String name;
  final double targetAmount;
  final String? targetMonth;
  final String putInBy;
  final bool isEmergencyFund;
  final String startedOn;
  final String? note;
  final String? reachedOn;
  final String? usedOn;
  final DateTime? closedAt;
  final DateTime createdAt;
  final String createdBy;
  final DateTime updatedAt;
  const LocalSavingGoal({
    required this.id,
    required this.homeId,
    required this.name,
    required this.targetAmount,
    this.targetMonth,
    required this.putInBy,
    required this.isEmergencyFund,
    required this.startedOn,
    this.note,
    this.reachedOn,
    this.usedOn,
    this.closedAt,
    required this.createdAt,
    required this.createdBy,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['name'] = Variable<String>(name);
    map['target_amount'] = Variable<double>(targetAmount);
    if (!nullToAbsent || targetMonth != null) {
      map['target_month'] = Variable<String>(targetMonth);
    }
    map['put_in_by'] = Variable<String>(putInBy);
    map['is_emergency_fund'] = Variable<bool>(isEmergencyFund);
    map['started_on'] = Variable<String>(startedOn);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    if (!nullToAbsent || reachedOn != null) {
      map['reached_on'] = Variable<String>(reachedOn);
    }
    if (!nullToAbsent || usedOn != null) {
      map['used_on'] = Variable<String>(usedOn);
    }
    if (!nullToAbsent || closedAt != null) {
      map['closed_at'] = Variable<DateTime>(closedAt);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  LocalSavingGoalsCompanion toCompanion(bool nullToAbsent) {
    return LocalSavingGoalsCompanion(
      id: Value(id),
      homeId: Value(homeId),
      name: Value(name),
      targetAmount: Value(targetAmount),
      targetMonth: targetMonth == null && nullToAbsent
          ? const Value.absent()
          : Value(targetMonth),
      putInBy: Value(putInBy),
      isEmergencyFund: Value(isEmergencyFund),
      startedOn: Value(startedOn),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      reachedOn: reachedOn == null && nullToAbsent
          ? const Value.absent()
          : Value(reachedOn),
      usedOn: usedOn == null && nullToAbsent
          ? const Value.absent()
          : Value(usedOn),
      closedAt: closedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(closedAt),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
      updatedAt: Value(updatedAt),
    );
  }

  factory LocalSavingGoal.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSavingGoal(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      name: serializer.fromJson<String>(json['name']),
      targetAmount: serializer.fromJson<double>(json['targetAmount']),
      targetMonth: serializer.fromJson<String?>(json['targetMonth']),
      putInBy: serializer.fromJson<String>(json['putInBy']),
      isEmergencyFund: serializer.fromJson<bool>(json['isEmergencyFund']),
      startedOn: serializer.fromJson<String>(json['startedOn']),
      note: serializer.fromJson<String?>(json['note']),
      reachedOn: serializer.fromJson<String?>(json['reachedOn']),
      usedOn: serializer.fromJson<String?>(json['usedOn']),
      closedAt: serializer.fromJson<DateTime?>(json['closedAt']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'name': serializer.toJson<String>(name),
      'targetAmount': serializer.toJson<double>(targetAmount),
      'targetMonth': serializer.toJson<String?>(targetMonth),
      'putInBy': serializer.toJson<String>(putInBy),
      'isEmergencyFund': serializer.toJson<bool>(isEmergencyFund),
      'startedOn': serializer.toJson<String>(startedOn),
      'note': serializer.toJson<String?>(note),
      'reachedOn': serializer.toJson<String?>(reachedOn),
      'usedOn': serializer.toJson<String?>(usedOn),
      'closedAt': serializer.toJson<DateTime?>(closedAt),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  LocalSavingGoal copyWith({
    String? id,
    String? homeId,
    String? name,
    double? targetAmount,
    Value<String?> targetMonth = const Value.absent(),
    String? putInBy,
    bool? isEmergencyFund,
    String? startedOn,
    Value<String?> note = const Value.absent(),
    Value<String?> reachedOn = const Value.absent(),
    Value<String?> usedOn = const Value.absent(),
    Value<DateTime?> closedAt = const Value.absent(),
    DateTime? createdAt,
    String? createdBy,
    DateTime? updatedAt,
  }) => LocalSavingGoal(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    name: name ?? this.name,
    targetAmount: targetAmount ?? this.targetAmount,
    targetMonth: targetMonth.present ? targetMonth.value : this.targetMonth,
    putInBy: putInBy ?? this.putInBy,
    isEmergencyFund: isEmergencyFund ?? this.isEmergencyFund,
    startedOn: startedOn ?? this.startedOn,
    note: note.present ? note.value : this.note,
    reachedOn: reachedOn.present ? reachedOn.value : this.reachedOn,
    usedOn: usedOn.present ? usedOn.value : this.usedOn,
    closedAt: closedAt.present ? closedAt.value : this.closedAt,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  LocalSavingGoal copyWithCompanion(LocalSavingGoalsCompanion data) {
    return LocalSavingGoal(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      name: data.name.present ? data.name.value : this.name,
      targetAmount: data.targetAmount.present
          ? data.targetAmount.value
          : this.targetAmount,
      targetMonth: data.targetMonth.present
          ? data.targetMonth.value
          : this.targetMonth,
      putInBy: data.putInBy.present ? data.putInBy.value : this.putInBy,
      isEmergencyFund: data.isEmergencyFund.present
          ? data.isEmergencyFund.value
          : this.isEmergencyFund,
      startedOn: data.startedOn.present ? data.startedOn.value : this.startedOn,
      note: data.note.present ? data.note.value : this.note,
      reachedOn: data.reachedOn.present ? data.reachedOn.value : this.reachedOn,
      usedOn: data.usedOn.present ? data.usedOn.value : this.usedOn,
      closedAt: data.closedAt.present ? data.closedAt.value : this.closedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingGoal(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('targetAmount: $targetAmount, ')
          ..write('targetMonth: $targetMonth, ')
          ..write('putInBy: $putInBy, ')
          ..write('isEmergencyFund: $isEmergencyFund, ')
          ..write('startedOn: $startedOn, ')
          ..write('note: $note, ')
          ..write('reachedOn: $reachedOn, ')
          ..write('usedOn: $usedOn, ')
          ..write('closedAt: $closedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    name,
    targetAmount,
    targetMonth,
    putInBy,
    isEmergencyFund,
    startedOn,
    note,
    reachedOn,
    usedOn,
    closedAt,
    createdAt,
    createdBy,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSavingGoal &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.name == this.name &&
          other.targetAmount == this.targetAmount &&
          other.targetMonth == this.targetMonth &&
          other.putInBy == this.putInBy &&
          other.isEmergencyFund == this.isEmergencyFund &&
          other.startedOn == this.startedOn &&
          other.note == this.note &&
          other.reachedOn == this.reachedOn &&
          other.usedOn == this.usedOn &&
          other.closedAt == this.closedAt &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy &&
          other.updatedAt == this.updatedAt);
}

class LocalSavingGoalsCompanion extends UpdateCompanion<LocalSavingGoal> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> name;
  final Value<double> targetAmount;
  final Value<String?> targetMonth;
  final Value<String> putInBy;
  final Value<bool> isEmergencyFund;
  final Value<String> startedOn;
  final Value<String?> note;
  final Value<String?> reachedOn;
  final Value<String?> usedOn;
  final Value<DateTime?> closedAt;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const LocalSavingGoalsCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.name = const Value.absent(),
    this.targetAmount = const Value.absent(),
    this.targetMonth = const Value.absent(),
    this.putInBy = const Value.absent(),
    this.isEmergencyFund = const Value.absent(),
    this.startedOn = const Value.absent(),
    this.note = const Value.absent(),
    this.reachedOn = const Value.absent(),
    this.usedOn = const Value.absent(),
    this.closedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSavingGoalsCompanion.insert({
    required String id,
    required String homeId,
    required String name,
    required double targetAmount,
    this.targetMonth = const Value.absent(),
    this.putInBy = const Value.absent(),
    this.isEmergencyFund = const Value.absent(),
    required String startedOn,
    this.note = const Value.absent(),
    this.reachedOn = const Value.absent(),
    this.usedOn = const Value.absent(),
    this.closedAt = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       name = Value(name),
       targetAmount = Value(targetAmount),
       startedOn = Value(startedOn),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy),
       updatedAt = Value(updatedAt);
  static Insertable<LocalSavingGoal> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? name,
    Expression<double>? targetAmount,
    Expression<String>? targetMonth,
    Expression<String>? putInBy,
    Expression<bool>? isEmergencyFund,
    Expression<String>? startedOn,
    Expression<String>? note,
    Expression<String>? reachedOn,
    Expression<String>? usedOn,
    Expression<DateTime>? closedAt,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (name != null) 'name': name,
      if (targetAmount != null) 'target_amount': targetAmount,
      if (targetMonth != null) 'target_month': targetMonth,
      if (putInBy != null) 'put_in_by': putInBy,
      if (isEmergencyFund != null) 'is_emergency_fund': isEmergencyFund,
      if (startedOn != null) 'started_on': startedOn,
      if (note != null) 'note': note,
      if (reachedOn != null) 'reached_on': reachedOn,
      if (usedOn != null) 'used_on': usedOn,
      if (closedAt != null) 'closed_at': closedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSavingGoalsCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? name,
    Value<double>? targetAmount,
    Value<String?>? targetMonth,
    Value<String>? putInBy,
    Value<bool>? isEmergencyFund,
    Value<String>? startedOn,
    Value<String?>? note,
    Value<String?>? reachedOn,
    Value<String?>? usedOn,
    Value<DateTime?>? closedAt,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return LocalSavingGoalsCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      name: name ?? this.name,
      targetAmount: targetAmount ?? this.targetAmount,
      targetMonth: targetMonth ?? this.targetMonth,
      putInBy: putInBy ?? this.putInBy,
      isEmergencyFund: isEmergencyFund ?? this.isEmergencyFund,
      startedOn: startedOn ?? this.startedOn,
      note: note ?? this.note,
      reachedOn: reachedOn ?? this.reachedOn,
      usedOn: usedOn ?? this.usedOn,
      closedAt: closedAt ?? this.closedAt,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (targetAmount.present) {
      map['target_amount'] = Variable<double>(targetAmount.value);
    }
    if (targetMonth.present) {
      map['target_month'] = Variable<String>(targetMonth.value);
    }
    if (putInBy.present) {
      map['put_in_by'] = Variable<String>(putInBy.value);
    }
    if (isEmergencyFund.present) {
      map['is_emergency_fund'] = Variable<bool>(isEmergencyFund.value);
    }
    if (startedOn.present) {
      map['started_on'] = Variable<String>(startedOn.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (reachedOn.present) {
      map['reached_on'] = Variable<String>(reachedOn.value);
    }
    if (usedOn.present) {
      map['used_on'] = Variable<String>(usedOn.value);
    }
    if (closedAt.present) {
      map['closed_at'] = Variable<DateTime>(closedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingGoalsCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('name: $name, ')
          ..write('targetAmount: $targetAmount, ')
          ..write('targetMonth: $targetMonth, ')
          ..write('putInBy: $putInBy, ')
          ..write('isEmergencyFund: $isEmergencyFund, ')
          ..write('startedOn: $startedOn, ')
          ..write('note: $note, ')
          ..write('reachedOn: $reachedOn, ')
          ..write('usedOn: $usedOn, ')
          ..write('closedAt: $closedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSavingPlansTable extends LocalSavingPlans
    with TableInfo<$LocalSavingPlansTable, LocalSavingPlan> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSavingPlansTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _subscriptionIdMeta = const VerificationMeta(
    'subscriptionId',
  );
  @override
  late final GeneratedColumn<String> subscriptionId = GeneratedColumn<String>(
    'subscription_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindKeyMeta = const VerificationMeta(
    'kindKey',
  );
  @override
  late final GeneratedColumn<String> kindKey = GeneratedColumn<String>(
    'kind_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _heldWithMeta = const VerificationMeta(
    'heldWith',
  );
  @override
  late final GeneratedColumn<String> heldWith = GeneratedColumn<String>(
    'held_with',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _goalRefMeta = const VerificationMeta(
    'goalRef',
  );
  @override
  late final GeneratedColumn<String> goalRef = GeneratedColumn<String>(
    'goal_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _howItGoesInMeta = const VerificationMeta(
    'howItGoesIn',
  );
  @override
  late final GeneratedColumn<String> howItGoesIn = GeneratedColumn<String>(
    'how_it_goes_in',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('auto'),
  );
  static const VerificationMeta _startsOnMeta = const VerificationMeta(
    'startsOn',
  );
  @override
  late final GeneratedColumn<String> startsOn = GeneratedColumn<String>(
    'starts_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fundNameMeta = const VerificationMeta(
    'fundName',
  );
  @override
  late final GeneratedColumn<String> fundName = GeneratedColumn<String>(
    'fund_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _folioMeta = const VerificationMeta('folio');
  @override
  late final GeneratedColumn<String> folio = GeneratedColumn<String>(
    'folio',
    aliasedName,
    true,
    check: () => const CustomExpression<bool>(
      "folio IS NULL OR folio GLOB '[0-9][0-9][0-9][0-9]'",
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _whoPutsInMeta = const VerificationMeta(
    'whoPutsIn',
  );
  @override
  late final GeneratedColumn<String> whoPutsIn = GeneratedColumn<String>(
    'who_puts_in',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('both'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    subscriptionId,
    kindKey,
    heldWith,
    goalRef,
    howItGoesIn,
    startsOn,
    fundName,
    folio,
    whoPutsIn,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_saving_plans';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalSavingPlan> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('subscription_id')) {
      context.handle(
        _subscriptionIdMeta,
        subscriptionId.isAcceptableOrUnknown(
          data['subscription_id']!,
          _subscriptionIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_subscriptionIdMeta);
    }
    if (data.containsKey('kind_key')) {
      context.handle(
        _kindKeyMeta,
        kindKey.isAcceptableOrUnknown(data['kind_key']!, _kindKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_kindKeyMeta);
    }
    if (data.containsKey('held_with')) {
      context.handle(
        _heldWithMeta,
        heldWith.isAcceptableOrUnknown(data['held_with']!, _heldWithMeta),
      );
    }
    if (data.containsKey('goal_ref')) {
      context.handle(
        _goalRefMeta,
        goalRef.isAcceptableOrUnknown(data['goal_ref']!, _goalRefMeta),
      );
    }
    if (data.containsKey('how_it_goes_in')) {
      context.handle(
        _howItGoesInMeta,
        howItGoesIn.isAcceptableOrUnknown(
          data['how_it_goes_in']!,
          _howItGoesInMeta,
        ),
      );
    }
    if (data.containsKey('starts_on')) {
      context.handle(
        _startsOnMeta,
        startsOn.isAcceptableOrUnknown(data['starts_on']!, _startsOnMeta),
      );
    } else if (isInserting) {
      context.missing(_startsOnMeta);
    }
    if (data.containsKey('fund_name')) {
      context.handle(
        _fundNameMeta,
        fundName.isAcceptableOrUnknown(data['fund_name']!, _fundNameMeta),
      );
    }
    if (data.containsKey('folio')) {
      context.handle(
        _folioMeta,
        folio.isAcceptableOrUnknown(data['folio']!, _folioMeta),
      );
    }
    if (data.containsKey('who_puts_in')) {
      context.handle(
        _whoPutsInMeta,
        whoPutsIn.isAcceptableOrUnknown(data['who_puts_in']!, _whoPutsInMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {subscriptionId};
  @override
  LocalSavingPlan map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSavingPlan(
      subscriptionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subscription_id'],
      )!,
      kindKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind_key'],
      )!,
      heldWith: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}held_with'],
      )!,
      goalRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}goal_ref'],
      ),
      howItGoesIn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}how_it_goes_in'],
      )!,
      startsOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}starts_on'],
      )!,
      fundName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fund_name'],
      )!,
      folio: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}folio'],
      ),
      whoPutsIn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}who_puts_in'],
      )!,
    );
  }

  @override
  $LocalSavingPlansTable createAlias(String alias) {
    return $LocalSavingPlansTable(attachedDatabase, alias);
  }
}

class LocalSavingPlan extends DataClass implements Insertable<LocalSavingPlan> {
  final String subscriptionId;
  final String kindKey;
  final String heldWith;
  final String? goalRef;
  final String howItGoesIn;
  final String startsOn;
  final String fundName;
  final String? folio;
  final String whoPutsIn;
  const LocalSavingPlan({
    required this.subscriptionId,
    required this.kindKey,
    required this.heldWith,
    this.goalRef,
    required this.howItGoesIn,
    required this.startsOn,
    required this.fundName,
    this.folio,
    required this.whoPutsIn,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['subscription_id'] = Variable<String>(subscriptionId);
    map['kind_key'] = Variable<String>(kindKey);
    map['held_with'] = Variable<String>(heldWith);
    if (!nullToAbsent || goalRef != null) {
      map['goal_ref'] = Variable<String>(goalRef);
    }
    map['how_it_goes_in'] = Variable<String>(howItGoesIn);
    map['starts_on'] = Variable<String>(startsOn);
    map['fund_name'] = Variable<String>(fundName);
    if (!nullToAbsent || folio != null) {
      map['folio'] = Variable<String>(folio);
    }
    map['who_puts_in'] = Variable<String>(whoPutsIn);
    return map;
  }

  LocalSavingPlansCompanion toCompanion(bool nullToAbsent) {
    return LocalSavingPlansCompanion(
      subscriptionId: Value(subscriptionId),
      kindKey: Value(kindKey),
      heldWith: Value(heldWith),
      goalRef: goalRef == null && nullToAbsent
          ? const Value.absent()
          : Value(goalRef),
      howItGoesIn: Value(howItGoesIn),
      startsOn: Value(startsOn),
      fundName: Value(fundName),
      folio: folio == null && nullToAbsent
          ? const Value.absent()
          : Value(folio),
      whoPutsIn: Value(whoPutsIn),
    );
  }

  factory LocalSavingPlan.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSavingPlan(
      subscriptionId: serializer.fromJson<String>(json['subscriptionId']),
      kindKey: serializer.fromJson<String>(json['kindKey']),
      heldWith: serializer.fromJson<String>(json['heldWith']),
      goalRef: serializer.fromJson<String?>(json['goalRef']),
      howItGoesIn: serializer.fromJson<String>(json['howItGoesIn']),
      startsOn: serializer.fromJson<String>(json['startsOn']),
      fundName: serializer.fromJson<String>(json['fundName']),
      folio: serializer.fromJson<String?>(json['folio']),
      whoPutsIn: serializer.fromJson<String>(json['whoPutsIn']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'subscriptionId': serializer.toJson<String>(subscriptionId),
      'kindKey': serializer.toJson<String>(kindKey),
      'heldWith': serializer.toJson<String>(heldWith),
      'goalRef': serializer.toJson<String?>(goalRef),
      'howItGoesIn': serializer.toJson<String>(howItGoesIn),
      'startsOn': serializer.toJson<String>(startsOn),
      'fundName': serializer.toJson<String>(fundName),
      'folio': serializer.toJson<String?>(folio),
      'whoPutsIn': serializer.toJson<String>(whoPutsIn),
    };
  }

  LocalSavingPlan copyWith({
    String? subscriptionId,
    String? kindKey,
    String? heldWith,
    Value<String?> goalRef = const Value.absent(),
    String? howItGoesIn,
    String? startsOn,
    String? fundName,
    Value<String?> folio = const Value.absent(),
    String? whoPutsIn,
  }) => LocalSavingPlan(
    subscriptionId: subscriptionId ?? this.subscriptionId,
    kindKey: kindKey ?? this.kindKey,
    heldWith: heldWith ?? this.heldWith,
    goalRef: goalRef.present ? goalRef.value : this.goalRef,
    howItGoesIn: howItGoesIn ?? this.howItGoesIn,
    startsOn: startsOn ?? this.startsOn,
    fundName: fundName ?? this.fundName,
    folio: folio.present ? folio.value : this.folio,
    whoPutsIn: whoPutsIn ?? this.whoPutsIn,
  );
  LocalSavingPlan copyWithCompanion(LocalSavingPlansCompanion data) {
    return LocalSavingPlan(
      subscriptionId: data.subscriptionId.present
          ? data.subscriptionId.value
          : this.subscriptionId,
      kindKey: data.kindKey.present ? data.kindKey.value : this.kindKey,
      heldWith: data.heldWith.present ? data.heldWith.value : this.heldWith,
      goalRef: data.goalRef.present ? data.goalRef.value : this.goalRef,
      howItGoesIn: data.howItGoesIn.present
          ? data.howItGoesIn.value
          : this.howItGoesIn,
      startsOn: data.startsOn.present ? data.startsOn.value : this.startsOn,
      fundName: data.fundName.present ? data.fundName.value : this.fundName,
      folio: data.folio.present ? data.folio.value : this.folio,
      whoPutsIn: data.whoPutsIn.present ? data.whoPutsIn.value : this.whoPutsIn,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingPlan(')
          ..write('subscriptionId: $subscriptionId, ')
          ..write('kindKey: $kindKey, ')
          ..write('heldWith: $heldWith, ')
          ..write('goalRef: $goalRef, ')
          ..write('howItGoesIn: $howItGoesIn, ')
          ..write('startsOn: $startsOn, ')
          ..write('fundName: $fundName, ')
          ..write('folio: $folio, ')
          ..write('whoPutsIn: $whoPutsIn')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    subscriptionId,
    kindKey,
    heldWith,
    goalRef,
    howItGoesIn,
    startsOn,
    fundName,
    folio,
    whoPutsIn,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSavingPlan &&
          other.subscriptionId == this.subscriptionId &&
          other.kindKey == this.kindKey &&
          other.heldWith == this.heldWith &&
          other.goalRef == this.goalRef &&
          other.howItGoesIn == this.howItGoesIn &&
          other.startsOn == this.startsOn &&
          other.fundName == this.fundName &&
          other.folio == this.folio &&
          other.whoPutsIn == this.whoPutsIn);
}

class LocalSavingPlansCompanion extends UpdateCompanion<LocalSavingPlan> {
  final Value<String> subscriptionId;
  final Value<String> kindKey;
  final Value<String> heldWith;
  final Value<String?> goalRef;
  final Value<String> howItGoesIn;
  final Value<String> startsOn;
  final Value<String> fundName;
  final Value<String?> folio;
  final Value<String> whoPutsIn;
  final Value<int> rowid;
  const LocalSavingPlansCompanion({
    this.subscriptionId = const Value.absent(),
    this.kindKey = const Value.absent(),
    this.heldWith = const Value.absent(),
    this.goalRef = const Value.absent(),
    this.howItGoesIn = const Value.absent(),
    this.startsOn = const Value.absent(),
    this.fundName = const Value.absent(),
    this.folio = const Value.absent(),
    this.whoPutsIn = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSavingPlansCompanion.insert({
    required String subscriptionId,
    required String kindKey,
    this.heldWith = const Value.absent(),
    this.goalRef = const Value.absent(),
    this.howItGoesIn = const Value.absent(),
    required String startsOn,
    this.fundName = const Value.absent(),
    this.folio = const Value.absent(),
    this.whoPutsIn = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : subscriptionId = Value(subscriptionId),
       kindKey = Value(kindKey),
       startsOn = Value(startsOn);
  static Insertable<LocalSavingPlan> custom({
    Expression<String>? subscriptionId,
    Expression<String>? kindKey,
    Expression<String>? heldWith,
    Expression<String>? goalRef,
    Expression<String>? howItGoesIn,
    Expression<String>? startsOn,
    Expression<String>? fundName,
    Expression<String>? folio,
    Expression<String>? whoPutsIn,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (subscriptionId != null) 'subscription_id': subscriptionId,
      if (kindKey != null) 'kind_key': kindKey,
      if (heldWith != null) 'held_with': heldWith,
      if (goalRef != null) 'goal_ref': goalRef,
      if (howItGoesIn != null) 'how_it_goes_in': howItGoesIn,
      if (startsOn != null) 'starts_on': startsOn,
      if (fundName != null) 'fund_name': fundName,
      if (folio != null) 'folio': folio,
      if (whoPutsIn != null) 'who_puts_in': whoPutsIn,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSavingPlansCompanion copyWith({
    Value<String>? subscriptionId,
    Value<String>? kindKey,
    Value<String>? heldWith,
    Value<String?>? goalRef,
    Value<String>? howItGoesIn,
    Value<String>? startsOn,
    Value<String>? fundName,
    Value<String?>? folio,
    Value<String>? whoPutsIn,
    Value<int>? rowid,
  }) {
    return LocalSavingPlansCompanion(
      subscriptionId: subscriptionId ?? this.subscriptionId,
      kindKey: kindKey ?? this.kindKey,
      heldWith: heldWith ?? this.heldWith,
      goalRef: goalRef ?? this.goalRef,
      howItGoesIn: howItGoesIn ?? this.howItGoesIn,
      startsOn: startsOn ?? this.startsOn,
      fundName: fundName ?? this.fundName,
      folio: folio ?? this.folio,
      whoPutsIn: whoPutsIn ?? this.whoPutsIn,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (subscriptionId.present) {
      map['subscription_id'] = Variable<String>(subscriptionId.value);
    }
    if (kindKey.present) {
      map['kind_key'] = Variable<String>(kindKey.value);
    }
    if (heldWith.present) {
      map['held_with'] = Variable<String>(heldWith.value);
    }
    if (goalRef.present) {
      map['goal_ref'] = Variable<String>(goalRef.value);
    }
    if (howItGoesIn.present) {
      map['how_it_goes_in'] = Variable<String>(howItGoesIn.value);
    }
    if (startsOn.present) {
      map['starts_on'] = Variable<String>(startsOn.value);
    }
    if (fundName.present) {
      map['fund_name'] = Variable<String>(fundName.value);
    }
    if (folio.present) {
      map['folio'] = Variable<String>(folio.value);
    }
    if (whoPutsIn.present) {
      map['who_puts_in'] = Variable<String>(whoPutsIn.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingPlansCompanion(')
          ..write('subscriptionId: $subscriptionId, ')
          ..write('kindKey: $kindKey, ')
          ..write('heldWith: $heldWith, ')
          ..write('goalRef: $goalRef, ')
          ..write('howItGoesIn: $howItGoesIn, ')
          ..write('startsOn: $startsOn, ')
          ..write('fundName: $fundName, ')
          ..write('folio: $folio, ')
          ..write('whoPutsIn: $whoPutsIn, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSavingEntriesTable extends LocalSavingEntries
    with TableInfo<$LocalSavingEntriesTable, LocalSavingEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSavingEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindKeyMeta = const VerificationMeta(
    'kindKey',
  );
  @override
  late final GeneratedColumn<String> kindKey = GeneratedColumn<String>(
    'kind_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _heldWithMeta = const VerificationMeta(
    'heldWith',
  );
  @override
  late final GeneratedColumn<String> heldWith = GeneratedColumn<String>(
    'held_with',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  @override
  late final GeneratedColumn<double> amount = GeneratedColumn<double>(
    'amount',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _onDateMeta = const VerificationMeta('onDate');
  @override
  late final GeneratedColumn<String> onDate = GeneratedColumn<String>(
    'on_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subscriptionRefMeta = const VerificationMeta(
    'subscriptionRef',
  );
  @override
  late final GeneratedColumn<String> subscriptionRef = GeneratedColumn<String>(
    'subscription_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueOnMeta = const VerificationMeta('dueOn');
  @override
  late final GeneratedColumn<String> dueOn = GeneratedColumn<String>(
    'due_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _accountRefMeta = const VerificationMeta(
    'accountRef',
  );
  @override
  late final GeneratedColumn<String> accountRef = GeneratedColumn<String>(
    'account_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _goalRefMeta = const VerificationMeta(
    'goalRef',
  );
  @override
  late final GeneratedColumn<String> goalRef = GeneratedColumn<String>(
    'goal_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _putInByMeta = const VerificationMeta(
    'putInBy',
  );
  @override
  late final GeneratedColumn<String> putInBy = GeneratedColumn<String>(
    'put_in_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('both'),
  );
  static const VerificationMeta _maturesOnMeta = const VerificationMeta(
    'maturesOn',
  );
  @override
  late final GeneratedColumn<String> maturesOn = GeneratedColumn<String>(
    'matures_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    kindKey,
    heldWith,
    amount,
    onDate,
    source,
    subscriptionRef,
    dueOn,
    accountRef,
    goalRef,
    putInBy,
    maturesOn,
    note,
    createdAt,
    createdBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_saving_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalSavingEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('kind_key')) {
      context.handle(
        _kindKeyMeta,
        kindKey.isAcceptableOrUnknown(data['kind_key']!, _kindKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_kindKeyMeta);
    }
    if (data.containsKey('held_with')) {
      context.handle(
        _heldWithMeta,
        heldWith.isAcceptableOrUnknown(data['held_with']!, _heldWithMeta),
      );
    }
    if (data.containsKey('amount')) {
      context.handle(
        _amountMeta,
        amount.isAcceptableOrUnknown(data['amount']!, _amountMeta),
      );
    } else if (isInserting) {
      context.missing(_amountMeta);
    }
    if (data.containsKey('on_date')) {
      context.handle(
        _onDateMeta,
        onDate.isAcceptableOrUnknown(data['on_date']!, _onDateMeta),
      );
    } else if (isInserting) {
      context.missing(_onDateMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('subscription_ref')) {
      context.handle(
        _subscriptionRefMeta,
        subscriptionRef.isAcceptableOrUnknown(
          data['subscription_ref']!,
          _subscriptionRefMeta,
        ),
      );
    }
    if (data.containsKey('due_on')) {
      context.handle(
        _dueOnMeta,
        dueOn.isAcceptableOrUnknown(data['due_on']!, _dueOnMeta),
      );
    }
    if (data.containsKey('account_ref')) {
      context.handle(
        _accountRefMeta,
        accountRef.isAcceptableOrUnknown(data['account_ref']!, _accountRefMeta),
      );
    }
    if (data.containsKey('goal_ref')) {
      context.handle(
        _goalRefMeta,
        goalRef.isAcceptableOrUnknown(data['goal_ref']!, _goalRefMeta),
      );
    }
    if (data.containsKey('put_in_by')) {
      context.handle(
        _putInByMeta,
        putInBy.isAcceptableOrUnknown(data['put_in_by']!, _putInByMeta),
      );
    }
    if (data.containsKey('matures_on')) {
      context.handle(
        _maturesOnMeta,
        maturesOn.isAcceptableOrUnknown(data['matures_on']!, _maturesOnMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {subscriptionRef, dueOn},
  ];
  @override
  LocalSavingEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSavingEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      kindKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind_key'],
      )!,
      heldWith: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}held_with'],
      )!,
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}amount'],
      )!,
      onDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}on_date'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      subscriptionRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subscription_ref'],
      ),
      dueOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_on'],
      ),
      accountRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_ref'],
      ),
      goalRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}goal_ref'],
      ),
      putInBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}put_in_by'],
      )!,
      maturesOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}matures_on'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
    );
  }

  @override
  $LocalSavingEntriesTable createAlias(String alias) {
    return $LocalSavingEntriesTable(attachedDatabase, alias);
  }
}

class LocalSavingEntry extends DataClass
    implements Insertable<LocalSavingEntry> {
  final String id;
  final String homeId;
  final String kindKey;
  final String heldWith;
  final double amount;
  final String onDate;
  final String source;
  final String? subscriptionRef;
  final String? dueOn;
  final String? accountRef;
  final String? goalRef;
  final String putInBy;
  final String? maturesOn;
  final String? note;
  final DateTime createdAt;
  final String createdBy;
  const LocalSavingEntry({
    required this.id,
    required this.homeId,
    required this.kindKey,
    required this.heldWith,
    required this.amount,
    required this.onDate,
    required this.source,
    this.subscriptionRef,
    this.dueOn,
    this.accountRef,
    this.goalRef,
    required this.putInBy,
    this.maturesOn,
    this.note,
    required this.createdAt,
    required this.createdBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['kind_key'] = Variable<String>(kindKey);
    map['held_with'] = Variable<String>(heldWith);
    map['amount'] = Variable<double>(amount);
    map['on_date'] = Variable<String>(onDate);
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || subscriptionRef != null) {
      map['subscription_ref'] = Variable<String>(subscriptionRef);
    }
    if (!nullToAbsent || dueOn != null) {
      map['due_on'] = Variable<String>(dueOn);
    }
    if (!nullToAbsent || accountRef != null) {
      map['account_ref'] = Variable<String>(accountRef);
    }
    if (!nullToAbsent || goalRef != null) {
      map['goal_ref'] = Variable<String>(goalRef);
    }
    map['put_in_by'] = Variable<String>(putInBy);
    if (!nullToAbsent || maturesOn != null) {
      map['matures_on'] = Variable<String>(maturesOn);
    }
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    return map;
  }

  LocalSavingEntriesCompanion toCompanion(bool nullToAbsent) {
    return LocalSavingEntriesCompanion(
      id: Value(id),
      homeId: Value(homeId),
      kindKey: Value(kindKey),
      heldWith: Value(heldWith),
      amount: Value(amount),
      onDate: Value(onDate),
      source: Value(source),
      subscriptionRef: subscriptionRef == null && nullToAbsent
          ? const Value.absent()
          : Value(subscriptionRef),
      dueOn: dueOn == null && nullToAbsent
          ? const Value.absent()
          : Value(dueOn),
      accountRef: accountRef == null && nullToAbsent
          ? const Value.absent()
          : Value(accountRef),
      goalRef: goalRef == null && nullToAbsent
          ? const Value.absent()
          : Value(goalRef),
      putInBy: Value(putInBy),
      maturesOn: maturesOn == null && nullToAbsent
          ? const Value.absent()
          : Value(maturesOn),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
    );
  }

  factory LocalSavingEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSavingEntry(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      kindKey: serializer.fromJson<String>(json['kindKey']),
      heldWith: serializer.fromJson<String>(json['heldWith']),
      amount: serializer.fromJson<double>(json['amount']),
      onDate: serializer.fromJson<String>(json['onDate']),
      source: serializer.fromJson<String>(json['source']),
      subscriptionRef: serializer.fromJson<String?>(json['subscriptionRef']),
      dueOn: serializer.fromJson<String?>(json['dueOn']),
      accountRef: serializer.fromJson<String?>(json['accountRef']),
      goalRef: serializer.fromJson<String?>(json['goalRef']),
      putInBy: serializer.fromJson<String>(json['putInBy']),
      maturesOn: serializer.fromJson<String?>(json['maturesOn']),
      note: serializer.fromJson<String?>(json['note']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'kindKey': serializer.toJson<String>(kindKey),
      'heldWith': serializer.toJson<String>(heldWith),
      'amount': serializer.toJson<double>(amount),
      'onDate': serializer.toJson<String>(onDate),
      'source': serializer.toJson<String>(source),
      'subscriptionRef': serializer.toJson<String?>(subscriptionRef),
      'dueOn': serializer.toJson<String?>(dueOn),
      'accountRef': serializer.toJson<String?>(accountRef),
      'goalRef': serializer.toJson<String?>(goalRef),
      'putInBy': serializer.toJson<String>(putInBy),
      'maturesOn': serializer.toJson<String?>(maturesOn),
      'note': serializer.toJson<String?>(note),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
    };
  }

  LocalSavingEntry copyWith({
    String? id,
    String? homeId,
    String? kindKey,
    String? heldWith,
    double? amount,
    String? onDate,
    String? source,
    Value<String?> subscriptionRef = const Value.absent(),
    Value<String?> dueOn = const Value.absent(),
    Value<String?> accountRef = const Value.absent(),
    Value<String?> goalRef = const Value.absent(),
    String? putInBy,
    Value<String?> maturesOn = const Value.absent(),
    Value<String?> note = const Value.absent(),
    DateTime? createdAt,
    String? createdBy,
  }) => LocalSavingEntry(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    kindKey: kindKey ?? this.kindKey,
    heldWith: heldWith ?? this.heldWith,
    amount: amount ?? this.amount,
    onDate: onDate ?? this.onDate,
    source: source ?? this.source,
    subscriptionRef: subscriptionRef.present
        ? subscriptionRef.value
        : this.subscriptionRef,
    dueOn: dueOn.present ? dueOn.value : this.dueOn,
    accountRef: accountRef.present ? accountRef.value : this.accountRef,
    goalRef: goalRef.present ? goalRef.value : this.goalRef,
    putInBy: putInBy ?? this.putInBy,
    maturesOn: maturesOn.present ? maturesOn.value : this.maturesOn,
    note: note.present ? note.value : this.note,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
  );
  LocalSavingEntry copyWithCompanion(LocalSavingEntriesCompanion data) {
    return LocalSavingEntry(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      kindKey: data.kindKey.present ? data.kindKey.value : this.kindKey,
      heldWith: data.heldWith.present ? data.heldWith.value : this.heldWith,
      amount: data.amount.present ? data.amount.value : this.amount,
      onDate: data.onDate.present ? data.onDate.value : this.onDate,
      source: data.source.present ? data.source.value : this.source,
      subscriptionRef: data.subscriptionRef.present
          ? data.subscriptionRef.value
          : this.subscriptionRef,
      dueOn: data.dueOn.present ? data.dueOn.value : this.dueOn,
      accountRef: data.accountRef.present
          ? data.accountRef.value
          : this.accountRef,
      goalRef: data.goalRef.present ? data.goalRef.value : this.goalRef,
      putInBy: data.putInBy.present ? data.putInBy.value : this.putInBy,
      maturesOn: data.maturesOn.present ? data.maturesOn.value : this.maturesOn,
      note: data.note.present ? data.note.value : this.note,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingEntry(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('kindKey: $kindKey, ')
          ..write('heldWith: $heldWith, ')
          ..write('amount: $amount, ')
          ..write('onDate: $onDate, ')
          ..write('source: $source, ')
          ..write('subscriptionRef: $subscriptionRef, ')
          ..write('dueOn: $dueOn, ')
          ..write('accountRef: $accountRef, ')
          ..write('goalRef: $goalRef, ')
          ..write('putInBy: $putInBy, ')
          ..write('maturesOn: $maturesOn, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    homeId,
    kindKey,
    heldWith,
    amount,
    onDate,
    source,
    subscriptionRef,
    dueOn,
    accountRef,
    goalRef,
    putInBy,
    maturesOn,
    note,
    createdAt,
    createdBy,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSavingEntry &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.kindKey == this.kindKey &&
          other.heldWith == this.heldWith &&
          other.amount == this.amount &&
          other.onDate == this.onDate &&
          other.source == this.source &&
          other.subscriptionRef == this.subscriptionRef &&
          other.dueOn == this.dueOn &&
          other.accountRef == this.accountRef &&
          other.goalRef == this.goalRef &&
          other.putInBy == this.putInBy &&
          other.maturesOn == this.maturesOn &&
          other.note == this.note &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy);
}

class LocalSavingEntriesCompanion extends UpdateCompanion<LocalSavingEntry> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> kindKey;
  final Value<String> heldWith;
  final Value<double> amount;
  final Value<String> onDate;
  final Value<String> source;
  final Value<String?> subscriptionRef;
  final Value<String?> dueOn;
  final Value<String?> accountRef;
  final Value<String?> goalRef;
  final Value<String> putInBy;
  final Value<String?> maturesOn;
  final Value<String?> note;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<int> rowid;
  const LocalSavingEntriesCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.kindKey = const Value.absent(),
    this.heldWith = const Value.absent(),
    this.amount = const Value.absent(),
    this.onDate = const Value.absent(),
    this.source = const Value.absent(),
    this.subscriptionRef = const Value.absent(),
    this.dueOn = const Value.absent(),
    this.accountRef = const Value.absent(),
    this.goalRef = const Value.absent(),
    this.putInBy = const Value.absent(),
    this.maturesOn = const Value.absent(),
    this.note = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSavingEntriesCompanion.insert({
    required String id,
    required String homeId,
    required String kindKey,
    this.heldWith = const Value.absent(),
    required double amount,
    required String onDate,
    required String source,
    this.subscriptionRef = const Value.absent(),
    this.dueOn = const Value.absent(),
    this.accountRef = const Value.absent(),
    this.goalRef = const Value.absent(),
    this.putInBy = const Value.absent(),
    this.maturesOn = const Value.absent(),
    this.note = const Value.absent(),
    required DateTime createdAt,
    required String createdBy,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       kindKey = Value(kindKey),
       amount = Value(amount),
       onDate = Value(onDate),
       source = Value(source),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalSavingEntry> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? kindKey,
    Expression<String>? heldWith,
    Expression<double>? amount,
    Expression<String>? onDate,
    Expression<String>? source,
    Expression<String>? subscriptionRef,
    Expression<String>? dueOn,
    Expression<String>? accountRef,
    Expression<String>? goalRef,
    Expression<String>? putInBy,
    Expression<String>? maturesOn,
    Expression<String>? note,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (kindKey != null) 'kind_key': kindKey,
      if (heldWith != null) 'held_with': heldWith,
      if (amount != null) 'amount': amount,
      if (onDate != null) 'on_date': onDate,
      if (source != null) 'source': source,
      if (subscriptionRef != null) 'subscription_ref': subscriptionRef,
      if (dueOn != null) 'due_on': dueOn,
      if (accountRef != null) 'account_ref': accountRef,
      if (goalRef != null) 'goal_ref': goalRef,
      if (putInBy != null) 'put_in_by': putInBy,
      if (maturesOn != null) 'matures_on': maturesOn,
      if (note != null) 'note': note,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSavingEntriesCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? kindKey,
    Value<String>? heldWith,
    Value<double>? amount,
    Value<String>? onDate,
    Value<String>? source,
    Value<String?>? subscriptionRef,
    Value<String?>? dueOn,
    Value<String?>? accountRef,
    Value<String?>? goalRef,
    Value<String>? putInBy,
    Value<String?>? maturesOn,
    Value<String?>? note,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<int>? rowid,
  }) {
    return LocalSavingEntriesCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      kindKey: kindKey ?? this.kindKey,
      heldWith: heldWith ?? this.heldWith,
      amount: amount ?? this.amount,
      onDate: onDate ?? this.onDate,
      source: source ?? this.source,
      subscriptionRef: subscriptionRef ?? this.subscriptionRef,
      dueOn: dueOn ?? this.dueOn,
      accountRef: accountRef ?? this.accountRef,
      goalRef: goalRef ?? this.goalRef,
      putInBy: putInBy ?? this.putInBy,
      maturesOn: maturesOn ?? this.maturesOn,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (kindKey.present) {
      map['kind_key'] = Variable<String>(kindKey.value);
    }
    if (heldWith.present) {
      map['held_with'] = Variable<String>(heldWith.value);
    }
    if (amount.present) {
      map['amount'] = Variable<double>(amount.value);
    }
    if (onDate.present) {
      map['on_date'] = Variable<String>(onDate.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (subscriptionRef.present) {
      map['subscription_ref'] = Variable<String>(subscriptionRef.value);
    }
    if (dueOn.present) {
      map['due_on'] = Variable<String>(dueOn.value);
    }
    if (accountRef.present) {
      map['account_ref'] = Variable<String>(accountRef.value);
    }
    if (goalRef.present) {
      map['goal_ref'] = Variable<String>(goalRef.value);
    }
    if (putInBy.present) {
      map['put_in_by'] = Variable<String>(putInBy.value);
    }
    if (maturesOn.present) {
      map['matures_on'] = Variable<String>(maturesOn.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingEntriesCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('kindKey: $kindKey, ')
          ..write('heldWith: $heldWith, ')
          ..write('amount: $amount, ')
          ..write('onDate: $onDate, ')
          ..write('source: $source, ')
          ..write('subscriptionRef: $subscriptionRef, ')
          ..write('dueOn: $dueOn, ')
          ..write('accountRef: $accountRef, ')
          ..write('goalRef: $goalRef, ')
          ..write('putInBy: $putInBy, ')
          ..write('maturesOn: $maturesOn, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSavingValuesTable extends LocalSavingValues
    with TableInfo<$LocalSavingValuesTable, LocalSavingValue> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSavingValuesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _homeIdMeta = const VerificationMeta('homeId');
  @override
  late final GeneratedColumn<String> homeId = GeneratedColumn<String>(
    'home_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindKeyMeta = const VerificationMeta(
    'kindKey',
  );
  @override
  late final GeneratedColumn<String> kindKey = GeneratedColumn<String>(
    'kind_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _worthMeta = const VerificationMeta('worth');
  @override
  late final GeneratedColumn<double> worth = GeneratedColumn<double>(
    'worth',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _asOnMeta = const VerificationMeta('asOn');
  @override
  late final GeneratedColumn<String> asOn = GeneratedColumn<String>(
    'as_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    homeId,
    kindKey,
    worth,
    asOn,
    createdAt,
    createdBy,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_saving_values';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalSavingValue> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('home_id')) {
      context.handle(
        _homeIdMeta,
        homeId.isAcceptableOrUnknown(data['home_id']!, _homeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeIdMeta);
    }
    if (data.containsKey('kind_key')) {
      context.handle(
        _kindKeyMeta,
        kindKey.isAcceptableOrUnknown(data['kind_key']!, _kindKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_kindKeyMeta);
    }
    if (data.containsKey('worth')) {
      context.handle(
        _worthMeta,
        worth.isAcceptableOrUnknown(data['worth']!, _worthMeta),
      );
    } else if (isInserting) {
      context.missing(_worthMeta);
    }
    if (data.containsKey('as_on')) {
      context.handle(
        _asOnMeta,
        asOn.isAcceptableOrUnknown(data['as_on']!, _asOnMeta),
      );
    } else if (isInserting) {
      context.missing(_asOnMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalSavingValue map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSavingValue(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      homeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_id'],
      )!,
      kindKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind_key'],
      )!,
      worth: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}worth'],
      )!,
      asOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}as_on'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
    );
  }

  @override
  $LocalSavingValuesTable createAlias(String alias) {
    return $LocalSavingValuesTable(attachedDatabase, alias);
  }
}

class LocalSavingValue extends DataClass
    implements Insertable<LocalSavingValue> {
  final String id;
  final String homeId;
  final String kindKey;
  final double worth;
  final String asOn;
  final DateTime createdAt;
  final String createdBy;
  const LocalSavingValue({
    required this.id,
    required this.homeId,
    required this.kindKey,
    required this.worth,
    required this.asOn,
    required this.createdAt,
    required this.createdBy,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['home_id'] = Variable<String>(homeId);
    map['kind_key'] = Variable<String>(kindKey);
    map['worth'] = Variable<double>(worth);
    map['as_on'] = Variable<String>(asOn);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['created_by'] = Variable<String>(createdBy);
    return map;
  }

  LocalSavingValuesCompanion toCompanion(bool nullToAbsent) {
    return LocalSavingValuesCompanion(
      id: Value(id),
      homeId: Value(homeId),
      kindKey: Value(kindKey),
      worth: Value(worth),
      asOn: Value(asOn),
      createdAt: Value(createdAt),
      createdBy: Value(createdBy),
    );
  }

  factory LocalSavingValue.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSavingValue(
      id: serializer.fromJson<String>(json['id']),
      homeId: serializer.fromJson<String>(json['homeId']),
      kindKey: serializer.fromJson<String>(json['kindKey']),
      worth: serializer.fromJson<double>(json['worth']),
      asOn: serializer.fromJson<String>(json['asOn']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'homeId': serializer.toJson<String>(homeId),
      'kindKey': serializer.toJson<String>(kindKey),
      'worth': serializer.toJson<double>(worth),
      'asOn': serializer.toJson<String>(asOn),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'createdBy': serializer.toJson<String>(createdBy),
    };
  }

  LocalSavingValue copyWith({
    String? id,
    String? homeId,
    String? kindKey,
    double? worth,
    String? asOn,
    DateTime? createdAt,
    String? createdBy,
  }) => LocalSavingValue(
    id: id ?? this.id,
    homeId: homeId ?? this.homeId,
    kindKey: kindKey ?? this.kindKey,
    worth: worth ?? this.worth,
    asOn: asOn ?? this.asOn,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
  );
  LocalSavingValue copyWithCompanion(LocalSavingValuesCompanion data) {
    return LocalSavingValue(
      id: data.id.present ? data.id.value : this.id,
      homeId: data.homeId.present ? data.homeId.value : this.homeId,
      kindKey: data.kindKey.present ? data.kindKey.value : this.kindKey,
      worth: data.worth.present ? data.worth.value : this.worth,
      asOn: data.asOn.present ? data.asOn.value : this.asOn,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingValue(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('kindKey: $kindKey, ')
          ..write('worth: $worth, ')
          ..write('asOn: $asOn, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, homeId, kindKey, worth, asOn, createdAt, createdBy);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSavingValue &&
          other.id == this.id &&
          other.homeId == this.homeId &&
          other.kindKey == this.kindKey &&
          other.worth == this.worth &&
          other.asOn == this.asOn &&
          other.createdAt == this.createdAt &&
          other.createdBy == this.createdBy);
}

class LocalSavingValuesCompanion extends UpdateCompanion<LocalSavingValue> {
  final Value<String> id;
  final Value<String> homeId;
  final Value<String> kindKey;
  final Value<double> worth;
  final Value<String> asOn;
  final Value<DateTime> createdAt;
  final Value<String> createdBy;
  final Value<int> rowid;
  const LocalSavingValuesCompanion({
    this.id = const Value.absent(),
    this.homeId = const Value.absent(),
    this.kindKey = const Value.absent(),
    this.worth = const Value.absent(),
    this.asOn = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSavingValuesCompanion.insert({
    required String id,
    required String homeId,
    required String kindKey,
    required double worth,
    required String asOn,
    required DateTime createdAt,
    required String createdBy,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       homeId = Value(homeId),
       kindKey = Value(kindKey),
       worth = Value(worth),
       asOn = Value(asOn),
       createdAt = Value(createdAt),
       createdBy = Value(createdBy);
  static Insertable<LocalSavingValue> custom({
    Expression<String>? id,
    Expression<String>? homeId,
    Expression<String>? kindKey,
    Expression<double>? worth,
    Expression<String>? asOn,
    Expression<DateTime>? createdAt,
    Expression<String>? createdBy,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (homeId != null) 'home_id': homeId,
      if (kindKey != null) 'kind_key': kindKey,
      if (worth != null) 'worth': worth,
      if (asOn != null) 'as_on': asOn,
      if (createdAt != null) 'created_at': createdAt,
      if (createdBy != null) 'created_by': createdBy,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSavingValuesCompanion copyWith({
    Value<String>? id,
    Value<String>? homeId,
    Value<String>? kindKey,
    Value<double>? worth,
    Value<String>? asOn,
    Value<DateTime>? createdAt,
    Value<String>? createdBy,
    Value<int>? rowid,
  }) {
    return LocalSavingValuesCompanion(
      id: id ?? this.id,
      homeId: homeId ?? this.homeId,
      kindKey: kindKey ?? this.kindKey,
      worth: worth ?? this.worth,
      asOn: asOn ?? this.asOn,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (homeId.present) {
      map['home_id'] = Variable<String>(homeId.value);
    }
    if (kindKey.present) {
      map['kind_key'] = Variable<String>(kindKey.value);
    }
    if (worth.present) {
      map['worth'] = Variable<double>(worth.value);
    }
    if (asOn.present) {
      map['as_on'] = Variable<String>(asOn.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingValuesCompanion(')
          ..write('id: $id, ')
          ..write('homeId: $homeId, ')
          ..write('kindKey: $kindKey, ')
          ..write('worth: $worth, ')
          ..write('asOn: $asOn, ')
          ..write('createdAt: $createdAt, ')
          ..write('createdBy: $createdBy, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $LocalHomesTable localHomes = $LocalHomesTable(this);
  late final $LocalListsTable localLists = $LocalListsTable(this);
  late final $LocalListItemsTable localListItems = $LocalListItemsTable(this);
  late final $LocalSubscriptionsTable localSubscriptions =
      $LocalSubscriptionsTable(this);
  late final $LocalExpensesTable localExpenses = $LocalExpensesTable(this);
  late final $LocalHabitsTable localHabits = $LocalHabitsTable(this);
  late final $LocalHabitCheckinsTable localHabitCheckins =
      $LocalHabitCheckinsTable(this);
  late final $LocalCalendarEventsTable localCalendarEvents =
      $LocalCalendarEventsTable(this);
  late final $LocalOutboxEventsTable localOutboxEvents =
      $LocalOutboxEventsTable(this);
  late final $LocalActivityEventsTable localActivityEvents =
      $LocalActivityEventsTable(this);
  late final $LocalNotificationPreferencesTable localNotificationPreferences =
      $LocalNotificationPreferencesTable(this);
  late final $LocalRoadmapItemsTable localRoadmapItems =
      $LocalRoadmapItemsTable(this);
  late final $LocalRoutinesTable localRoutines = $LocalRoutinesTable(this);
  late final $LocalRoutineEventsTable localRoutineEvents =
      $LocalRoutineEventsTable(this);
  late final $LocalAppliedEventsTable localAppliedEvents =
      $LocalAppliedEventsTable(this);
  late final $LocalDeletedTombstonesTable localDeletedTombstones =
      $LocalDeletedTombstonesTable(this);
  late final $LocalCheckinRemindersTable localCheckinReminders =
      $LocalCheckinRemindersTable(this);
  late final $LocalPetsTable localPets = $LocalPetsTable(this);
  late final $LocalPetTagsTable localPetTags = $LocalPetTagsTable(this);
  late final $LocalHomeLayoutsTable localHomeLayouts = $LocalHomeLayoutsTable(
    this,
  );
  late final $LocalBudgetMonthsTable localBudgetMonths =
      $LocalBudgetMonthsTable(this);
  late final $LocalIncomesTable localIncomes = $LocalIncomesTable(this);
  late final $LocalIncomeAmountsTable localIncomeAmounts =
      $LocalIncomeAmountsTable(this);
  late final $LocalIncomeReceiptsTable localIncomeReceipts =
      $LocalIncomeReceiptsTable(this);
  late final $LocalMoneyDateMarksTable localMoneyDateMarks =
      $LocalMoneyDateMarksTable(this);
  late final $LocalPayAllocationsTable localPayAllocations =
      $LocalPayAllocationsTable(this);
  late final $LocalCommitmentPaymentsTable localCommitmentPayments =
      $LocalCommitmentPaymentsTable(this);
  late final $LocalAccountsTable localAccounts = $LocalAccountsTable(this);
  late final $LocalStatementChecksTable localStatementChecks =
      $LocalStatementChecksTable(this);
  late final $LocalSavingKindsTable localSavingKinds = $LocalSavingKindsTable(
    this,
  );
  late final $LocalSavingGoalsTable localSavingGoals = $LocalSavingGoalsTable(
    this,
  );
  late final $LocalSavingPlansTable localSavingPlans = $LocalSavingPlansTable(
    this,
  );
  late final $LocalSavingEntriesTable localSavingEntries =
      $LocalSavingEntriesTable(this);
  late final $LocalSavingValuesTable localSavingValues =
      $LocalSavingValuesTable(this);
  late final Index idxLocalPetTagsRecord = Index(
    'idx_local_pet_tags_record',
    'CREATE INDEX idx_local_pet_tags_record ON local_pet_tags (record_kind, record_id)',
  );
  late final Index idxLocalIncomesHome = Index(
    'idx_local_incomes_home',
    'CREATE INDEX idx_local_incomes_home ON local_incomes (home_id)',
  );
  late final Index idxLocalPayAllocationsHome = Index(
    'idx_local_pay_allocations_home',
    'CREATE INDEX idx_local_pay_allocations_home ON local_pay_allocations (home_id)',
  );
  late final Index idxLocalCommitmentPaymentsSub = Index(
    'idx_local_commitment_payments_sub',
    'CREATE INDEX idx_local_commitment_payments_sub ON local_commitment_payments (subscription_id)',
  );
  late final Index idxLocalAccountsHome = Index(
    'idx_local_accounts_home',
    'CREATE INDEX idx_local_accounts_home ON local_accounts (home_id)',
  );
  late final Index idxLocalStatementChecksAccount = Index(
    'idx_local_statement_checks_account',
    'CREATE INDEX idx_local_statement_checks_account ON local_statement_checks (account_id)',
  );
  late final Index idxLocalSavingKindsHome = Index(
    'idx_local_saving_kinds_home',
    'CREATE INDEX idx_local_saving_kinds_home ON local_saving_kinds (home_id)',
  );
  late final Index idxLocalSavingGoalsHome = Index(
    'idx_local_saving_goals_home',
    'CREATE INDEX idx_local_saving_goals_home ON local_saving_goals (home_id)',
  );
  late final Index idxLocalSavingPlansGoal = Index(
    'idx_local_saving_plans_goal',
    'CREATE INDEX idx_local_saving_plans_goal ON local_saving_plans (goal_ref)',
  );
  late final Index idxLocalSavingEntriesHomeDate = Index(
    'idx_local_saving_entries_home_date',
    'CREATE INDEX idx_local_saving_entries_home_date ON local_saving_entries (home_id, on_date)',
  );
  late final Index idxLocalSavingEntriesGoal = Index(
    'idx_local_saving_entries_goal',
    'CREATE INDEX idx_local_saving_entries_goal ON local_saving_entries (goal_ref)',
  );
  late final Index idxLocalSavingValuesHomeKind = Index(
    'idx_local_saving_values_home_kind',
    'CREATE INDEX idx_local_saving_values_home_kind ON local_saving_values (home_id, kind_key, as_on)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    localHomes,
    localLists,
    localListItems,
    localSubscriptions,
    localExpenses,
    localHabits,
    localHabitCheckins,
    localCalendarEvents,
    localOutboxEvents,
    localActivityEvents,
    localNotificationPreferences,
    localRoadmapItems,
    localRoutines,
    localRoutineEvents,
    localAppliedEvents,
    localDeletedTombstones,
    localCheckinReminders,
    localPets,
    localPetTags,
    localHomeLayouts,
    localBudgetMonths,
    localIncomes,
    localIncomeAmounts,
    localIncomeReceipts,
    localMoneyDateMarks,
    localPayAllocations,
    localCommitmentPayments,
    localAccounts,
    localStatementChecks,
    localSavingKinds,
    localSavingGoals,
    localSavingPlans,
    localSavingEntries,
    localSavingValues,
    idxLocalPetTagsRecord,
    idxLocalIncomesHome,
    idxLocalPayAllocationsHome,
    idxLocalCommitmentPaymentsSub,
    idxLocalAccountsHome,
    idxLocalStatementChecksAccount,
    idxLocalSavingKindsHome,
    idxLocalSavingGoalsHome,
    idxLocalSavingPlansGoal,
    idxLocalSavingEntriesHomeDate,
    idxLocalSavingEntriesGoal,
    idxLocalSavingValuesHomeKind,
  ];
}

typedef $$LocalHomesTableCreateCompanionBuilder =
    LocalHomesCompanion Function({
      required String id,
      required String name,
      Value<String?> description,
      Value<String?> icon,
      Value<String> currency,
      Value<double?> monthlyBudget,
      Value<DateTime?> anniversaryDate,
      required DateTime createdAt,
      required String createdBy,
      Value<int> rowid,
    });
typedef $$LocalHomesTableUpdateCompanionBuilder =
    LocalHomesCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String?> description,
      Value<String?> icon,
      Value<String> currency,
      Value<double?> monthlyBudget,
      Value<DateTime?> anniversaryDate,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<int> rowid,
    });

class $$LocalHomesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalHomesTable> {
  $$LocalHomesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get monthlyBudget => $composableBuilder(
    column: $table.monthlyBudget,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get anniversaryDate => $composableBuilder(
    column: $table.anniversaryDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalHomesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalHomesTable> {
  $$LocalHomesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get monthlyBudget => $composableBuilder(
    column: $table.monthlyBudget,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get anniversaryDate => $composableBuilder(
    column: $table.anniversaryDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalHomesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalHomesTable> {
  $$LocalHomesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<double> get monthlyBudget => $composableBuilder(
    column: $table.monthlyBudget,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get anniversaryDate => $composableBuilder(
    column: $table.anniversaryDate,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);
}

class $$LocalHomesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalHomesTable,
          LocalHome,
          $$LocalHomesTableFilterComposer,
          $$LocalHomesTableOrderingComposer,
          $$LocalHomesTableAnnotationComposer,
          $$LocalHomesTableCreateCompanionBuilder,
          $$LocalHomesTableUpdateCompanionBuilder,
          (
            LocalHome,
            BaseReferences<_$AppDatabase, $LocalHomesTable, LocalHome>,
          ),
          LocalHome,
          PrefetchHooks Function()
        > {
  $$LocalHomesTableTableManager(_$AppDatabase db, $LocalHomesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalHomesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalHomesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalHomesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<String?> icon = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<double?> monthlyBudget = const Value.absent(),
                Value<DateTime?> anniversaryDate = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalHomesCompanion(
                id: id,
                name: name,
                description: description,
                icon: icon,
                currency: currency,
                monthlyBudget: monthlyBudget,
                anniversaryDate: anniversaryDate,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String?> description = const Value.absent(),
                Value<String?> icon = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<double?> monthlyBudget = const Value.absent(),
                Value<DateTime?> anniversaryDate = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                Value<int> rowid = const Value.absent(),
              }) => LocalHomesCompanion.insert(
                id: id,
                name: name,
                description: description,
                icon: icon,
                currency: currency,
                monthlyBudget: monthlyBudget,
                anniversaryDate: anniversaryDate,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalHomesTable, LocalHome>(table),
                  BaseReferences<_$AppDatabase, $LocalHomesTable, LocalHome>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalHomesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalHomesTable,
      LocalHome,
      $$LocalHomesTableFilterComposer,
      $$LocalHomesTableOrderingComposer,
      $$LocalHomesTableAnnotationComposer,
      $$LocalHomesTableCreateCompanionBuilder,
      $$LocalHomesTableUpdateCompanionBuilder,
      (LocalHome, BaseReferences<_$AppDatabase, $LocalHomesTable, LocalHome>),
      LocalHome,
      PrefetchHooks Function()
    >;
typedef $$LocalListsTableCreateCompanionBuilder =
    LocalListsCompanion Function({
      required String id,
      required String homeId,
      required String name,
      Value<bool> isArchived,
      required DateTime createdAt,
      required String createdBy,
      Value<int> rowid,
    });
typedef $$LocalListsTableUpdateCompanionBuilder =
    LocalListsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> name,
      Value<bool> isArchived,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<int> rowid,
    });

class $$LocalListsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalListsTable> {
  $$LocalListsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalListsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalListsTable> {
  $$LocalListsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalListsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalListsTable> {
  $$LocalListsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);
}

class $$LocalListsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalListsTable,
          LocalList,
          $$LocalListsTableFilterComposer,
          $$LocalListsTableOrderingComposer,
          $$LocalListsTableAnnotationComposer,
          $$LocalListsTableCreateCompanionBuilder,
          $$LocalListsTableUpdateCompanionBuilder,
          (
            LocalList,
            BaseReferences<_$AppDatabase, $LocalListsTable, LocalList>,
          ),
          LocalList,
          PrefetchHooks Function()
        > {
  $$LocalListsTableTableManager(_$AppDatabase db, $LocalListsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalListsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalListsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalListsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<bool> isArchived = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalListsCompanion(
                id: id,
                homeId: homeId,
                name: name,
                isArchived: isArchived,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String name,
                Value<bool> isArchived = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                Value<int> rowid = const Value.absent(),
              }) => LocalListsCompanion.insert(
                id: id,
                homeId: homeId,
                name: name,
                isArchived: isArchived,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalListsTable, LocalList>(table),
                  BaseReferences<_$AppDatabase, $LocalListsTable, LocalList>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalListsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalListsTable,
      LocalList,
      $$LocalListsTableFilterComposer,
      $$LocalListsTableOrderingComposer,
      $$LocalListsTableAnnotationComposer,
      $$LocalListsTableCreateCompanionBuilder,
      $$LocalListsTableUpdateCompanionBuilder,
      (LocalList, BaseReferences<_$AppDatabase, $LocalListsTable, LocalList>),
      LocalList,
      PrefetchHooks Function()
    >;
typedef $$LocalListItemsTableCreateCompanionBuilder =
    LocalListItemsCompanion Function({
      required String id,
      required String homeId,
      required String listId,
      required String title,
      Value<String?> notes,
      Value<DateTime?> dueDate,
      Value<bool> isCompleted,
      Value<DateTime?> completedAt,
      Value<String?> completedBy,
      required DateTime createdAt,
      required String createdBy,
      Value<String?> owner,
      Value<int> rowid,
    });
typedef $$LocalListItemsTableUpdateCompanionBuilder =
    LocalListItemsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> listId,
      Value<String> title,
      Value<String?> notes,
      Value<DateTime?> dueDate,
      Value<bool> isCompleted,
      Value<DateTime?> completedAt,
      Value<String?> completedBy,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<String?> owner,
      Value<int> rowid,
    });

class $$LocalListItemsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalListItemsTable> {
  $$LocalListItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get listId => $composableBuilder(
    column: $table.listId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isCompleted => $composableBuilder(
    column: $table.isCompleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get completedBy => $composableBuilder(
    column: $table.completedBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get owner => $composableBuilder(
    column: $table.owner,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalListItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalListItemsTable> {
  $$LocalListItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get listId => $composableBuilder(
    column: $table.listId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isCompleted => $composableBuilder(
    column: $table.isCompleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get completedBy => $composableBuilder(
    column: $table.completedBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get owner => $composableBuilder(
    column: $table.owner,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalListItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalListItemsTable> {
  $$LocalListItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get listId =>
      $composableBuilder(column: $table.listId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<DateTime> get dueDate =>
      $composableBuilder(column: $table.dueDate, builder: (column) => column);

  GeneratedColumn<bool> get isCompleted => $composableBuilder(
    column: $table.isCompleted,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get completedBy => $composableBuilder(
    column: $table.completedBy,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<String> get owner =>
      $composableBuilder(column: $table.owner, builder: (column) => column);
}

class $$LocalListItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalListItemsTable,
          LocalListItem,
          $$LocalListItemsTableFilterComposer,
          $$LocalListItemsTableOrderingComposer,
          $$LocalListItemsTableAnnotationComposer,
          $$LocalListItemsTableCreateCompanionBuilder,
          $$LocalListItemsTableUpdateCompanionBuilder,
          (
            LocalListItem,
            BaseReferences<_$AppDatabase, $LocalListItemsTable, LocalListItem>,
          ),
          LocalListItem,
          PrefetchHooks Function()
        > {
  $$LocalListItemsTableTableManager(
    _$AppDatabase db,
    $LocalListItemsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalListItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalListItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalListItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> listId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<DateTime?> dueDate = const Value.absent(),
                Value<bool> isCompleted = const Value.absent(),
                Value<DateTime?> completedAt = const Value.absent(),
                Value<String?> completedBy = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<String?> owner = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalListItemsCompanion(
                id: id,
                homeId: homeId,
                listId: listId,
                title: title,
                notes: notes,
                dueDate: dueDate,
                isCompleted: isCompleted,
                completedAt: completedAt,
                completedBy: completedBy,
                createdAt: createdAt,
                createdBy: createdBy,
                owner: owner,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String listId,
                required String title,
                Value<String?> notes = const Value.absent(),
                Value<DateTime?> dueDate = const Value.absent(),
                Value<bool> isCompleted = const Value.absent(),
                Value<DateTime?> completedAt = const Value.absent(),
                Value<String?> completedBy = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                Value<String?> owner = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalListItemsCompanion.insert(
                id: id,
                homeId: homeId,
                listId: listId,
                title: title,
                notes: notes,
                dueDate: dueDate,
                isCompleted: isCompleted,
                completedAt: completedAt,
                completedBy: completedBy,
                createdAt: createdAt,
                createdBy: createdBy,
                owner: owner,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalListItemsTable, LocalListItem>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalListItemsTable,
                    LocalListItem
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalListItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalListItemsTable,
      LocalListItem,
      $$LocalListItemsTableFilterComposer,
      $$LocalListItemsTableOrderingComposer,
      $$LocalListItemsTableAnnotationComposer,
      $$LocalListItemsTableCreateCompanionBuilder,
      $$LocalListItemsTableUpdateCompanionBuilder,
      (
        LocalListItem,
        BaseReferences<_$AppDatabase, $LocalListItemsTable, LocalListItem>,
      ),
      LocalListItem,
      PrefetchHooks Function()
    >;
typedef $$LocalSubscriptionsTableCreateCompanionBuilder =
    LocalSubscriptionsCompanion Function({
      required String id,
      required String homeId,
      required String name,
      required double amount,
      Value<String> currency,
      Value<String> billingCycle,
      required DateTime nextBillingDate,
      Value<String?> category,
      Value<bool> isActive,
      Value<bool> isPrivate,
      Value<String?> createdBy,
      required DateTime createdAt,
      Value<DateTime?> endDate,
      Value<String?> paidBy,
      Value<String?> financedThrough,
      Value<int?> totalInstallments,
      Value<int?> paidInstallments,
      Value<String?> kind,
      Value<String?> loanType,
      Value<String?> lender,
      Value<int?> dueDay,
      Value<String?> markedHow,
      Value<String?> whoPays,
      Value<String?> splitJson,
      Value<int?> remindDaysBefore,
      Value<String?> firstEmiMonth,
      Value<double?> loanAmount,
      Value<double?> interestRate,
      Value<String?> interestKind,
      Value<double?> boughtFor,
      Value<String?> loanAccountLast4,
      Value<String?> orderNumber,
      Value<DateTime?> lastCheckedAt,
      Value<double?> lastAmount,
      Value<String?> accountRef,
      Value<DateTime?> closedAt,
      Value<String?> closedHow,
      Value<int> rowid,
    });
typedef $$LocalSubscriptionsTableUpdateCompanionBuilder =
    LocalSubscriptionsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> name,
      Value<double> amount,
      Value<String> currency,
      Value<String> billingCycle,
      Value<DateTime> nextBillingDate,
      Value<String?> category,
      Value<bool> isActive,
      Value<bool> isPrivate,
      Value<String?> createdBy,
      Value<DateTime> createdAt,
      Value<DateTime?> endDate,
      Value<String?> paidBy,
      Value<String?> financedThrough,
      Value<int?> totalInstallments,
      Value<int?> paidInstallments,
      Value<String?> kind,
      Value<String?> loanType,
      Value<String?> lender,
      Value<int?> dueDay,
      Value<String?> markedHow,
      Value<String?> whoPays,
      Value<String?> splitJson,
      Value<int?> remindDaysBefore,
      Value<String?> firstEmiMonth,
      Value<double?> loanAmount,
      Value<double?> interestRate,
      Value<String?> interestKind,
      Value<double?> boughtFor,
      Value<String?> loanAccountLast4,
      Value<String?> orderNumber,
      Value<DateTime?> lastCheckedAt,
      Value<double?> lastAmount,
      Value<String?> accountRef,
      Value<DateTime?> closedAt,
      Value<String?> closedHow,
      Value<int> rowid,
    });

class $$LocalSubscriptionsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSubscriptionsTable> {
  $$LocalSubscriptionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get billingCycle => $composableBuilder(
    column: $table.billingCycle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get nextBillingDate => $composableBuilder(
    column: $table.nextBillingDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPrivate => $composableBuilder(
    column: $table.isPrivate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paidBy => $composableBuilder(
    column: $table.paidBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get financedThrough => $composableBuilder(
    column: $table.financedThrough,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalInstallments => $composableBuilder(
    column: $table.totalInstallments,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get paidInstallments => $composableBuilder(
    column: $table.paidInstallments,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get loanType => $composableBuilder(
    column: $table.loanType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lender => $composableBuilder(
    column: $table.lender,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dueDay => $composableBuilder(
    column: $table.dueDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get markedHow => $composableBuilder(
    column: $table.markedHow,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get whoPays => $composableBuilder(
    column: $table.whoPays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get splitJson => $composableBuilder(
    column: $table.splitJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get remindDaysBefore => $composableBuilder(
    column: $table.remindDaysBefore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get firstEmiMonth => $composableBuilder(
    column: $table.firstEmiMonth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get loanAmount => $composableBuilder(
    column: $table.loanAmount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get interestRate => $composableBuilder(
    column: $table.interestRate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get interestKind => $composableBuilder(
    column: $table.interestKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get boughtFor => $composableBuilder(
    column: $table.boughtFor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get loanAccountLast4 => $composableBuilder(
    column: $table.loanAccountLast4,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get orderNumber => $composableBuilder(
    column: $table.orderNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastCheckedAt => $composableBuilder(
    column: $table.lastCheckedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lastAmount => $composableBuilder(
    column: $table.lastAmount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get closedAt => $composableBuilder(
    column: $table.closedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get closedHow => $composableBuilder(
    column: $table.closedHow,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSubscriptionsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSubscriptionsTable> {
  $$LocalSubscriptionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get billingCycle => $composableBuilder(
    column: $table.billingCycle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get nextBillingDate => $composableBuilder(
    column: $table.nextBillingDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPrivate => $composableBuilder(
    column: $table.isPrivate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paidBy => $composableBuilder(
    column: $table.paidBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get financedThrough => $composableBuilder(
    column: $table.financedThrough,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalInstallments => $composableBuilder(
    column: $table.totalInstallments,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get paidInstallments => $composableBuilder(
    column: $table.paidInstallments,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get loanType => $composableBuilder(
    column: $table.loanType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lender => $composableBuilder(
    column: $table.lender,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dueDay => $composableBuilder(
    column: $table.dueDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get markedHow => $composableBuilder(
    column: $table.markedHow,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get whoPays => $composableBuilder(
    column: $table.whoPays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get splitJson => $composableBuilder(
    column: $table.splitJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get remindDaysBefore => $composableBuilder(
    column: $table.remindDaysBefore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get firstEmiMonth => $composableBuilder(
    column: $table.firstEmiMonth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get loanAmount => $composableBuilder(
    column: $table.loanAmount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get interestRate => $composableBuilder(
    column: $table.interestRate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get interestKind => $composableBuilder(
    column: $table.interestKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get boughtFor => $composableBuilder(
    column: $table.boughtFor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get loanAccountLast4 => $composableBuilder(
    column: $table.loanAccountLast4,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get orderNumber => $composableBuilder(
    column: $table.orderNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastCheckedAt => $composableBuilder(
    column: $table.lastCheckedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lastAmount => $composableBuilder(
    column: $table.lastAmount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get closedAt => $composableBuilder(
    column: $table.closedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get closedHow => $composableBuilder(
    column: $table.closedHow,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSubscriptionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSubscriptionsTable> {
  $$LocalSubscriptionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<double> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<String> get billingCycle => $composableBuilder(
    column: $table.billingCycle,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get nextBillingDate => $composableBuilder(
    column: $table.nextBillingDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => column);

  GeneratedColumn<bool> get isPrivate =>
      $composableBuilder(column: $table.isPrivate, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get endDate =>
      $composableBuilder(column: $table.endDate, builder: (column) => column);

  GeneratedColumn<String> get paidBy =>
      $composableBuilder(column: $table.paidBy, builder: (column) => column);

  GeneratedColumn<String> get financedThrough => $composableBuilder(
    column: $table.financedThrough,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalInstallments => $composableBuilder(
    column: $table.totalInstallments,
    builder: (column) => column,
  );

  GeneratedColumn<int> get paidInstallments => $composableBuilder(
    column: $table.paidInstallments,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get loanType =>
      $composableBuilder(column: $table.loanType, builder: (column) => column);

  GeneratedColumn<String> get lender =>
      $composableBuilder(column: $table.lender, builder: (column) => column);

  GeneratedColumn<int> get dueDay =>
      $composableBuilder(column: $table.dueDay, builder: (column) => column);

  GeneratedColumn<String> get markedHow =>
      $composableBuilder(column: $table.markedHow, builder: (column) => column);

  GeneratedColumn<String> get whoPays =>
      $composableBuilder(column: $table.whoPays, builder: (column) => column);

  GeneratedColumn<String> get splitJson =>
      $composableBuilder(column: $table.splitJson, builder: (column) => column);

  GeneratedColumn<int> get remindDaysBefore => $composableBuilder(
    column: $table.remindDaysBefore,
    builder: (column) => column,
  );

  GeneratedColumn<String> get firstEmiMonth => $composableBuilder(
    column: $table.firstEmiMonth,
    builder: (column) => column,
  );

  GeneratedColumn<double> get loanAmount => $composableBuilder(
    column: $table.loanAmount,
    builder: (column) => column,
  );

  GeneratedColumn<double> get interestRate => $composableBuilder(
    column: $table.interestRate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get interestKind => $composableBuilder(
    column: $table.interestKind,
    builder: (column) => column,
  );

  GeneratedColumn<double> get boughtFor =>
      $composableBuilder(column: $table.boughtFor, builder: (column) => column);

  GeneratedColumn<String> get loanAccountLast4 => $composableBuilder(
    column: $table.loanAccountLast4,
    builder: (column) => column,
  );

  GeneratedColumn<String> get orderNumber => $composableBuilder(
    column: $table.orderNumber,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastCheckedAt => $composableBuilder(
    column: $table.lastCheckedAt,
    builder: (column) => column,
  );

  GeneratedColumn<double> get lastAmount => $composableBuilder(
    column: $table.lastAmount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get closedAt =>
      $composableBuilder(column: $table.closedAt, builder: (column) => column);

  GeneratedColumn<String> get closedHow =>
      $composableBuilder(column: $table.closedHow, builder: (column) => column);
}

class $$LocalSubscriptionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalSubscriptionsTable,
          LocalSubscription,
          $$LocalSubscriptionsTableFilterComposer,
          $$LocalSubscriptionsTableOrderingComposer,
          $$LocalSubscriptionsTableAnnotationComposer,
          $$LocalSubscriptionsTableCreateCompanionBuilder,
          $$LocalSubscriptionsTableUpdateCompanionBuilder,
          (
            LocalSubscription,
            BaseReferences<
              _$AppDatabase,
              $LocalSubscriptionsTable,
              LocalSubscription
            >,
          ),
          LocalSubscription,
          PrefetchHooks Function()
        > {
  $$LocalSubscriptionsTableTableManager(
    _$AppDatabase db,
    $LocalSubscriptionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSubscriptionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSubscriptionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSubscriptionsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<double> amount = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<String> billingCycle = const Value.absent(),
                Value<DateTime> nextBillingDate = const Value.absent(),
                Value<String?> category = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<bool> isPrivate = const Value.absent(),
                Value<String?> createdBy = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime?> endDate = const Value.absent(),
                Value<String?> paidBy = const Value.absent(),
                Value<String?> financedThrough = const Value.absent(),
                Value<int?> totalInstallments = const Value.absent(),
                Value<int?> paidInstallments = const Value.absent(),
                Value<String?> kind = const Value.absent(),
                Value<String?> loanType = const Value.absent(),
                Value<String?> lender = const Value.absent(),
                Value<int?> dueDay = const Value.absent(),
                Value<String?> markedHow = const Value.absent(),
                Value<String?> whoPays = const Value.absent(),
                Value<String?> splitJson = const Value.absent(),
                Value<int?> remindDaysBefore = const Value.absent(),
                Value<String?> firstEmiMonth = const Value.absent(),
                Value<double?> loanAmount = const Value.absent(),
                Value<double?> interestRate = const Value.absent(),
                Value<String?> interestKind = const Value.absent(),
                Value<double?> boughtFor = const Value.absent(),
                Value<String?> loanAccountLast4 = const Value.absent(),
                Value<String?> orderNumber = const Value.absent(),
                Value<DateTime?> lastCheckedAt = const Value.absent(),
                Value<double?> lastAmount = const Value.absent(),
                Value<String?> accountRef = const Value.absent(),
                Value<DateTime?> closedAt = const Value.absent(),
                Value<String?> closedHow = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSubscriptionsCompanion(
                id: id,
                homeId: homeId,
                name: name,
                amount: amount,
                currency: currency,
                billingCycle: billingCycle,
                nextBillingDate: nextBillingDate,
                category: category,
                isActive: isActive,
                isPrivate: isPrivate,
                createdBy: createdBy,
                createdAt: createdAt,
                endDate: endDate,
                paidBy: paidBy,
                financedThrough: financedThrough,
                totalInstallments: totalInstallments,
                paidInstallments: paidInstallments,
                kind: kind,
                loanType: loanType,
                lender: lender,
                dueDay: dueDay,
                markedHow: markedHow,
                whoPays: whoPays,
                splitJson: splitJson,
                remindDaysBefore: remindDaysBefore,
                firstEmiMonth: firstEmiMonth,
                loanAmount: loanAmount,
                interestRate: interestRate,
                interestKind: interestKind,
                boughtFor: boughtFor,
                loanAccountLast4: loanAccountLast4,
                orderNumber: orderNumber,
                lastCheckedAt: lastCheckedAt,
                lastAmount: lastAmount,
                accountRef: accountRef,
                closedAt: closedAt,
                closedHow: closedHow,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String name,
                required double amount,
                Value<String> currency = const Value.absent(),
                Value<String> billingCycle = const Value.absent(),
                required DateTime nextBillingDate,
                Value<String?> category = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<bool> isPrivate = const Value.absent(),
                Value<String?> createdBy = const Value.absent(),
                required DateTime createdAt,
                Value<DateTime?> endDate = const Value.absent(),
                Value<String?> paidBy = const Value.absent(),
                Value<String?> financedThrough = const Value.absent(),
                Value<int?> totalInstallments = const Value.absent(),
                Value<int?> paidInstallments = const Value.absent(),
                Value<String?> kind = const Value.absent(),
                Value<String?> loanType = const Value.absent(),
                Value<String?> lender = const Value.absent(),
                Value<int?> dueDay = const Value.absent(),
                Value<String?> markedHow = const Value.absent(),
                Value<String?> whoPays = const Value.absent(),
                Value<String?> splitJson = const Value.absent(),
                Value<int?> remindDaysBefore = const Value.absent(),
                Value<String?> firstEmiMonth = const Value.absent(),
                Value<double?> loanAmount = const Value.absent(),
                Value<double?> interestRate = const Value.absent(),
                Value<String?> interestKind = const Value.absent(),
                Value<double?> boughtFor = const Value.absent(),
                Value<String?> loanAccountLast4 = const Value.absent(),
                Value<String?> orderNumber = const Value.absent(),
                Value<DateTime?> lastCheckedAt = const Value.absent(),
                Value<double?> lastAmount = const Value.absent(),
                Value<String?> accountRef = const Value.absent(),
                Value<DateTime?> closedAt = const Value.absent(),
                Value<String?> closedHow = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSubscriptionsCompanion.insert(
                id: id,
                homeId: homeId,
                name: name,
                amount: amount,
                currency: currency,
                billingCycle: billingCycle,
                nextBillingDate: nextBillingDate,
                category: category,
                isActive: isActive,
                isPrivate: isPrivate,
                createdBy: createdBy,
                createdAt: createdAt,
                endDate: endDate,
                paidBy: paidBy,
                financedThrough: financedThrough,
                totalInstallments: totalInstallments,
                paidInstallments: paidInstallments,
                kind: kind,
                loanType: loanType,
                lender: lender,
                dueDay: dueDay,
                markedHow: markedHow,
                whoPays: whoPays,
                splitJson: splitJson,
                remindDaysBefore: remindDaysBefore,
                firstEmiMonth: firstEmiMonth,
                loanAmount: loanAmount,
                interestRate: interestRate,
                interestKind: interestKind,
                boughtFor: boughtFor,
                loanAccountLast4: loanAccountLast4,
                orderNumber: orderNumber,
                lastCheckedAt: lastCheckedAt,
                lastAmount: lastAmount,
                accountRef: accountRef,
                closedAt: closedAt,
                closedHow: closedHow,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSubscriptionsTable, LocalSubscription>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalSubscriptionsTable,
                    LocalSubscription
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSubscriptionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalSubscriptionsTable,
      LocalSubscription,
      $$LocalSubscriptionsTableFilterComposer,
      $$LocalSubscriptionsTableOrderingComposer,
      $$LocalSubscriptionsTableAnnotationComposer,
      $$LocalSubscriptionsTableCreateCompanionBuilder,
      $$LocalSubscriptionsTableUpdateCompanionBuilder,
      (
        LocalSubscription,
        BaseReferences<
          _$AppDatabase,
          $LocalSubscriptionsTable,
          LocalSubscription
        >,
      ),
      LocalSubscription,
      PrefetchHooks Function()
    >;
typedef $$LocalExpensesTableCreateCompanionBuilder =
    LocalExpensesCompanion Function({
      required String id,
      required String homeId,
      required String title,
      required double amount,
      Value<String> currency,
      required String paidBy,
      Value<double> splitRatio,
      required DateTime expenseDate,
      Value<String?> category,
      Value<String?> paymentMethod,
      Value<bool> isTransfer,
      required DateTime createdAt,
      Value<String?> accountRef,
      Value<int> rowid,
    });
typedef $$LocalExpensesTableUpdateCompanionBuilder =
    LocalExpensesCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> title,
      Value<double> amount,
      Value<String> currency,
      Value<String> paidBy,
      Value<double> splitRatio,
      Value<DateTime> expenseDate,
      Value<String?> category,
      Value<String?> paymentMethod,
      Value<bool> isTransfer,
      Value<DateTime> createdAt,
      Value<String?> accountRef,
      Value<int> rowid,
    });

class $$LocalExpensesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalExpensesTable> {
  $$LocalExpensesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paidBy => $composableBuilder(
    column: $table.paidBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get splitRatio => $composableBuilder(
    column: $table.splitRatio,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get expenseDate => $composableBuilder(
    column: $table.expenseDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paymentMethod => $composableBuilder(
    column: $table.paymentMethod,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isTransfer => $composableBuilder(
    column: $table.isTransfer,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalExpensesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalExpensesTable> {
  $$LocalExpensesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paidBy => $composableBuilder(
    column: $table.paidBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get splitRatio => $composableBuilder(
    column: $table.splitRatio,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get expenseDate => $composableBuilder(
    column: $table.expenseDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paymentMethod => $composableBuilder(
    column: $table.paymentMethod,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isTransfer => $composableBuilder(
    column: $table.isTransfer,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalExpensesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalExpensesTable> {
  $$LocalExpensesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<double> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<String> get paidBy =>
      $composableBuilder(column: $table.paidBy, builder: (column) => column);

  GeneratedColumn<double> get splitRatio => $composableBuilder(
    column: $table.splitRatio,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get expenseDate => $composableBuilder(
    column: $table.expenseDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get paymentMethod => $composableBuilder(
    column: $table.paymentMethod,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isTransfer => $composableBuilder(
    column: $table.isTransfer,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => column,
  );
}

class $$LocalExpensesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalExpensesTable,
          LocalExpense,
          $$LocalExpensesTableFilterComposer,
          $$LocalExpensesTableOrderingComposer,
          $$LocalExpensesTableAnnotationComposer,
          $$LocalExpensesTableCreateCompanionBuilder,
          $$LocalExpensesTableUpdateCompanionBuilder,
          (
            LocalExpense,
            BaseReferences<_$AppDatabase, $LocalExpensesTable, LocalExpense>,
          ),
          LocalExpense,
          PrefetchHooks Function()
        > {
  $$LocalExpensesTableTableManager(_$AppDatabase db, $LocalExpensesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalExpensesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalExpensesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalExpensesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<double> amount = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<String> paidBy = const Value.absent(),
                Value<double> splitRatio = const Value.absent(),
                Value<DateTime> expenseDate = const Value.absent(),
                Value<String?> category = const Value.absent(),
                Value<String?> paymentMethod = const Value.absent(),
                Value<bool> isTransfer = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String?> accountRef = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalExpensesCompanion(
                id: id,
                homeId: homeId,
                title: title,
                amount: amount,
                currency: currency,
                paidBy: paidBy,
                splitRatio: splitRatio,
                expenseDate: expenseDate,
                category: category,
                paymentMethod: paymentMethod,
                isTransfer: isTransfer,
                createdAt: createdAt,
                accountRef: accountRef,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String title,
                required double amount,
                Value<String> currency = const Value.absent(),
                required String paidBy,
                Value<double> splitRatio = const Value.absent(),
                required DateTime expenseDate,
                Value<String?> category = const Value.absent(),
                Value<String?> paymentMethod = const Value.absent(),
                Value<bool> isTransfer = const Value.absent(),
                required DateTime createdAt,
                Value<String?> accountRef = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalExpensesCompanion.insert(
                id: id,
                homeId: homeId,
                title: title,
                amount: amount,
                currency: currency,
                paidBy: paidBy,
                splitRatio: splitRatio,
                expenseDate: expenseDate,
                category: category,
                paymentMethod: paymentMethod,
                isTransfer: isTransfer,
                createdAt: createdAt,
                accountRef: accountRef,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalExpensesTable, LocalExpense>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalExpensesTable,
                    LocalExpense
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalExpensesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalExpensesTable,
      LocalExpense,
      $$LocalExpensesTableFilterComposer,
      $$LocalExpensesTableOrderingComposer,
      $$LocalExpensesTableAnnotationComposer,
      $$LocalExpensesTableCreateCompanionBuilder,
      $$LocalExpensesTableUpdateCompanionBuilder,
      (
        LocalExpense,
        BaseReferences<_$AppDatabase, $LocalExpensesTable, LocalExpense>,
      ),
      LocalExpense,
      PrefetchHooks Function()
    >;
typedef $$LocalHabitsTableCreateCompanionBuilder =
    LocalHabitsCompanion Function({
      required String id,
      required String homeId,
      required String name,
      Value<String> cadence,
      Value<int> targetDaysPerWeek,
      Value<bool> isArchived,
      required DateTime createdAt,
      required String createdBy,
      Value<int> rowid,
    });
typedef $$LocalHabitsTableUpdateCompanionBuilder =
    LocalHabitsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> name,
      Value<String> cadence,
      Value<int> targetDaysPerWeek,
      Value<bool> isArchived,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<int> rowid,
    });

class $$LocalHabitsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalHabitsTable> {
  $$LocalHabitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cadence => $composableBuilder(
    column: $table.cadence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get targetDaysPerWeek => $composableBuilder(
    column: $table.targetDaysPerWeek,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalHabitsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalHabitsTable> {
  $$LocalHabitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cadence => $composableBuilder(
    column: $table.cadence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get targetDaysPerWeek => $composableBuilder(
    column: $table.targetDaysPerWeek,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalHabitsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalHabitsTable> {
  $$LocalHabitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get cadence =>
      $composableBuilder(column: $table.cadence, builder: (column) => column);

  GeneratedColumn<int> get targetDaysPerWeek => $composableBuilder(
    column: $table.targetDaysPerWeek,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);
}

class $$LocalHabitsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalHabitsTable,
          LocalHabit,
          $$LocalHabitsTableFilterComposer,
          $$LocalHabitsTableOrderingComposer,
          $$LocalHabitsTableAnnotationComposer,
          $$LocalHabitsTableCreateCompanionBuilder,
          $$LocalHabitsTableUpdateCompanionBuilder,
          (
            LocalHabit,
            BaseReferences<_$AppDatabase, $LocalHabitsTable, LocalHabit>,
          ),
          LocalHabit,
          PrefetchHooks Function()
        > {
  $$LocalHabitsTableTableManager(_$AppDatabase db, $LocalHabitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalHabitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalHabitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalHabitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> cadence = const Value.absent(),
                Value<int> targetDaysPerWeek = const Value.absent(),
                Value<bool> isArchived = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalHabitsCompanion(
                id: id,
                homeId: homeId,
                name: name,
                cadence: cadence,
                targetDaysPerWeek: targetDaysPerWeek,
                isArchived: isArchived,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String name,
                Value<String> cadence = const Value.absent(),
                Value<int> targetDaysPerWeek = const Value.absent(),
                Value<bool> isArchived = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                Value<int> rowid = const Value.absent(),
              }) => LocalHabitsCompanion.insert(
                id: id,
                homeId: homeId,
                name: name,
                cadence: cadence,
                targetDaysPerWeek: targetDaysPerWeek,
                isArchived: isArchived,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalHabitsTable, LocalHabit>(table),
                  BaseReferences<_$AppDatabase, $LocalHabitsTable, LocalHabit>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalHabitsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalHabitsTable,
      LocalHabit,
      $$LocalHabitsTableFilterComposer,
      $$LocalHabitsTableOrderingComposer,
      $$LocalHabitsTableAnnotationComposer,
      $$LocalHabitsTableCreateCompanionBuilder,
      $$LocalHabitsTableUpdateCompanionBuilder,
      (
        LocalHabit,
        BaseReferences<_$AppDatabase, $LocalHabitsTable, LocalHabit>,
      ),
      LocalHabit,
      PrefetchHooks Function()
    >;
typedef $$LocalHabitCheckinsTableCreateCompanionBuilder =
    LocalHabitCheckinsCompanion Function({
      required String id,
      required String homeId,
      required String habitId,
      required String checkinDate,
      required String memberId,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$LocalHabitCheckinsTableUpdateCompanionBuilder =
    LocalHabitCheckinsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> habitId,
      Value<String> checkinDate,
      Value<String> memberId,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$LocalHabitCheckinsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalHabitCheckinsTable> {
  $$LocalHabitCheckinsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get habitId => $composableBuilder(
    column: $table.habitId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get checkinDate => $composableBuilder(
    column: $table.checkinDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memberId => $composableBuilder(
    column: $table.memberId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalHabitCheckinsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalHabitCheckinsTable> {
  $$LocalHabitCheckinsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get habitId => $composableBuilder(
    column: $table.habitId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get checkinDate => $composableBuilder(
    column: $table.checkinDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memberId => $composableBuilder(
    column: $table.memberId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalHabitCheckinsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalHabitCheckinsTable> {
  $$LocalHabitCheckinsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get habitId =>
      $composableBuilder(column: $table.habitId, builder: (column) => column);

  GeneratedColumn<String> get checkinDate => $composableBuilder(
    column: $table.checkinDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get memberId =>
      $composableBuilder(column: $table.memberId, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$LocalHabitCheckinsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalHabitCheckinsTable,
          LocalHabitCheckin,
          $$LocalHabitCheckinsTableFilterComposer,
          $$LocalHabitCheckinsTableOrderingComposer,
          $$LocalHabitCheckinsTableAnnotationComposer,
          $$LocalHabitCheckinsTableCreateCompanionBuilder,
          $$LocalHabitCheckinsTableUpdateCompanionBuilder,
          (
            LocalHabitCheckin,
            BaseReferences<
              _$AppDatabase,
              $LocalHabitCheckinsTable,
              LocalHabitCheckin
            >,
          ),
          LocalHabitCheckin,
          PrefetchHooks Function()
        > {
  $$LocalHabitCheckinsTableTableManager(
    _$AppDatabase db,
    $LocalHabitCheckinsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalHabitCheckinsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalHabitCheckinsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalHabitCheckinsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> habitId = const Value.absent(),
                Value<String> checkinDate = const Value.absent(),
                Value<String> memberId = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalHabitCheckinsCompanion(
                id: id,
                homeId: homeId,
                habitId: habitId,
                checkinDate: checkinDate,
                memberId: memberId,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String habitId,
                required String checkinDate,
                required String memberId,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalHabitCheckinsCompanion.insert(
                id: id,
                homeId: homeId,
                habitId: habitId,
                checkinDate: checkinDate,
                memberId: memberId,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalHabitCheckinsTable, LocalHabitCheckin>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalHabitCheckinsTable,
                    LocalHabitCheckin
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalHabitCheckinsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalHabitCheckinsTable,
      LocalHabitCheckin,
      $$LocalHabitCheckinsTableFilterComposer,
      $$LocalHabitCheckinsTableOrderingComposer,
      $$LocalHabitCheckinsTableAnnotationComposer,
      $$LocalHabitCheckinsTableCreateCompanionBuilder,
      $$LocalHabitCheckinsTableUpdateCompanionBuilder,
      (
        LocalHabitCheckin,
        BaseReferences<
          _$AppDatabase,
          $LocalHabitCheckinsTable,
          LocalHabitCheckin
        >,
      ),
      LocalHabitCheckin,
      PrefetchHooks Function()
    >;
typedef $$LocalCalendarEventsTableCreateCompanionBuilder =
    LocalCalendarEventsCompanion Function({
      required String id,
      required String homeId,
      required String title,
      Value<String?> description,
      required DateTime startTime,
      required DateTime endTime,
      Value<bool> isAllDay,
      Value<String?> location,
      required DateTime createdAt,
      required String createdBy,
      Value<String?> recurrence,
      Value<String?> owner,
      Value<int> rowid,
    });
typedef $$LocalCalendarEventsTableUpdateCompanionBuilder =
    LocalCalendarEventsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> title,
      Value<String?> description,
      Value<DateTime> startTime,
      Value<DateTime> endTime,
      Value<bool> isAllDay,
      Value<String?> location,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<String?> recurrence,
      Value<String?> owner,
      Value<int> rowid,
    });

class $$LocalCalendarEventsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalCalendarEventsTable> {
  $$LocalCalendarEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get startTime => $composableBuilder(
    column: $table.startTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get endTime => $composableBuilder(
    column: $table.endTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isAllDay => $composableBuilder(
    column: $table.isAllDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recurrence => $composableBuilder(
    column: $table.recurrence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get owner => $composableBuilder(
    column: $table.owner,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalCalendarEventsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalCalendarEventsTable> {
  $$LocalCalendarEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get startTime => $composableBuilder(
    column: $table.startTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get endTime => $composableBuilder(
    column: $table.endTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isAllDay => $composableBuilder(
    column: $table.isAllDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recurrence => $composableBuilder(
    column: $table.recurrence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get owner => $composableBuilder(
    column: $table.owner,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalCalendarEventsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalCalendarEventsTable> {
  $$LocalCalendarEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get startTime =>
      $composableBuilder(column: $table.startTime, builder: (column) => column);

  GeneratedColumn<DateTime> get endTime =>
      $composableBuilder(column: $table.endTime, builder: (column) => column);

  GeneratedColumn<bool> get isAllDay =>
      $composableBuilder(column: $table.isAllDay, builder: (column) => column);

  GeneratedColumn<String> get location =>
      $composableBuilder(column: $table.location, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<String> get recurrence => $composableBuilder(
    column: $table.recurrence,
    builder: (column) => column,
  );

  GeneratedColumn<String> get owner =>
      $composableBuilder(column: $table.owner, builder: (column) => column);
}

class $$LocalCalendarEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalCalendarEventsTable,
          LocalCalendarEvent,
          $$LocalCalendarEventsTableFilterComposer,
          $$LocalCalendarEventsTableOrderingComposer,
          $$LocalCalendarEventsTableAnnotationComposer,
          $$LocalCalendarEventsTableCreateCompanionBuilder,
          $$LocalCalendarEventsTableUpdateCompanionBuilder,
          (
            LocalCalendarEvent,
            BaseReferences<
              _$AppDatabase,
              $LocalCalendarEventsTable,
              LocalCalendarEvent
            >,
          ),
          LocalCalendarEvent,
          PrefetchHooks Function()
        > {
  $$LocalCalendarEventsTableTableManager(
    _$AppDatabase db,
    $LocalCalendarEventsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalCalendarEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalCalendarEventsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalCalendarEventsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<DateTime> startTime = const Value.absent(),
                Value<DateTime> endTime = const Value.absent(),
                Value<bool> isAllDay = const Value.absent(),
                Value<String?> location = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<String?> recurrence = const Value.absent(),
                Value<String?> owner = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalCalendarEventsCompanion(
                id: id,
                homeId: homeId,
                title: title,
                description: description,
                startTime: startTime,
                endTime: endTime,
                isAllDay: isAllDay,
                location: location,
                createdAt: createdAt,
                createdBy: createdBy,
                recurrence: recurrence,
                owner: owner,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String title,
                Value<String?> description = const Value.absent(),
                required DateTime startTime,
                required DateTime endTime,
                Value<bool> isAllDay = const Value.absent(),
                Value<String?> location = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                Value<String?> recurrence = const Value.absent(),
                Value<String?> owner = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalCalendarEventsCompanion.insert(
                id: id,
                homeId: homeId,
                title: title,
                description: description,
                startTime: startTime,
                endTime: endTime,
                isAllDay: isAllDay,
                location: location,
                createdAt: createdAt,
                createdBy: createdBy,
                recurrence: recurrence,
                owner: owner,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalCalendarEventsTable, LocalCalendarEvent>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalCalendarEventsTable,
                    LocalCalendarEvent
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalCalendarEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalCalendarEventsTable,
      LocalCalendarEvent,
      $$LocalCalendarEventsTableFilterComposer,
      $$LocalCalendarEventsTableOrderingComposer,
      $$LocalCalendarEventsTableAnnotationComposer,
      $$LocalCalendarEventsTableCreateCompanionBuilder,
      $$LocalCalendarEventsTableUpdateCompanionBuilder,
      (
        LocalCalendarEvent,
        BaseReferences<
          _$AppDatabase,
          $LocalCalendarEventsTable,
          LocalCalendarEvent
        >,
      ),
      LocalCalendarEvent,
      PrefetchHooks Function()
    >;
typedef $$LocalOutboxEventsTableCreateCompanionBuilder =
    LocalOutboxEventsCompanion Function({
      required String id,
      required String homeId,
      required String actorId,
      required String eventType,
      required String payloadJson,
      required String encryptedPayload,
      required DateTime createdAt,
      Value<String> syncStatus,
      Value<int> retryCount,
      Value<DateTime?> lastAttemptAt,
      Value<int> rowid,
    });
typedef $$LocalOutboxEventsTableUpdateCompanionBuilder =
    LocalOutboxEventsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> actorId,
      Value<String> eventType,
      Value<String> payloadJson,
      Value<String> encryptedPayload,
      Value<DateTime> createdAt,
      Value<String> syncStatus,
      Value<int> retryCount,
      Value<DateTime?> lastAttemptAt,
      Value<int> rowid,
    });

class $$LocalOutboxEventsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalOutboxEventsTable> {
  $$LocalOutboxEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get actorId => $composableBuilder(
    column: $table.actorId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get eventType => $composableBuilder(
    column: $table.eventType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get encryptedPayload => $composableBuilder(
    column: $table.encryptedPayload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastAttemptAt => $composableBuilder(
    column: $table.lastAttemptAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalOutboxEventsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalOutboxEventsTable> {
  $$LocalOutboxEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get actorId => $composableBuilder(
    column: $table.actorId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get eventType => $composableBuilder(
    column: $table.eventType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get encryptedPayload => $composableBuilder(
    column: $table.encryptedPayload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastAttemptAt => $composableBuilder(
    column: $table.lastAttemptAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalOutboxEventsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalOutboxEventsTable> {
  $$LocalOutboxEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get actorId =>
      $composableBuilder(column: $table.actorId, builder: (column) => column);

  GeneratedColumn<String> get eventType =>
      $composableBuilder(column: $table.eventType, builder: (column) => column);

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get encryptedPayload => $composableBuilder(
    column: $table.encryptedPayload,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => column,
  );

  GeneratedColumn<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastAttemptAt => $composableBuilder(
    column: $table.lastAttemptAt,
    builder: (column) => column,
  );
}

class $$LocalOutboxEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalOutboxEventsTable,
          LocalOutboxEvent,
          $$LocalOutboxEventsTableFilterComposer,
          $$LocalOutboxEventsTableOrderingComposer,
          $$LocalOutboxEventsTableAnnotationComposer,
          $$LocalOutboxEventsTableCreateCompanionBuilder,
          $$LocalOutboxEventsTableUpdateCompanionBuilder,
          (
            LocalOutboxEvent,
            BaseReferences<
              _$AppDatabase,
              $LocalOutboxEventsTable,
              LocalOutboxEvent
            >,
          ),
          LocalOutboxEvent,
          PrefetchHooks Function()
        > {
  $$LocalOutboxEventsTableTableManager(
    _$AppDatabase db,
    $LocalOutboxEventsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalOutboxEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalOutboxEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalOutboxEventsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> actorId = const Value.absent(),
                Value<String> eventType = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<String> encryptedPayload = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> syncStatus = const Value.absent(),
                Value<int> retryCount = const Value.absent(),
                Value<DateTime?> lastAttemptAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalOutboxEventsCompanion(
                id: id,
                homeId: homeId,
                actorId: actorId,
                eventType: eventType,
                payloadJson: payloadJson,
                encryptedPayload: encryptedPayload,
                createdAt: createdAt,
                syncStatus: syncStatus,
                retryCount: retryCount,
                lastAttemptAt: lastAttemptAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String actorId,
                required String eventType,
                required String payloadJson,
                required String encryptedPayload,
                required DateTime createdAt,
                Value<String> syncStatus = const Value.absent(),
                Value<int> retryCount = const Value.absent(),
                Value<DateTime?> lastAttemptAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalOutboxEventsCompanion.insert(
                id: id,
                homeId: homeId,
                actorId: actorId,
                eventType: eventType,
                payloadJson: payloadJson,
                encryptedPayload: encryptedPayload,
                createdAt: createdAt,
                syncStatus: syncStatus,
                retryCount: retryCount,
                lastAttemptAt: lastAttemptAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalOutboxEventsTable, LocalOutboxEvent>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalOutboxEventsTable,
                    LocalOutboxEvent
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalOutboxEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalOutboxEventsTable,
      LocalOutboxEvent,
      $$LocalOutboxEventsTableFilterComposer,
      $$LocalOutboxEventsTableOrderingComposer,
      $$LocalOutboxEventsTableAnnotationComposer,
      $$LocalOutboxEventsTableCreateCompanionBuilder,
      $$LocalOutboxEventsTableUpdateCompanionBuilder,
      (
        LocalOutboxEvent,
        BaseReferences<
          _$AppDatabase,
          $LocalOutboxEventsTable,
          LocalOutboxEvent
        >,
      ),
      LocalOutboxEvent,
      PrefetchHooks Function()
    >;
typedef $$LocalActivityEventsTableCreateCompanionBuilder =
    LocalActivityEventsCompanion Function({
      required String id,
      required String homeId,
      required String actorId,
      required String eventType,
      required String payloadJson,
      required DateTime createdAt,
      Value<String> syncStatus,
      Value<bool> isPrivate,
      Value<int> rowid,
    });
typedef $$LocalActivityEventsTableUpdateCompanionBuilder =
    LocalActivityEventsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> actorId,
      Value<String> eventType,
      Value<String> payloadJson,
      Value<DateTime> createdAt,
      Value<String> syncStatus,
      Value<bool> isPrivate,
      Value<int> rowid,
    });

class $$LocalActivityEventsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalActivityEventsTable> {
  $$LocalActivityEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get actorId => $composableBuilder(
    column: $table.actorId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get eventType => $composableBuilder(
    column: $table.eventType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPrivate => $composableBuilder(
    column: $table.isPrivate,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalActivityEventsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalActivityEventsTable> {
  $$LocalActivityEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get actorId => $composableBuilder(
    column: $table.actorId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get eventType => $composableBuilder(
    column: $table.eventType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPrivate => $composableBuilder(
    column: $table.isPrivate,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalActivityEventsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalActivityEventsTable> {
  $$LocalActivityEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get actorId =>
      $composableBuilder(column: $table.actorId, builder: (column) => column);

  GeneratedColumn<String> get eventType =>
      $composableBuilder(column: $table.eventType, builder: (column) => column);

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isPrivate =>
      $composableBuilder(column: $table.isPrivate, builder: (column) => column);
}

class $$LocalActivityEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalActivityEventsTable,
          LocalActivityEvent,
          $$LocalActivityEventsTableFilterComposer,
          $$LocalActivityEventsTableOrderingComposer,
          $$LocalActivityEventsTableAnnotationComposer,
          $$LocalActivityEventsTableCreateCompanionBuilder,
          $$LocalActivityEventsTableUpdateCompanionBuilder,
          (
            LocalActivityEvent,
            BaseReferences<
              _$AppDatabase,
              $LocalActivityEventsTable,
              LocalActivityEvent
            >,
          ),
          LocalActivityEvent,
          PrefetchHooks Function()
        > {
  $$LocalActivityEventsTableTableManager(
    _$AppDatabase db,
    $LocalActivityEventsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalActivityEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalActivityEventsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalActivityEventsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> actorId = const Value.absent(),
                Value<String> eventType = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> syncStatus = const Value.absent(),
                Value<bool> isPrivate = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalActivityEventsCompanion(
                id: id,
                homeId: homeId,
                actorId: actorId,
                eventType: eventType,
                payloadJson: payloadJson,
                createdAt: createdAt,
                syncStatus: syncStatus,
                isPrivate: isPrivate,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String actorId,
                required String eventType,
                required String payloadJson,
                required DateTime createdAt,
                Value<String> syncStatus = const Value.absent(),
                Value<bool> isPrivate = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalActivityEventsCompanion.insert(
                id: id,
                homeId: homeId,
                actorId: actorId,
                eventType: eventType,
                payloadJson: payloadJson,
                createdAt: createdAt,
                syncStatus: syncStatus,
                isPrivate: isPrivate,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalActivityEventsTable, LocalActivityEvent>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalActivityEventsTable,
                    LocalActivityEvent
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalActivityEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalActivityEventsTable,
      LocalActivityEvent,
      $$LocalActivityEventsTableFilterComposer,
      $$LocalActivityEventsTableOrderingComposer,
      $$LocalActivityEventsTableAnnotationComposer,
      $$LocalActivityEventsTableCreateCompanionBuilder,
      $$LocalActivityEventsTableUpdateCompanionBuilder,
      (
        LocalActivityEvent,
        BaseReferences<
          _$AppDatabase,
          $LocalActivityEventsTable,
          LocalActivityEvent
        >,
      ),
      LocalActivityEvent,
      PrefetchHooks Function()
    >;
typedef $$LocalNotificationPreferencesTableCreateCompanionBuilder =
    LocalNotificationPreferencesCompanion Function({
      Value<String> id,
      Value<bool> muteSubscriptions,
      Value<bool> muteLists,
      Value<bool> muteExpenses,
      Value<bool> muteHabits,
      Value<bool> muteCalendar,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$LocalNotificationPreferencesTableUpdateCompanionBuilder =
    LocalNotificationPreferencesCompanion Function({
      Value<String> id,
      Value<bool> muteSubscriptions,
      Value<bool> muteLists,
      Value<bool> muteExpenses,
      Value<bool> muteHabits,
      Value<bool> muteCalendar,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$LocalNotificationPreferencesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalNotificationPreferencesTable> {
  $$LocalNotificationPreferencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get muteSubscriptions => $composableBuilder(
    column: $table.muteSubscriptions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get muteLists => $composableBuilder(
    column: $table.muteLists,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get muteExpenses => $composableBuilder(
    column: $table.muteExpenses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get muteHabits => $composableBuilder(
    column: $table.muteHabits,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get muteCalendar => $composableBuilder(
    column: $table.muteCalendar,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalNotificationPreferencesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalNotificationPreferencesTable> {
  $$LocalNotificationPreferencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get muteSubscriptions => $composableBuilder(
    column: $table.muteSubscriptions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get muteLists => $composableBuilder(
    column: $table.muteLists,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get muteExpenses => $composableBuilder(
    column: $table.muteExpenses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get muteHabits => $composableBuilder(
    column: $table.muteHabits,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get muteCalendar => $composableBuilder(
    column: $table.muteCalendar,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalNotificationPreferencesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalNotificationPreferencesTable> {
  $$LocalNotificationPreferencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<bool> get muteSubscriptions => $composableBuilder(
    column: $table.muteSubscriptions,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get muteLists =>
      $composableBuilder(column: $table.muteLists, builder: (column) => column);

  GeneratedColumn<bool> get muteExpenses => $composableBuilder(
    column: $table.muteExpenses,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get muteHabits => $composableBuilder(
    column: $table.muteHabits,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get muteCalendar => $composableBuilder(
    column: $table.muteCalendar,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$LocalNotificationPreferencesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalNotificationPreferencesTable,
          LocalNotificationPreference,
          $$LocalNotificationPreferencesTableFilterComposer,
          $$LocalNotificationPreferencesTableOrderingComposer,
          $$LocalNotificationPreferencesTableAnnotationComposer,
          $$LocalNotificationPreferencesTableCreateCompanionBuilder,
          $$LocalNotificationPreferencesTableUpdateCompanionBuilder,
          (
            LocalNotificationPreference,
            BaseReferences<
              _$AppDatabase,
              $LocalNotificationPreferencesTable,
              LocalNotificationPreference
            >,
          ),
          LocalNotificationPreference,
          PrefetchHooks Function()
        > {
  $$LocalNotificationPreferencesTableTableManager(
    _$AppDatabase db,
    $LocalNotificationPreferencesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalNotificationPreferencesTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$LocalNotificationPreferencesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalNotificationPreferencesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<bool> muteSubscriptions = const Value.absent(),
                Value<bool> muteLists = const Value.absent(),
                Value<bool> muteExpenses = const Value.absent(),
                Value<bool> muteHabits = const Value.absent(),
                Value<bool> muteCalendar = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalNotificationPreferencesCompanion(
                id: id,
                muteSubscriptions: muteSubscriptions,
                muteLists: muteLists,
                muteExpenses: muteExpenses,
                muteHabits: muteHabits,
                muteCalendar: muteCalendar,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<bool> muteSubscriptions = const Value.absent(),
                Value<bool> muteLists = const Value.absent(),
                Value<bool> muteExpenses = const Value.absent(),
                Value<bool> muteHabits = const Value.absent(),
                Value<bool> muteCalendar = const Value.absent(),
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalNotificationPreferencesCompanion.insert(
                id: id,
                muteSubscriptions: muteSubscriptions,
                muteLists: muteLists,
                muteExpenses: muteExpenses,
                muteHabits: muteHabits,
                muteCalendar: muteCalendar,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $LocalNotificationPreferencesTable,
                    LocalNotificationPreference
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalNotificationPreferencesTable,
                    LocalNotificationPreference
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalNotificationPreferencesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalNotificationPreferencesTable,
      LocalNotificationPreference,
      $$LocalNotificationPreferencesTableFilterComposer,
      $$LocalNotificationPreferencesTableOrderingComposer,
      $$LocalNotificationPreferencesTableAnnotationComposer,
      $$LocalNotificationPreferencesTableCreateCompanionBuilder,
      $$LocalNotificationPreferencesTableUpdateCompanionBuilder,
      (
        LocalNotificationPreference,
        BaseReferences<
          _$AppDatabase,
          $LocalNotificationPreferencesTable,
          LocalNotificationPreference
        >,
      ),
      LocalNotificationPreference,
      PrefetchHooks Function()
    >;
typedef $$LocalRoadmapItemsTableCreateCompanionBuilder =
    LocalRoadmapItemsCompanion Function({
      required String id,
      required String homeId,
      required String title,
      Value<String?> description,
      Value<bool> isCompleted,
      required DateTime createdAt,
      required String createdBy,
      Value<DateTime?> completedAt,
      Value<int> rowid,
    });
typedef $$LocalRoadmapItemsTableUpdateCompanionBuilder =
    LocalRoadmapItemsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> title,
      Value<String?> description,
      Value<bool> isCompleted,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<DateTime?> completedAt,
      Value<int> rowid,
    });

class $$LocalRoadmapItemsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalRoadmapItemsTable> {
  $$LocalRoadmapItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isCompleted => $composableBuilder(
    column: $table.isCompleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalRoadmapItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalRoadmapItemsTable> {
  $$LocalRoadmapItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isCompleted => $composableBuilder(
    column: $table.isCompleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalRoadmapItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalRoadmapItemsTable> {
  $$LocalRoadmapItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isCompleted => $composableBuilder(
    column: $table.isCompleted,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );
}

class $$LocalRoadmapItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalRoadmapItemsTable,
          LocalRoadmapItem,
          $$LocalRoadmapItemsTableFilterComposer,
          $$LocalRoadmapItemsTableOrderingComposer,
          $$LocalRoadmapItemsTableAnnotationComposer,
          $$LocalRoadmapItemsTableCreateCompanionBuilder,
          $$LocalRoadmapItemsTableUpdateCompanionBuilder,
          (
            LocalRoadmapItem,
            BaseReferences<
              _$AppDatabase,
              $LocalRoadmapItemsTable,
              LocalRoadmapItem
            >,
          ),
          LocalRoadmapItem,
          PrefetchHooks Function()
        > {
  $$LocalRoadmapItemsTableTableManager(
    _$AppDatabase db,
    $LocalRoadmapItemsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalRoadmapItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalRoadmapItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalRoadmapItemsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<bool> isCompleted = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<DateTime?> completedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalRoadmapItemsCompanion(
                id: id,
                homeId: homeId,
                title: title,
                description: description,
                isCompleted: isCompleted,
                createdAt: createdAt,
                createdBy: createdBy,
                completedAt: completedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String title,
                Value<String?> description = const Value.absent(),
                Value<bool> isCompleted = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                Value<DateTime?> completedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalRoadmapItemsCompanion.insert(
                id: id,
                homeId: homeId,
                title: title,
                description: description,
                isCompleted: isCompleted,
                createdAt: createdAt,
                createdBy: createdBy,
                completedAt: completedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalRoadmapItemsTable, LocalRoadmapItem>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalRoadmapItemsTable,
                    LocalRoadmapItem
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalRoadmapItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalRoadmapItemsTable,
      LocalRoadmapItem,
      $$LocalRoadmapItemsTableFilterComposer,
      $$LocalRoadmapItemsTableOrderingComposer,
      $$LocalRoadmapItemsTableAnnotationComposer,
      $$LocalRoadmapItemsTableCreateCompanionBuilder,
      $$LocalRoadmapItemsTableUpdateCompanionBuilder,
      (
        LocalRoadmapItem,
        BaseReferences<
          _$AppDatabase,
          $LocalRoadmapItemsTable,
          LocalRoadmapItem
        >,
      ),
      LocalRoadmapItem,
      PrefetchHooks Function()
    >;
typedef $$LocalRoutinesTableCreateCompanionBuilder =
    LocalRoutinesCompanion Function({
      required String id,
      required String homeId,
      required String name,
      required String daysJson,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$LocalRoutinesTableUpdateCompanionBuilder =
    LocalRoutinesCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> name,
      Value<String> daysJson,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$LocalRoutinesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalRoutinesTable> {
  $$LocalRoutinesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get daysJson => $composableBuilder(
    column: $table.daysJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalRoutinesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalRoutinesTable> {
  $$LocalRoutinesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get daysJson => $composableBuilder(
    column: $table.daysJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalRoutinesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalRoutinesTable> {
  $$LocalRoutinesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get daysJson =>
      $composableBuilder(column: $table.daysJson, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$LocalRoutinesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalRoutinesTable,
          LocalRoutine,
          $$LocalRoutinesTableFilterComposer,
          $$LocalRoutinesTableOrderingComposer,
          $$LocalRoutinesTableAnnotationComposer,
          $$LocalRoutinesTableCreateCompanionBuilder,
          $$LocalRoutinesTableUpdateCompanionBuilder,
          (
            LocalRoutine,
            BaseReferences<_$AppDatabase, $LocalRoutinesTable, LocalRoutine>,
          ),
          LocalRoutine,
          PrefetchHooks Function()
        > {
  $$LocalRoutinesTableTableManager(_$AppDatabase db, $LocalRoutinesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalRoutinesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalRoutinesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalRoutinesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> daysJson = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalRoutinesCompanion(
                id: id,
                homeId: homeId,
                name: name,
                daysJson: daysJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String name,
                required String daysJson,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalRoutinesCompanion.insert(
                id: id,
                homeId: homeId,
                name: name,
                daysJson: daysJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalRoutinesTable, LocalRoutine>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalRoutinesTable,
                    LocalRoutine
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalRoutinesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalRoutinesTable,
      LocalRoutine,
      $$LocalRoutinesTableFilterComposer,
      $$LocalRoutinesTableOrderingComposer,
      $$LocalRoutinesTableAnnotationComposer,
      $$LocalRoutinesTableCreateCompanionBuilder,
      $$LocalRoutinesTableUpdateCompanionBuilder,
      (
        LocalRoutine,
        BaseReferences<_$AppDatabase, $LocalRoutinesTable, LocalRoutine>,
      ),
      LocalRoutine,
      PrefetchHooks Function()
    >;
typedef $$LocalRoutineEventsTableCreateCompanionBuilder =
    LocalRoutineEventsCompanion Function({
      required String id,
      required String routineId,
      required String homeId,
      required String title,
      required int startMinutes,
      required int endMinutes,
      Value<String?> category,
      Value<String?> notes,
      required DateTime createdAt,
      Value<String?> owner,
      Value<int> rowid,
    });
typedef $$LocalRoutineEventsTableUpdateCompanionBuilder =
    LocalRoutineEventsCompanion Function({
      Value<String> id,
      Value<String> routineId,
      Value<String> homeId,
      Value<String> title,
      Value<int> startMinutes,
      Value<int> endMinutes,
      Value<String?> category,
      Value<String?> notes,
      Value<DateTime> createdAt,
      Value<String?> owner,
      Value<int> rowid,
    });

class $$LocalRoutineEventsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalRoutineEventsTable> {
  $$LocalRoutineEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get routineId => $composableBuilder(
    column: $table.routineId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startMinutes => $composableBuilder(
    column: $table.startMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get endMinutes => $composableBuilder(
    column: $table.endMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get owner => $composableBuilder(
    column: $table.owner,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalRoutineEventsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalRoutineEventsTable> {
  $$LocalRoutineEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get routineId => $composableBuilder(
    column: $table.routineId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startMinutes => $composableBuilder(
    column: $table.startMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get endMinutes => $composableBuilder(
    column: $table.endMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get owner => $composableBuilder(
    column: $table.owner,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalRoutineEventsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalRoutineEventsTable> {
  $$LocalRoutineEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get routineId =>
      $composableBuilder(column: $table.routineId, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<int> get startMinutes => $composableBuilder(
    column: $table.startMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get endMinutes => $composableBuilder(
    column: $table.endMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get owner =>
      $composableBuilder(column: $table.owner, builder: (column) => column);
}

class $$LocalRoutineEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalRoutineEventsTable,
          LocalRoutineEvent,
          $$LocalRoutineEventsTableFilterComposer,
          $$LocalRoutineEventsTableOrderingComposer,
          $$LocalRoutineEventsTableAnnotationComposer,
          $$LocalRoutineEventsTableCreateCompanionBuilder,
          $$LocalRoutineEventsTableUpdateCompanionBuilder,
          (
            LocalRoutineEvent,
            BaseReferences<
              _$AppDatabase,
              $LocalRoutineEventsTable,
              LocalRoutineEvent
            >,
          ),
          LocalRoutineEvent,
          PrefetchHooks Function()
        > {
  $$LocalRoutineEventsTableTableManager(
    _$AppDatabase db,
    $LocalRoutineEventsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalRoutineEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalRoutineEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalRoutineEventsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> routineId = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<int> startMinutes = const Value.absent(),
                Value<int> endMinutes = const Value.absent(),
                Value<String?> category = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String?> owner = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalRoutineEventsCompanion(
                id: id,
                routineId: routineId,
                homeId: homeId,
                title: title,
                startMinutes: startMinutes,
                endMinutes: endMinutes,
                category: category,
                notes: notes,
                createdAt: createdAt,
                owner: owner,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String routineId,
                required String homeId,
                required String title,
                required int startMinutes,
                required int endMinutes,
                Value<String?> category = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                required DateTime createdAt,
                Value<String?> owner = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalRoutineEventsCompanion.insert(
                id: id,
                routineId: routineId,
                homeId: homeId,
                title: title,
                startMinutes: startMinutes,
                endMinutes: endMinutes,
                category: category,
                notes: notes,
                createdAt: createdAt,
                owner: owner,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalRoutineEventsTable, LocalRoutineEvent>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalRoutineEventsTable,
                    LocalRoutineEvent
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalRoutineEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalRoutineEventsTable,
      LocalRoutineEvent,
      $$LocalRoutineEventsTableFilterComposer,
      $$LocalRoutineEventsTableOrderingComposer,
      $$LocalRoutineEventsTableAnnotationComposer,
      $$LocalRoutineEventsTableCreateCompanionBuilder,
      $$LocalRoutineEventsTableUpdateCompanionBuilder,
      (
        LocalRoutineEvent,
        BaseReferences<
          _$AppDatabase,
          $LocalRoutineEventsTable,
          LocalRoutineEvent
        >,
      ),
      LocalRoutineEvent,
      PrefetchHooks Function()
    >;
typedef $$LocalAppliedEventsTableCreateCompanionBuilder =
    LocalAppliedEventsCompanion Function({
      required String id,
      required DateTime appliedAt,
      Value<int> rowid,
    });
typedef $$LocalAppliedEventsTableUpdateCompanionBuilder =
    LocalAppliedEventsCompanion Function({
      Value<String> id,
      Value<DateTime> appliedAt,
      Value<int> rowid,
    });

class $$LocalAppliedEventsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalAppliedEventsTable> {
  $$LocalAppliedEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get appliedAt => $composableBuilder(
    column: $table.appliedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalAppliedEventsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalAppliedEventsTable> {
  $$LocalAppliedEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get appliedAt => $composableBuilder(
    column: $table.appliedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalAppliedEventsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalAppliedEventsTable> {
  $$LocalAppliedEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get appliedAt =>
      $composableBuilder(column: $table.appliedAt, builder: (column) => column);
}

class $$LocalAppliedEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalAppliedEventsTable,
          LocalAppliedEvent,
          $$LocalAppliedEventsTableFilterComposer,
          $$LocalAppliedEventsTableOrderingComposer,
          $$LocalAppliedEventsTableAnnotationComposer,
          $$LocalAppliedEventsTableCreateCompanionBuilder,
          $$LocalAppliedEventsTableUpdateCompanionBuilder,
          (
            LocalAppliedEvent,
            BaseReferences<
              _$AppDatabase,
              $LocalAppliedEventsTable,
              LocalAppliedEvent
            >,
          ),
          LocalAppliedEvent,
          PrefetchHooks Function()
        > {
  $$LocalAppliedEventsTableTableManager(
    _$AppDatabase db,
    $LocalAppliedEventsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalAppliedEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalAppliedEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalAppliedEventsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<DateTime> appliedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalAppliedEventsCompanion(
                id: id,
                appliedAt: appliedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required DateTime appliedAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalAppliedEventsCompanion.insert(
                id: id,
                appliedAt: appliedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalAppliedEventsTable, LocalAppliedEvent>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalAppliedEventsTable,
                    LocalAppliedEvent
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalAppliedEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalAppliedEventsTable,
      LocalAppliedEvent,
      $$LocalAppliedEventsTableFilterComposer,
      $$LocalAppliedEventsTableOrderingComposer,
      $$LocalAppliedEventsTableAnnotationComposer,
      $$LocalAppliedEventsTableCreateCompanionBuilder,
      $$LocalAppliedEventsTableUpdateCompanionBuilder,
      (
        LocalAppliedEvent,
        BaseReferences<
          _$AppDatabase,
          $LocalAppliedEventsTable,
          LocalAppliedEvent
        >,
      ),
      LocalAppliedEvent,
      PrefetchHooks Function()
    >;
typedef $$LocalDeletedTombstonesTableCreateCompanionBuilder =
    LocalDeletedTombstonesCompanion Function({
      required String id,
      required String entityType,
      required DateTime deletedAt,
      Value<int> rowid,
    });
typedef $$LocalDeletedTombstonesTableUpdateCompanionBuilder =
    LocalDeletedTombstonesCompanion Function({
      Value<String> id,
      Value<String> entityType,
      Value<DateTime> deletedAt,
      Value<int> rowid,
    });

class $$LocalDeletedTombstonesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalDeletedTombstonesTable> {
  $$LocalDeletedTombstonesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalDeletedTombstonesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalDeletedTombstonesTable> {
  $$LocalDeletedTombstonesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalDeletedTombstonesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalDeletedTombstonesTable> {
  $$LocalDeletedTombstonesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$LocalDeletedTombstonesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalDeletedTombstonesTable,
          LocalDeletedTombstone,
          $$LocalDeletedTombstonesTableFilterComposer,
          $$LocalDeletedTombstonesTableOrderingComposer,
          $$LocalDeletedTombstonesTableAnnotationComposer,
          $$LocalDeletedTombstonesTableCreateCompanionBuilder,
          $$LocalDeletedTombstonesTableUpdateCompanionBuilder,
          (
            LocalDeletedTombstone,
            BaseReferences<
              _$AppDatabase,
              $LocalDeletedTombstonesTable,
              LocalDeletedTombstone
            >,
          ),
          LocalDeletedTombstone,
          PrefetchHooks Function()
        > {
  $$LocalDeletedTombstonesTableTableManager(
    _$AppDatabase db,
    $LocalDeletedTombstonesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalDeletedTombstonesTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$LocalDeletedTombstonesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalDeletedTombstonesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> entityType = const Value.absent(),
                Value<DateTime> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalDeletedTombstonesCompanion(
                id: id,
                entityType: entityType,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String entityType,
                required DateTime deletedAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalDeletedTombstonesCompanion.insert(
                id: id,
                entityType: entityType,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $LocalDeletedTombstonesTable,
                    LocalDeletedTombstone
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalDeletedTombstonesTable,
                    LocalDeletedTombstone
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalDeletedTombstonesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalDeletedTombstonesTable,
      LocalDeletedTombstone,
      $$LocalDeletedTombstonesTableFilterComposer,
      $$LocalDeletedTombstonesTableOrderingComposer,
      $$LocalDeletedTombstonesTableAnnotationComposer,
      $$LocalDeletedTombstonesTableCreateCompanionBuilder,
      $$LocalDeletedTombstonesTableUpdateCompanionBuilder,
      (
        LocalDeletedTombstone,
        BaseReferences<
          _$AppDatabase,
          $LocalDeletedTombstonesTable,
          LocalDeletedTombstone
        >,
      ),
      LocalDeletedTombstone,
      PrefetchHooks Function()
    >;
typedef $$LocalCheckinRemindersTableCreateCompanionBuilder =
    LocalCheckinRemindersCompanion Function({
      required String id,
      required String homeId,
      required int hour,
      required int minute,
      required String message,
      Value<bool> isEnabled,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$LocalCheckinRemindersTableUpdateCompanionBuilder =
    LocalCheckinRemindersCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<int> hour,
      Value<int> minute,
      Value<String> message,
      Value<bool> isEnabled,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$LocalCheckinRemindersTableFilterComposer
    extends Composer<_$AppDatabase, $LocalCheckinRemindersTable> {
  $$LocalCheckinRemindersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get hour => $composableBuilder(
    column: $table.hour,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get minute => $composableBuilder(
    column: $table.minute,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get message => $composableBuilder(
    column: $table.message,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isEnabled => $composableBuilder(
    column: $table.isEnabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalCheckinRemindersTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalCheckinRemindersTable> {
  $$LocalCheckinRemindersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get hour => $composableBuilder(
    column: $table.hour,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get minute => $composableBuilder(
    column: $table.minute,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get message => $composableBuilder(
    column: $table.message,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isEnabled => $composableBuilder(
    column: $table.isEnabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalCheckinRemindersTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalCheckinRemindersTable> {
  $$LocalCheckinRemindersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<int> get hour =>
      $composableBuilder(column: $table.hour, builder: (column) => column);

  GeneratedColumn<int> get minute =>
      $composableBuilder(column: $table.minute, builder: (column) => column);

  GeneratedColumn<String> get message =>
      $composableBuilder(column: $table.message, builder: (column) => column);

  GeneratedColumn<bool> get isEnabled =>
      $composableBuilder(column: $table.isEnabled, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$LocalCheckinRemindersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalCheckinRemindersTable,
          LocalCheckinReminder,
          $$LocalCheckinRemindersTableFilterComposer,
          $$LocalCheckinRemindersTableOrderingComposer,
          $$LocalCheckinRemindersTableAnnotationComposer,
          $$LocalCheckinRemindersTableCreateCompanionBuilder,
          $$LocalCheckinRemindersTableUpdateCompanionBuilder,
          (
            LocalCheckinReminder,
            BaseReferences<
              _$AppDatabase,
              $LocalCheckinRemindersTable,
              LocalCheckinReminder
            >,
          ),
          LocalCheckinReminder,
          PrefetchHooks Function()
        > {
  $$LocalCheckinRemindersTableTableManager(
    _$AppDatabase db,
    $LocalCheckinRemindersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalCheckinRemindersTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$LocalCheckinRemindersTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalCheckinRemindersTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<int> hour = const Value.absent(),
                Value<int> minute = const Value.absent(),
                Value<String> message = const Value.absent(),
                Value<bool> isEnabled = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalCheckinRemindersCompanion(
                id: id,
                homeId: homeId,
                hour: hour,
                minute: minute,
                message: message,
                isEnabled: isEnabled,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required int hour,
                required int minute,
                required String message,
                Value<bool> isEnabled = const Value.absent(),
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalCheckinRemindersCompanion.insert(
                id: id,
                homeId: homeId,
                hour: hour,
                minute: minute,
                message: message,
                isEnabled: isEnabled,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $LocalCheckinRemindersTable,
                    LocalCheckinReminder
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalCheckinRemindersTable,
                    LocalCheckinReminder
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalCheckinRemindersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalCheckinRemindersTable,
      LocalCheckinReminder,
      $$LocalCheckinRemindersTableFilterComposer,
      $$LocalCheckinRemindersTableOrderingComposer,
      $$LocalCheckinRemindersTableAnnotationComposer,
      $$LocalCheckinRemindersTableCreateCompanionBuilder,
      $$LocalCheckinRemindersTableUpdateCompanionBuilder,
      (
        LocalCheckinReminder,
        BaseReferences<
          _$AppDatabase,
          $LocalCheckinRemindersTable,
          LocalCheckinReminder
        >,
      ),
      LocalCheckinReminder,
      PrefetchHooks Function()
    >;
typedef $$LocalPetsTableCreateCompanionBuilder =
    LocalPetsCompanion Function({
      required String id,
      required String homeId,
      required String name,
      required DateTime createdAt,
      required String createdBy,
      Value<bool> isArchived,
      Value<int> rowid,
    });
typedef $$LocalPetsTableUpdateCompanionBuilder =
    LocalPetsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> name,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<bool> isArchived,
      Value<int> rowid,
    });

class $$LocalPetsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalPetsTable> {
  $$LocalPetsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalPetsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalPetsTable> {
  $$LocalPetsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalPetsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalPetsTable> {
  $$LocalPetsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => column,
  );
}

class $$LocalPetsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalPetsTable,
          LocalPet,
          $$LocalPetsTableFilterComposer,
          $$LocalPetsTableOrderingComposer,
          $$LocalPetsTableAnnotationComposer,
          $$LocalPetsTableCreateCompanionBuilder,
          $$LocalPetsTableUpdateCompanionBuilder,
          (LocalPet, BaseReferences<_$AppDatabase, $LocalPetsTable, LocalPet>),
          LocalPet,
          PrefetchHooks Function()
        > {
  $$LocalPetsTableTableManager(_$AppDatabase db, $LocalPetsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalPetsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalPetsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalPetsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<bool> isArchived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalPetsCompanion(
                id: id,
                homeId: homeId,
                name: name,
                createdAt: createdAt,
                createdBy: createdBy,
                isArchived: isArchived,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String name,
                required DateTime createdAt,
                required String createdBy,
                Value<bool> isArchived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalPetsCompanion.insert(
                id: id,
                homeId: homeId,
                name: name,
                createdAt: createdAt,
                createdBy: createdBy,
                isArchived: isArchived,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalPetsTable, LocalPet>(table),
                  BaseReferences<_$AppDatabase, $LocalPetsTable, LocalPet>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalPetsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalPetsTable,
      LocalPet,
      $$LocalPetsTableFilterComposer,
      $$LocalPetsTableOrderingComposer,
      $$LocalPetsTableAnnotationComposer,
      $$LocalPetsTableCreateCompanionBuilder,
      $$LocalPetsTableUpdateCompanionBuilder,
      (LocalPet, BaseReferences<_$AppDatabase, $LocalPetsTable, LocalPet>),
      LocalPet,
      PrefetchHooks Function()
    >;
typedef $$LocalPetTagsTableCreateCompanionBuilder =
    LocalPetTagsCompanion Function({
      required String id,
      required String homeId,
      required String petId,
      required String recordKind,
      required String recordId,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$LocalPetTagsTableUpdateCompanionBuilder =
    LocalPetTagsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> petId,
      Value<String> recordKind,
      Value<String> recordId,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$LocalPetTagsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalPetTagsTable> {
  $$LocalPetTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get petId => $composableBuilder(
    column: $table.petId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordKind => $composableBuilder(
    column: $table.recordKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordId => $composableBuilder(
    column: $table.recordId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalPetTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalPetTagsTable> {
  $$LocalPetTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get petId => $composableBuilder(
    column: $table.petId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordKind => $composableBuilder(
    column: $table.recordKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordId => $composableBuilder(
    column: $table.recordId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalPetTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalPetTagsTable> {
  $$LocalPetTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get petId =>
      $composableBuilder(column: $table.petId, builder: (column) => column);

  GeneratedColumn<String> get recordKind => $composableBuilder(
    column: $table.recordKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recordId =>
      $composableBuilder(column: $table.recordId, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$LocalPetTagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalPetTagsTable,
          LocalPetTag,
          $$LocalPetTagsTableFilterComposer,
          $$LocalPetTagsTableOrderingComposer,
          $$LocalPetTagsTableAnnotationComposer,
          $$LocalPetTagsTableCreateCompanionBuilder,
          $$LocalPetTagsTableUpdateCompanionBuilder,
          (
            LocalPetTag,
            BaseReferences<_$AppDatabase, $LocalPetTagsTable, LocalPetTag>,
          ),
          LocalPetTag,
          PrefetchHooks Function()
        > {
  $$LocalPetTagsTableTableManager(_$AppDatabase db, $LocalPetTagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalPetTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalPetTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalPetTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> petId = const Value.absent(),
                Value<String> recordKind = const Value.absent(),
                Value<String> recordId = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalPetTagsCompanion(
                id: id,
                homeId: homeId,
                petId: petId,
                recordKind: recordKind,
                recordId: recordId,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String petId,
                required String recordKind,
                required String recordId,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalPetTagsCompanion.insert(
                id: id,
                homeId: homeId,
                petId: petId,
                recordKind: recordKind,
                recordId: recordId,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalPetTagsTable, LocalPetTag>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalPetTagsTable,
                    LocalPetTag
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalPetTagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalPetTagsTable,
      LocalPetTag,
      $$LocalPetTagsTableFilterComposer,
      $$LocalPetTagsTableOrderingComposer,
      $$LocalPetTagsTableAnnotationComposer,
      $$LocalPetTagsTableCreateCompanionBuilder,
      $$LocalPetTagsTableUpdateCompanionBuilder,
      (
        LocalPetTag,
        BaseReferences<_$AppDatabase, $LocalPetTagsTable, LocalPetTag>,
      ),
      LocalPetTag,
      PrefetchHooks Function()
    >;
typedef $$LocalHomeLayoutsTableCreateCompanionBuilder =
    LocalHomeLayoutsCompanion Function({
      required String id,
      required String homeId,
      required String memberId,
      required String layoutJson,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$LocalHomeLayoutsTableUpdateCompanionBuilder =
    LocalHomeLayoutsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> memberId,
      Value<String> layoutJson,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$LocalHomeLayoutsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalHomeLayoutsTable> {
  $$LocalHomeLayoutsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memberId => $composableBuilder(
    column: $table.memberId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get layoutJson => $composableBuilder(
    column: $table.layoutJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalHomeLayoutsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalHomeLayoutsTable> {
  $$LocalHomeLayoutsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memberId => $composableBuilder(
    column: $table.memberId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get layoutJson => $composableBuilder(
    column: $table.layoutJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalHomeLayoutsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalHomeLayoutsTable> {
  $$LocalHomeLayoutsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get memberId =>
      $composableBuilder(column: $table.memberId, builder: (column) => column);

  GeneratedColumn<String> get layoutJson => $composableBuilder(
    column: $table.layoutJson,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$LocalHomeLayoutsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalHomeLayoutsTable,
          LocalHomeLayout,
          $$LocalHomeLayoutsTableFilterComposer,
          $$LocalHomeLayoutsTableOrderingComposer,
          $$LocalHomeLayoutsTableAnnotationComposer,
          $$LocalHomeLayoutsTableCreateCompanionBuilder,
          $$LocalHomeLayoutsTableUpdateCompanionBuilder,
          (
            LocalHomeLayout,
            BaseReferences<
              _$AppDatabase,
              $LocalHomeLayoutsTable,
              LocalHomeLayout
            >,
          ),
          LocalHomeLayout,
          PrefetchHooks Function()
        > {
  $$LocalHomeLayoutsTableTableManager(
    _$AppDatabase db,
    $LocalHomeLayoutsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalHomeLayoutsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalHomeLayoutsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalHomeLayoutsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> memberId = const Value.absent(),
                Value<String> layoutJson = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalHomeLayoutsCompanion(
                id: id,
                homeId: homeId,
                memberId: memberId,
                layoutJson: layoutJson,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String memberId,
                required String layoutJson,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalHomeLayoutsCompanion.insert(
                id: id,
                homeId: homeId,
                memberId: memberId,
                layoutJson: layoutJson,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalHomeLayoutsTable, LocalHomeLayout>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalHomeLayoutsTable,
                    LocalHomeLayout
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalHomeLayoutsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalHomeLayoutsTable,
      LocalHomeLayout,
      $$LocalHomeLayoutsTableFilterComposer,
      $$LocalHomeLayoutsTableOrderingComposer,
      $$LocalHomeLayoutsTableAnnotationComposer,
      $$LocalHomeLayoutsTableCreateCompanionBuilder,
      $$LocalHomeLayoutsTableUpdateCompanionBuilder,
      (
        LocalHomeLayout,
        BaseReferences<_$AppDatabase, $LocalHomeLayoutsTable, LocalHomeLayout>,
      ),
      LocalHomeLayout,
      PrefetchHooks Function()
    >;
typedef $$LocalBudgetMonthsTableCreateCompanionBuilder =
    LocalBudgetMonthsCompanion Function({
      required String homeId,
      required String month,
      Value<double?> total,
      Value<String> categoryJson,
      required DateTime updatedAt,
      required String updatedBy,
      Value<int> rowid,
    });
typedef $$LocalBudgetMonthsTableUpdateCompanionBuilder =
    LocalBudgetMonthsCompanion Function({
      Value<String> homeId,
      Value<String> month,
      Value<double?> total,
      Value<String> categoryJson,
      Value<DateTime> updatedAt,
      Value<String> updatedBy,
      Value<int> rowid,
    });

class $$LocalBudgetMonthsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalBudgetMonthsTable> {
  $$LocalBudgetMonthsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get total => $composableBuilder(
    column: $table.total,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get categoryJson => $composableBuilder(
    column: $table.categoryJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalBudgetMonthsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalBudgetMonthsTable> {
  $$LocalBudgetMonthsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get total => $composableBuilder(
    column: $table.total,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get categoryJson => $composableBuilder(
    column: $table.categoryJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalBudgetMonthsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalBudgetMonthsTable> {
  $$LocalBudgetMonthsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get month =>
      $composableBuilder(column: $table.month, builder: (column) => column);

  GeneratedColumn<double> get total =>
      $composableBuilder(column: $table.total, builder: (column) => column);

  GeneratedColumn<String> get categoryJson => $composableBuilder(
    column: $table.categoryJson,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get updatedBy =>
      $composableBuilder(column: $table.updatedBy, builder: (column) => column);
}

class $$LocalBudgetMonthsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalBudgetMonthsTable,
          LocalBudgetMonth,
          $$LocalBudgetMonthsTableFilterComposer,
          $$LocalBudgetMonthsTableOrderingComposer,
          $$LocalBudgetMonthsTableAnnotationComposer,
          $$LocalBudgetMonthsTableCreateCompanionBuilder,
          $$LocalBudgetMonthsTableUpdateCompanionBuilder,
          (
            LocalBudgetMonth,
            BaseReferences<
              _$AppDatabase,
              $LocalBudgetMonthsTable,
              LocalBudgetMonth
            >,
          ),
          LocalBudgetMonth,
          PrefetchHooks Function()
        > {
  $$LocalBudgetMonthsTableTableManager(
    _$AppDatabase db,
    $LocalBudgetMonthsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalBudgetMonthsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalBudgetMonthsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalBudgetMonthsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> homeId = const Value.absent(),
                Value<String> month = const Value.absent(),
                Value<double?> total = const Value.absent(),
                Value<String> categoryJson = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<String> updatedBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalBudgetMonthsCompanion(
                homeId: homeId,
                month: month,
                total: total,
                categoryJson: categoryJson,
                updatedAt: updatedAt,
                updatedBy: updatedBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String homeId,
                required String month,
                Value<double?> total = const Value.absent(),
                Value<String> categoryJson = const Value.absent(),
                required DateTime updatedAt,
                required String updatedBy,
                Value<int> rowid = const Value.absent(),
              }) => LocalBudgetMonthsCompanion.insert(
                homeId: homeId,
                month: month,
                total: total,
                categoryJson: categoryJson,
                updatedAt: updatedAt,
                updatedBy: updatedBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalBudgetMonthsTable, LocalBudgetMonth>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalBudgetMonthsTable,
                    LocalBudgetMonth
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalBudgetMonthsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalBudgetMonthsTable,
      LocalBudgetMonth,
      $$LocalBudgetMonthsTableFilterComposer,
      $$LocalBudgetMonthsTableOrderingComposer,
      $$LocalBudgetMonthsTableAnnotationComposer,
      $$LocalBudgetMonthsTableCreateCompanionBuilder,
      $$LocalBudgetMonthsTableUpdateCompanionBuilder,
      (
        LocalBudgetMonth,
        BaseReferences<
          _$AppDatabase,
          $LocalBudgetMonthsTable,
          LocalBudgetMonth
        >,
      ),
      LocalBudgetMonth,
      PrefetchHooks Function()
    >;
typedef $$LocalIncomesTableCreateCompanionBuilder =
    LocalIncomesCompanion Function({
      required String id,
      required String homeId,
      required String name,
      required String kind,
      required String category,
      Value<String> source,
      required String whoUserId,
      Value<int?> dayOfMonth,
      Value<String> markedHow,
      Value<String?> startsOn,
      Value<String?> stoppedOn,
      Value<String?> receivedOn,
      Value<String> visibility,
      Value<String?> note,
      Value<String?> accountRef,
      Value<String?> goalRef,
      required DateTime createdAt,
      required String createdBy,
      required DateTime updatedAt,
      required String updatedBy,
      Value<int> rowid,
    });
typedef $$LocalIncomesTableUpdateCompanionBuilder =
    LocalIncomesCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> name,
      Value<String> kind,
      Value<String> category,
      Value<String> source,
      Value<String> whoUserId,
      Value<int?> dayOfMonth,
      Value<String> markedHow,
      Value<String?> startsOn,
      Value<String?> stoppedOn,
      Value<String?> receivedOn,
      Value<String> visibility,
      Value<String?> note,
      Value<String?> accountRef,
      Value<String?> goalRef,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<DateTime> updatedAt,
      Value<String> updatedBy,
      Value<int> rowid,
    });

class $$LocalIncomesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalIncomesTable> {
  $$LocalIncomesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get whoUserId => $composableBuilder(
    column: $table.whoUserId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dayOfMonth => $composableBuilder(
    column: $table.dayOfMonth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get markedHow => $composableBuilder(
    column: $table.markedHow,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startsOn => $composableBuilder(
    column: $table.startsOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stoppedOn => $composableBuilder(
    column: $table.stoppedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get receivedOn => $composableBuilder(
    column: $table.receivedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get goalRef => $composableBuilder(
    column: $table.goalRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalIncomesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalIncomesTable> {
  $$LocalIncomesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get whoUserId => $composableBuilder(
    column: $table.whoUserId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dayOfMonth => $composableBuilder(
    column: $table.dayOfMonth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get markedHow => $composableBuilder(
    column: $table.markedHow,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startsOn => $composableBuilder(
    column: $table.startsOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get stoppedOn => $composableBuilder(
    column: $table.stoppedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get receivedOn => $composableBuilder(
    column: $table.receivedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get goalRef => $composableBuilder(
    column: $table.goalRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalIncomesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalIncomesTable> {
  $$LocalIncomesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get whoUserId =>
      $composableBuilder(column: $table.whoUserId, builder: (column) => column);

  GeneratedColumn<int> get dayOfMonth => $composableBuilder(
    column: $table.dayOfMonth,
    builder: (column) => column,
  );

  GeneratedColumn<String> get markedHow =>
      $composableBuilder(column: $table.markedHow, builder: (column) => column);

  GeneratedColumn<String> get startsOn =>
      $composableBuilder(column: $table.startsOn, builder: (column) => column);

  GeneratedColumn<String> get stoppedOn =>
      $composableBuilder(column: $table.stoppedOn, builder: (column) => column);

  GeneratedColumn<String> get receivedOn => $composableBuilder(
    column: $table.receivedOn,
    builder: (column) => column,
  );

  GeneratedColumn<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => column,
  );

  GeneratedColumn<String> get goalRef =>
      $composableBuilder(column: $table.goalRef, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get updatedBy =>
      $composableBuilder(column: $table.updatedBy, builder: (column) => column);
}

class $$LocalIncomesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalIncomesTable,
          LocalIncome,
          $$LocalIncomesTableFilterComposer,
          $$LocalIncomesTableOrderingComposer,
          $$LocalIncomesTableAnnotationComposer,
          $$LocalIncomesTableCreateCompanionBuilder,
          $$LocalIncomesTableUpdateCompanionBuilder,
          (
            LocalIncome,
            BaseReferences<_$AppDatabase, $LocalIncomesTable, LocalIncome>,
          ),
          LocalIncome,
          PrefetchHooks Function()
        > {
  $$LocalIncomesTableTableManager(_$AppDatabase db, $LocalIncomesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalIncomesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalIncomesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalIncomesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> whoUserId = const Value.absent(),
                Value<int?> dayOfMonth = const Value.absent(),
                Value<String> markedHow = const Value.absent(),
                Value<String?> startsOn = const Value.absent(),
                Value<String?> stoppedOn = const Value.absent(),
                Value<String?> receivedOn = const Value.absent(),
                Value<String> visibility = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String?> accountRef = const Value.absent(),
                Value<String?> goalRef = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<String> updatedBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalIncomesCompanion(
                id: id,
                homeId: homeId,
                name: name,
                kind: kind,
                category: category,
                source: source,
                whoUserId: whoUserId,
                dayOfMonth: dayOfMonth,
                markedHow: markedHow,
                startsOn: startsOn,
                stoppedOn: stoppedOn,
                receivedOn: receivedOn,
                visibility: visibility,
                note: note,
                accountRef: accountRef,
                goalRef: goalRef,
                createdAt: createdAt,
                createdBy: createdBy,
                updatedAt: updatedAt,
                updatedBy: updatedBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String name,
                required String kind,
                required String category,
                Value<String> source = const Value.absent(),
                required String whoUserId,
                Value<int?> dayOfMonth = const Value.absent(),
                Value<String> markedHow = const Value.absent(),
                Value<String?> startsOn = const Value.absent(),
                Value<String?> stoppedOn = const Value.absent(),
                Value<String?> receivedOn = const Value.absent(),
                Value<String> visibility = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String?> accountRef = const Value.absent(),
                Value<String?> goalRef = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                required DateTime updatedAt,
                required String updatedBy,
                Value<int> rowid = const Value.absent(),
              }) => LocalIncomesCompanion.insert(
                id: id,
                homeId: homeId,
                name: name,
                kind: kind,
                category: category,
                source: source,
                whoUserId: whoUserId,
                dayOfMonth: dayOfMonth,
                markedHow: markedHow,
                startsOn: startsOn,
                stoppedOn: stoppedOn,
                receivedOn: receivedOn,
                visibility: visibility,
                note: note,
                accountRef: accountRef,
                goalRef: goalRef,
                createdAt: createdAt,
                createdBy: createdBy,
                updatedAt: updatedAt,
                updatedBy: updatedBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalIncomesTable, LocalIncome>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalIncomesTable,
                    LocalIncome
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalIncomesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalIncomesTable,
      LocalIncome,
      $$LocalIncomesTableFilterComposer,
      $$LocalIncomesTableOrderingComposer,
      $$LocalIncomesTableAnnotationComposer,
      $$LocalIncomesTableCreateCompanionBuilder,
      $$LocalIncomesTableUpdateCompanionBuilder,
      (
        LocalIncome,
        BaseReferences<_$AppDatabase, $LocalIncomesTable, LocalIncome>,
      ),
      LocalIncome,
      PrefetchHooks Function()
    >;
typedef $$LocalIncomeAmountsTableCreateCompanionBuilder =
    LocalIncomeAmountsCompanion Function({
      required String incomeId,
      required String effectiveFrom,
      required double amount,
      Value<DateTime?> updatedAt,
      Value<String?> updatedBy,
      Value<int> rowid,
    });
typedef $$LocalIncomeAmountsTableUpdateCompanionBuilder =
    LocalIncomeAmountsCompanion Function({
      Value<String> incomeId,
      Value<String> effectiveFrom,
      Value<double> amount,
      Value<DateTime?> updatedAt,
      Value<String?> updatedBy,
      Value<int> rowid,
    });

class $$LocalIncomeAmountsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalIncomeAmountsTable> {
  $$LocalIncomeAmountsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get incomeId => $composableBuilder(
    column: $table.incomeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get effectiveFrom => $composableBuilder(
    column: $table.effectiveFrom,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalIncomeAmountsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalIncomeAmountsTable> {
  $$LocalIncomeAmountsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get incomeId => $composableBuilder(
    column: $table.incomeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get effectiveFrom => $composableBuilder(
    column: $table.effectiveFrom,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalIncomeAmountsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalIncomeAmountsTable> {
  $$LocalIncomeAmountsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get incomeId =>
      $composableBuilder(column: $table.incomeId, builder: (column) => column);

  GeneratedColumn<String> get effectiveFrom => $composableBuilder(
    column: $table.effectiveFrom,
    builder: (column) => column,
  );

  GeneratedColumn<double> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get updatedBy =>
      $composableBuilder(column: $table.updatedBy, builder: (column) => column);
}

class $$LocalIncomeAmountsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalIncomeAmountsTable,
          LocalIncomeAmount,
          $$LocalIncomeAmountsTableFilterComposer,
          $$LocalIncomeAmountsTableOrderingComposer,
          $$LocalIncomeAmountsTableAnnotationComposer,
          $$LocalIncomeAmountsTableCreateCompanionBuilder,
          $$LocalIncomeAmountsTableUpdateCompanionBuilder,
          (
            LocalIncomeAmount,
            BaseReferences<
              _$AppDatabase,
              $LocalIncomeAmountsTable,
              LocalIncomeAmount
            >,
          ),
          LocalIncomeAmount,
          PrefetchHooks Function()
        > {
  $$LocalIncomeAmountsTableTableManager(
    _$AppDatabase db,
    $LocalIncomeAmountsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalIncomeAmountsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalIncomeAmountsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalIncomeAmountsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> incomeId = const Value.absent(),
                Value<String> effectiveFrom = const Value.absent(),
                Value<double> amount = const Value.absent(),
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<String?> updatedBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalIncomeAmountsCompanion(
                incomeId: incomeId,
                effectiveFrom: effectiveFrom,
                amount: amount,
                updatedAt: updatedAt,
                updatedBy: updatedBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String incomeId,
                required String effectiveFrom,
                required double amount,
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<String?> updatedBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalIncomeAmountsCompanion.insert(
                incomeId: incomeId,
                effectiveFrom: effectiveFrom,
                amount: amount,
                updatedAt: updatedAt,
                updatedBy: updatedBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalIncomeAmountsTable, LocalIncomeAmount>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalIncomeAmountsTable,
                    LocalIncomeAmount
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalIncomeAmountsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalIncomeAmountsTable,
      LocalIncomeAmount,
      $$LocalIncomeAmountsTableFilterComposer,
      $$LocalIncomeAmountsTableOrderingComposer,
      $$LocalIncomeAmountsTableAnnotationComposer,
      $$LocalIncomeAmountsTableCreateCompanionBuilder,
      $$LocalIncomeAmountsTableUpdateCompanionBuilder,
      (
        LocalIncomeAmount,
        BaseReferences<
          _$AppDatabase,
          $LocalIncomeAmountsTable,
          LocalIncomeAmount
        >,
      ),
      LocalIncomeAmount,
      PrefetchHooks Function()
    >;
typedef $$LocalIncomeReceiptsTableCreateCompanionBuilder =
    LocalIncomeReceiptsCompanion Function({
      required String incomeId,
      required String month,
      required String state,
      Value<String?> landedOn,
      Value<double?> amount,
      Value<String> markedBy,
      Value<DateTime?> updatedAt,
      Value<int> rowid,
    });
typedef $$LocalIncomeReceiptsTableUpdateCompanionBuilder =
    LocalIncomeReceiptsCompanion Function({
      Value<String> incomeId,
      Value<String> month,
      Value<String> state,
      Value<String?> landedOn,
      Value<double?> amount,
      Value<String> markedBy,
      Value<DateTime?> updatedAt,
      Value<int> rowid,
    });

class $$LocalIncomeReceiptsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalIncomeReceiptsTable> {
  $$LocalIncomeReceiptsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get incomeId => $composableBuilder(
    column: $table.incomeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get landedOn => $composableBuilder(
    column: $table.landedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get markedBy => $composableBuilder(
    column: $table.markedBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalIncomeReceiptsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalIncomeReceiptsTable> {
  $$LocalIncomeReceiptsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get incomeId => $composableBuilder(
    column: $table.incomeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get landedOn => $composableBuilder(
    column: $table.landedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get markedBy => $composableBuilder(
    column: $table.markedBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalIncomeReceiptsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalIncomeReceiptsTable> {
  $$LocalIncomeReceiptsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get incomeId =>
      $composableBuilder(column: $table.incomeId, builder: (column) => column);

  GeneratedColumn<String> get month =>
      $composableBuilder(column: $table.month, builder: (column) => column);

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<String> get landedOn =>
      $composableBuilder(column: $table.landedOn, builder: (column) => column);

  GeneratedColumn<double> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<String> get markedBy =>
      $composableBuilder(column: $table.markedBy, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$LocalIncomeReceiptsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalIncomeReceiptsTable,
          LocalIncomeReceipt,
          $$LocalIncomeReceiptsTableFilterComposer,
          $$LocalIncomeReceiptsTableOrderingComposer,
          $$LocalIncomeReceiptsTableAnnotationComposer,
          $$LocalIncomeReceiptsTableCreateCompanionBuilder,
          $$LocalIncomeReceiptsTableUpdateCompanionBuilder,
          (
            LocalIncomeReceipt,
            BaseReferences<
              _$AppDatabase,
              $LocalIncomeReceiptsTable,
              LocalIncomeReceipt
            >,
          ),
          LocalIncomeReceipt,
          PrefetchHooks Function()
        > {
  $$LocalIncomeReceiptsTableTableManager(
    _$AppDatabase db,
    $LocalIncomeReceiptsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalIncomeReceiptsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalIncomeReceiptsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalIncomeReceiptsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> incomeId = const Value.absent(),
                Value<String> month = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<String?> landedOn = const Value.absent(),
                Value<double?> amount = const Value.absent(),
                Value<String> markedBy = const Value.absent(),
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalIncomeReceiptsCompanion(
                incomeId: incomeId,
                month: month,
                state: state,
                landedOn: landedOn,
                amount: amount,
                markedBy: markedBy,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String incomeId,
                required String month,
                required String state,
                Value<String?> landedOn = const Value.absent(),
                Value<double?> amount = const Value.absent(),
                Value<String> markedBy = const Value.absent(),
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalIncomeReceiptsCompanion.insert(
                incomeId: incomeId,
                month: month,
                state: state,
                landedOn: landedOn,
                amount: amount,
                markedBy: markedBy,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalIncomeReceiptsTable, LocalIncomeReceipt>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalIncomeReceiptsTable,
                    LocalIncomeReceipt
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalIncomeReceiptsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalIncomeReceiptsTable,
      LocalIncomeReceipt,
      $$LocalIncomeReceiptsTableFilterComposer,
      $$LocalIncomeReceiptsTableOrderingComposer,
      $$LocalIncomeReceiptsTableAnnotationComposer,
      $$LocalIncomeReceiptsTableCreateCompanionBuilder,
      $$LocalIncomeReceiptsTableUpdateCompanionBuilder,
      (
        LocalIncomeReceipt,
        BaseReferences<
          _$AppDatabase,
          $LocalIncomeReceiptsTable,
          LocalIncomeReceipt
        >,
      ),
      LocalIncomeReceipt,
      PrefetchHooks Function()
    >;
typedef $$LocalMoneyDateMarksTableCreateCompanionBuilder =
    LocalMoneyDateMarksCompanion Function({
      required String homeId,
      required String month,
      required String userId,
      required DateTime seenAt,
      Value<int> rowid,
    });
typedef $$LocalMoneyDateMarksTableUpdateCompanionBuilder =
    LocalMoneyDateMarksCompanion Function({
      Value<String> homeId,
      Value<String> month,
      Value<String> userId,
      Value<DateTime> seenAt,
      Value<int> rowid,
    });

class $$LocalMoneyDateMarksTableFilterComposer
    extends Composer<_$AppDatabase, $LocalMoneyDateMarksTable> {
  $$LocalMoneyDateMarksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get seenAt => $composableBuilder(
    column: $table.seenAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalMoneyDateMarksTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalMoneyDateMarksTable> {
  $$LocalMoneyDateMarksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get seenAt => $composableBuilder(
    column: $table.seenAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalMoneyDateMarksTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalMoneyDateMarksTable> {
  $$LocalMoneyDateMarksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get month =>
      $composableBuilder(column: $table.month, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<DateTime> get seenAt =>
      $composableBuilder(column: $table.seenAt, builder: (column) => column);
}

class $$LocalMoneyDateMarksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalMoneyDateMarksTable,
          LocalMoneyDateMark,
          $$LocalMoneyDateMarksTableFilterComposer,
          $$LocalMoneyDateMarksTableOrderingComposer,
          $$LocalMoneyDateMarksTableAnnotationComposer,
          $$LocalMoneyDateMarksTableCreateCompanionBuilder,
          $$LocalMoneyDateMarksTableUpdateCompanionBuilder,
          (
            LocalMoneyDateMark,
            BaseReferences<
              _$AppDatabase,
              $LocalMoneyDateMarksTable,
              LocalMoneyDateMark
            >,
          ),
          LocalMoneyDateMark,
          PrefetchHooks Function()
        > {
  $$LocalMoneyDateMarksTableTableManager(
    _$AppDatabase db,
    $LocalMoneyDateMarksTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalMoneyDateMarksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalMoneyDateMarksTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalMoneyDateMarksTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> homeId = const Value.absent(),
                Value<String> month = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<DateTime> seenAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalMoneyDateMarksCompanion(
                homeId: homeId,
                month: month,
                userId: userId,
                seenAt: seenAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String homeId,
                required String month,
                required String userId,
                required DateTime seenAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalMoneyDateMarksCompanion.insert(
                homeId: homeId,
                month: month,
                userId: userId,
                seenAt: seenAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalMoneyDateMarksTable, LocalMoneyDateMark>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalMoneyDateMarksTable,
                    LocalMoneyDateMark
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalMoneyDateMarksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalMoneyDateMarksTable,
      LocalMoneyDateMark,
      $$LocalMoneyDateMarksTableFilterComposer,
      $$LocalMoneyDateMarksTableOrderingComposer,
      $$LocalMoneyDateMarksTableAnnotationComposer,
      $$LocalMoneyDateMarksTableCreateCompanionBuilder,
      $$LocalMoneyDateMarksTableUpdateCompanionBuilder,
      (
        LocalMoneyDateMark,
        BaseReferences<
          _$AppDatabase,
          $LocalMoneyDateMarksTable,
          LocalMoneyDateMark
        >,
      ),
      LocalMoneyDateMark,
      PrefetchHooks Function()
    >;
typedef $$LocalPayAllocationsTableCreateCompanionBuilder =
    LocalPayAllocationsCompanion Function({
      required String id,
      required String homeId,
      required String month,
      Value<String?> goalRef,
      required String label,
      required double amountPerMonth,
      Value<String> status,
      required DateTime createdAt,
      required String createdBy,
      Value<DateTime?> updatedAt,
      Value<String?> updatedBy,
      Value<int> rowid,
    });
typedef $$LocalPayAllocationsTableUpdateCompanionBuilder =
    LocalPayAllocationsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> month,
      Value<String?> goalRef,
      Value<String> label,
      Value<double> amountPerMonth,
      Value<String> status,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<DateTime?> updatedAt,
      Value<String?> updatedBy,
      Value<int> rowid,
    });

class $$LocalPayAllocationsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalPayAllocationsTable> {
  $$LocalPayAllocationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get goalRef => $composableBuilder(
    column: $table.goalRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get amountPerMonth => $composableBuilder(
    column: $table.amountPerMonth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalPayAllocationsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalPayAllocationsTable> {
  $$LocalPayAllocationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get goalRef => $composableBuilder(
    column: $table.goalRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get amountPerMonth => $composableBuilder(
    column: $table.amountPerMonth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalPayAllocationsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalPayAllocationsTable> {
  $$LocalPayAllocationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get month =>
      $composableBuilder(column: $table.month, builder: (column) => column);

  GeneratedColumn<String> get goalRef =>
      $composableBuilder(column: $table.goalRef, builder: (column) => column);

  GeneratedColumn<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => column);

  GeneratedColumn<double> get amountPerMonth => $composableBuilder(
    column: $table.amountPerMonth,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get updatedBy =>
      $composableBuilder(column: $table.updatedBy, builder: (column) => column);
}

class $$LocalPayAllocationsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalPayAllocationsTable,
          LocalPayAllocation,
          $$LocalPayAllocationsTableFilterComposer,
          $$LocalPayAllocationsTableOrderingComposer,
          $$LocalPayAllocationsTableAnnotationComposer,
          $$LocalPayAllocationsTableCreateCompanionBuilder,
          $$LocalPayAllocationsTableUpdateCompanionBuilder,
          (
            LocalPayAllocation,
            BaseReferences<
              _$AppDatabase,
              $LocalPayAllocationsTable,
              LocalPayAllocation
            >,
          ),
          LocalPayAllocation,
          PrefetchHooks Function()
        > {
  $$LocalPayAllocationsTableTableManager(
    _$AppDatabase db,
    $LocalPayAllocationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalPayAllocationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalPayAllocationsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalPayAllocationsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> month = const Value.absent(),
                Value<String?> goalRef = const Value.absent(),
                Value<String> label = const Value.absent(),
                Value<double> amountPerMonth = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<String?> updatedBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalPayAllocationsCompanion(
                id: id,
                homeId: homeId,
                month: month,
                goalRef: goalRef,
                label: label,
                amountPerMonth: amountPerMonth,
                status: status,
                createdAt: createdAt,
                createdBy: createdBy,
                updatedAt: updatedAt,
                updatedBy: updatedBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String month,
                Value<String?> goalRef = const Value.absent(),
                required String label,
                required double amountPerMonth,
                Value<String> status = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<String?> updatedBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalPayAllocationsCompanion.insert(
                id: id,
                homeId: homeId,
                month: month,
                goalRef: goalRef,
                label: label,
                amountPerMonth: amountPerMonth,
                status: status,
                createdAt: createdAt,
                createdBy: createdBy,
                updatedAt: updatedAt,
                updatedBy: updatedBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalPayAllocationsTable, LocalPayAllocation>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalPayAllocationsTable,
                    LocalPayAllocation
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalPayAllocationsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalPayAllocationsTable,
      LocalPayAllocation,
      $$LocalPayAllocationsTableFilterComposer,
      $$LocalPayAllocationsTableOrderingComposer,
      $$LocalPayAllocationsTableAnnotationComposer,
      $$LocalPayAllocationsTableCreateCompanionBuilder,
      $$LocalPayAllocationsTableUpdateCompanionBuilder,
      (
        LocalPayAllocation,
        BaseReferences<
          _$AppDatabase,
          $LocalPayAllocationsTable,
          LocalPayAllocation
        >,
      ),
      LocalPayAllocation,
      PrefetchHooks Function()
    >;
typedef $$LocalCommitmentPaymentsTableCreateCompanionBuilder =
    LocalCommitmentPaymentsCompanion Function({
      required String id,
      required String subscriptionId,
      required String dueOn,
      required String state,
      Value<String?> paidOn,
      Value<double?> amount,
      required String source,
      Value<String?> markedBy,
      required DateTime markedAt,
      Value<int> rowid,
    });
typedef $$LocalCommitmentPaymentsTableUpdateCompanionBuilder =
    LocalCommitmentPaymentsCompanion Function({
      Value<String> id,
      Value<String> subscriptionId,
      Value<String> dueOn,
      Value<String> state,
      Value<String?> paidOn,
      Value<double?> amount,
      Value<String> source,
      Value<String?> markedBy,
      Value<DateTime> markedAt,
      Value<int> rowid,
    });

class $$LocalCommitmentPaymentsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalCommitmentPaymentsTable> {
  $$LocalCommitmentPaymentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subscriptionId => $composableBuilder(
    column: $table.subscriptionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueOn => $composableBuilder(
    column: $table.dueOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paidOn => $composableBuilder(
    column: $table.paidOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get markedBy => $composableBuilder(
    column: $table.markedBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get markedAt => $composableBuilder(
    column: $table.markedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalCommitmentPaymentsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalCommitmentPaymentsTable> {
  $$LocalCommitmentPaymentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subscriptionId => $composableBuilder(
    column: $table.subscriptionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueOn => $composableBuilder(
    column: $table.dueOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paidOn => $composableBuilder(
    column: $table.paidOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get markedBy => $composableBuilder(
    column: $table.markedBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get markedAt => $composableBuilder(
    column: $table.markedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalCommitmentPaymentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalCommitmentPaymentsTable> {
  $$LocalCommitmentPaymentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get subscriptionId => $composableBuilder(
    column: $table.subscriptionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dueOn =>
      $composableBuilder(column: $table.dueOn, builder: (column) => column);

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<String> get paidOn =>
      $composableBuilder(column: $table.paidOn, builder: (column) => column);

  GeneratedColumn<double> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get markedBy =>
      $composableBuilder(column: $table.markedBy, builder: (column) => column);

  GeneratedColumn<DateTime> get markedAt =>
      $composableBuilder(column: $table.markedAt, builder: (column) => column);
}

class $$LocalCommitmentPaymentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalCommitmentPaymentsTable,
          LocalCommitmentPayment,
          $$LocalCommitmentPaymentsTableFilterComposer,
          $$LocalCommitmentPaymentsTableOrderingComposer,
          $$LocalCommitmentPaymentsTableAnnotationComposer,
          $$LocalCommitmentPaymentsTableCreateCompanionBuilder,
          $$LocalCommitmentPaymentsTableUpdateCompanionBuilder,
          (
            LocalCommitmentPayment,
            BaseReferences<
              _$AppDatabase,
              $LocalCommitmentPaymentsTable,
              LocalCommitmentPayment
            >,
          ),
          LocalCommitmentPayment,
          PrefetchHooks Function()
        > {
  $$LocalCommitmentPaymentsTableTableManager(
    _$AppDatabase db,
    $LocalCommitmentPaymentsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalCommitmentPaymentsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$LocalCommitmentPaymentsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalCommitmentPaymentsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> subscriptionId = const Value.absent(),
                Value<String> dueOn = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<String?> paidOn = const Value.absent(),
                Value<double?> amount = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> markedBy = const Value.absent(),
                Value<DateTime> markedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalCommitmentPaymentsCompanion(
                id: id,
                subscriptionId: subscriptionId,
                dueOn: dueOn,
                state: state,
                paidOn: paidOn,
                amount: amount,
                source: source,
                markedBy: markedBy,
                markedAt: markedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String subscriptionId,
                required String dueOn,
                required String state,
                Value<String?> paidOn = const Value.absent(),
                Value<double?> amount = const Value.absent(),
                required String source,
                Value<String?> markedBy = const Value.absent(),
                required DateTime markedAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalCommitmentPaymentsCompanion.insert(
                id: id,
                subscriptionId: subscriptionId,
                dueOn: dueOn,
                state: state,
                paidOn: paidOn,
                amount: amount,
                source: source,
                markedBy: markedBy,
                markedAt: markedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $LocalCommitmentPaymentsTable,
                    LocalCommitmentPayment
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalCommitmentPaymentsTable,
                    LocalCommitmentPayment
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalCommitmentPaymentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalCommitmentPaymentsTable,
      LocalCommitmentPayment,
      $$LocalCommitmentPaymentsTableFilterComposer,
      $$LocalCommitmentPaymentsTableOrderingComposer,
      $$LocalCommitmentPaymentsTableAnnotationComposer,
      $$LocalCommitmentPaymentsTableCreateCompanionBuilder,
      $$LocalCommitmentPaymentsTableUpdateCompanionBuilder,
      (
        LocalCommitmentPayment,
        BaseReferences<
          _$AppDatabase,
          $LocalCommitmentPaymentsTable,
          LocalCommitmentPayment
        >,
      ),
      LocalCommitmentPayment,
      PrefetchHooks Function()
    >;
typedef $$LocalAccountsTableCreateCompanionBuilder =
    LocalAccountsCompanion Function({
      required String id,
      required String homeId,
      required String kind,
      required String nickname,
      required String last4,
      required String ownerUserId,
      Value<int?> statementDay,
      Value<int?> dueDay,
      Value<int> topUpDay,
      required DateTime createdAt,
      required String createdBy,
      required DateTime updatedAt,
      Value<DateTime?> closedAt,
      Value<int> rowid,
    });
typedef $$LocalAccountsTableUpdateCompanionBuilder =
    LocalAccountsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> kind,
      Value<String> nickname,
      Value<String> last4,
      Value<String> ownerUserId,
      Value<int?> statementDay,
      Value<int?> dueDay,
      Value<int> topUpDay,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<DateTime> updatedAt,
      Value<DateTime?> closedAt,
      Value<int> rowid,
    });

class $$LocalAccountsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalAccountsTable> {
  $$LocalAccountsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get last4 => $composableBuilder(
    column: $table.last4,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dueDay => $composableBuilder(
    column: $table.dueDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get topUpDay => $composableBuilder(
    column: $table.topUpDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get closedAt => $composableBuilder(
    column: $table.closedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalAccountsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalAccountsTable> {
  $$LocalAccountsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get last4 => $composableBuilder(
    column: $table.last4,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dueDay => $composableBuilder(
    column: $table.dueDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get topUpDay => $composableBuilder(
    column: $table.topUpDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get closedAt => $composableBuilder(
    column: $table.closedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalAccountsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalAccountsTable> {
  $$LocalAccountsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get nickname =>
      $composableBuilder(column: $table.nickname, builder: (column) => column);

  GeneratedColumn<String> get last4 =>
      $composableBuilder(column: $table.last4, builder: (column) => column);

  GeneratedColumn<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dueDay =>
      $composableBuilder(column: $table.dueDay, builder: (column) => column);

  GeneratedColumn<int> get topUpDay =>
      $composableBuilder(column: $table.topUpDay, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get closedAt =>
      $composableBuilder(column: $table.closedAt, builder: (column) => column);
}

class $$LocalAccountsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalAccountsTable,
          LocalAccount,
          $$LocalAccountsTableFilterComposer,
          $$LocalAccountsTableOrderingComposer,
          $$LocalAccountsTableAnnotationComposer,
          $$LocalAccountsTableCreateCompanionBuilder,
          $$LocalAccountsTableUpdateCompanionBuilder,
          (
            LocalAccount,
            BaseReferences<_$AppDatabase, $LocalAccountsTable, LocalAccount>,
          ),
          LocalAccount,
          PrefetchHooks Function()
        > {
  $$LocalAccountsTableTableManager(_$AppDatabase db, $LocalAccountsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalAccountsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalAccountsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalAccountsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> nickname = const Value.absent(),
                Value<String> last4 = const Value.absent(),
                Value<String> ownerUserId = const Value.absent(),
                Value<int?> statementDay = const Value.absent(),
                Value<int?> dueDay = const Value.absent(),
                Value<int> topUpDay = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> closedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalAccountsCompanion(
                id: id,
                homeId: homeId,
                kind: kind,
                nickname: nickname,
                last4: last4,
                ownerUserId: ownerUserId,
                statementDay: statementDay,
                dueDay: dueDay,
                topUpDay: topUpDay,
                createdAt: createdAt,
                createdBy: createdBy,
                updatedAt: updatedAt,
                closedAt: closedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String kind,
                required String nickname,
                required String last4,
                required String ownerUserId,
                Value<int?> statementDay = const Value.absent(),
                Value<int?> dueDay = const Value.absent(),
                Value<int> topUpDay = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                required DateTime updatedAt,
                Value<DateTime?> closedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalAccountsCompanion.insert(
                id: id,
                homeId: homeId,
                kind: kind,
                nickname: nickname,
                last4: last4,
                ownerUserId: ownerUserId,
                statementDay: statementDay,
                dueDay: dueDay,
                topUpDay: topUpDay,
                createdAt: createdAt,
                createdBy: createdBy,
                updatedAt: updatedAt,
                closedAt: closedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalAccountsTable, LocalAccount>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalAccountsTable,
                    LocalAccount
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalAccountsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalAccountsTable,
      LocalAccount,
      $$LocalAccountsTableFilterComposer,
      $$LocalAccountsTableOrderingComposer,
      $$LocalAccountsTableAnnotationComposer,
      $$LocalAccountsTableCreateCompanionBuilder,
      $$LocalAccountsTableUpdateCompanionBuilder,
      (
        LocalAccount,
        BaseReferences<_$AppDatabase, $LocalAccountsTable, LocalAccount>,
      ),
      LocalAccount,
      PrefetchHooks Function()
    >;
typedef $$LocalStatementChecksTableCreateCompanionBuilder =
    LocalStatementChecksCompanion Function({
      required String id,
      required String accountId,
      required String statementOn,
      required String cycleFrom,
      required String cycleTo,
      required double coveTotal,
      required int spendCount,
      required int emiCount,
      required String result,
      required DateTime checkedAt,
      required String checkedBy,
      Value<int> rowid,
    });
typedef $$LocalStatementChecksTableUpdateCompanionBuilder =
    LocalStatementChecksCompanion Function({
      Value<String> id,
      Value<String> accountId,
      Value<String> statementOn,
      Value<String> cycleFrom,
      Value<String> cycleTo,
      Value<double> coveTotal,
      Value<int> spendCount,
      Value<int> emiCount,
      Value<String> result,
      Value<DateTime> checkedAt,
      Value<String> checkedBy,
      Value<int> rowid,
    });

class $$LocalStatementChecksTableFilterComposer
    extends Composer<_$AppDatabase, $LocalStatementChecksTable> {
  $$LocalStatementChecksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get statementOn => $composableBuilder(
    column: $table.statementOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cycleFrom => $composableBuilder(
    column: $table.cycleFrom,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cycleTo => $composableBuilder(
    column: $table.cycleTo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get coveTotal => $composableBuilder(
    column: $table.coveTotal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get spendCount => $composableBuilder(
    column: $table.spendCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get emiCount => $composableBuilder(
    column: $table.emiCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get result => $composableBuilder(
    column: $table.result,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get checkedAt => $composableBuilder(
    column: $table.checkedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get checkedBy => $composableBuilder(
    column: $table.checkedBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalStatementChecksTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalStatementChecksTable> {
  $$LocalStatementChecksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get statementOn => $composableBuilder(
    column: $table.statementOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cycleFrom => $composableBuilder(
    column: $table.cycleFrom,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cycleTo => $composableBuilder(
    column: $table.cycleTo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get coveTotal => $composableBuilder(
    column: $table.coveTotal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get spendCount => $composableBuilder(
    column: $table.spendCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get emiCount => $composableBuilder(
    column: $table.emiCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get result => $composableBuilder(
    column: $table.result,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get checkedAt => $composableBuilder(
    column: $table.checkedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get checkedBy => $composableBuilder(
    column: $table.checkedBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalStatementChecksTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalStatementChecksTable> {
  $$LocalStatementChecksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get statementOn => $composableBuilder(
    column: $table.statementOn,
    builder: (column) => column,
  );

  GeneratedColumn<String> get cycleFrom =>
      $composableBuilder(column: $table.cycleFrom, builder: (column) => column);

  GeneratedColumn<String> get cycleTo =>
      $composableBuilder(column: $table.cycleTo, builder: (column) => column);

  GeneratedColumn<double> get coveTotal =>
      $composableBuilder(column: $table.coveTotal, builder: (column) => column);

  GeneratedColumn<int> get spendCount => $composableBuilder(
    column: $table.spendCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get emiCount =>
      $composableBuilder(column: $table.emiCount, builder: (column) => column);

  GeneratedColumn<String> get result =>
      $composableBuilder(column: $table.result, builder: (column) => column);

  GeneratedColumn<DateTime> get checkedAt =>
      $composableBuilder(column: $table.checkedAt, builder: (column) => column);

  GeneratedColumn<String> get checkedBy =>
      $composableBuilder(column: $table.checkedBy, builder: (column) => column);
}

class $$LocalStatementChecksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalStatementChecksTable,
          LocalStatementCheck,
          $$LocalStatementChecksTableFilterComposer,
          $$LocalStatementChecksTableOrderingComposer,
          $$LocalStatementChecksTableAnnotationComposer,
          $$LocalStatementChecksTableCreateCompanionBuilder,
          $$LocalStatementChecksTableUpdateCompanionBuilder,
          (
            LocalStatementCheck,
            BaseReferences<
              _$AppDatabase,
              $LocalStatementChecksTable,
              LocalStatementCheck
            >,
          ),
          LocalStatementCheck,
          PrefetchHooks Function()
        > {
  $$LocalStatementChecksTableTableManager(
    _$AppDatabase db,
    $LocalStatementChecksTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalStatementChecksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalStatementChecksTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalStatementChecksTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<String> statementOn = const Value.absent(),
                Value<String> cycleFrom = const Value.absent(),
                Value<String> cycleTo = const Value.absent(),
                Value<double> coveTotal = const Value.absent(),
                Value<int> spendCount = const Value.absent(),
                Value<int> emiCount = const Value.absent(),
                Value<String> result = const Value.absent(),
                Value<DateTime> checkedAt = const Value.absent(),
                Value<String> checkedBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalStatementChecksCompanion(
                id: id,
                accountId: accountId,
                statementOn: statementOn,
                cycleFrom: cycleFrom,
                cycleTo: cycleTo,
                coveTotal: coveTotal,
                spendCount: spendCount,
                emiCount: emiCount,
                result: result,
                checkedAt: checkedAt,
                checkedBy: checkedBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String accountId,
                required String statementOn,
                required String cycleFrom,
                required String cycleTo,
                required double coveTotal,
                required int spendCount,
                required int emiCount,
                required String result,
                required DateTime checkedAt,
                required String checkedBy,
                Value<int> rowid = const Value.absent(),
              }) => LocalStatementChecksCompanion.insert(
                id: id,
                accountId: accountId,
                statementOn: statementOn,
                cycleFrom: cycleFrom,
                cycleTo: cycleTo,
                coveTotal: coveTotal,
                spendCount: spendCount,
                emiCount: emiCount,
                result: result,
                checkedAt: checkedAt,
                checkedBy: checkedBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalStatementChecksTable, LocalStatementCheck>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalStatementChecksTable,
                    LocalStatementCheck
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalStatementChecksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalStatementChecksTable,
      LocalStatementCheck,
      $$LocalStatementChecksTableFilterComposer,
      $$LocalStatementChecksTableOrderingComposer,
      $$LocalStatementChecksTableAnnotationComposer,
      $$LocalStatementChecksTableCreateCompanionBuilder,
      $$LocalStatementChecksTableUpdateCompanionBuilder,
      (
        LocalStatementCheck,
        BaseReferences<
          _$AppDatabase,
          $LocalStatementChecksTable,
          LocalStatementCheck
        >,
      ),
      LocalStatementCheck,
      PrefetchHooks Function()
    >;
typedef $$LocalSavingKindsTableCreateCompanionBuilder =
    LocalSavingKindsCompanion Function({
      required String id,
      required String homeId,
      required String key,
      required String name,
      Value<double?> ratePct,
      required DateTime createdAt,
      required String createdBy,
      Value<DateTime?> archivedAt,
      Value<int> rowid,
    });
typedef $$LocalSavingKindsTableUpdateCompanionBuilder =
    LocalSavingKindsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> key,
      Value<String> name,
      Value<double?> ratePct,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<DateTime?> archivedAt,
      Value<int> rowid,
    });

class $$LocalSavingKindsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSavingKindsTable> {
  $$LocalSavingKindsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get ratePct => $composableBuilder(
    column: $table.ratePct,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSavingKindsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSavingKindsTable> {
  $$LocalSavingKindsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get ratePct => $composableBuilder(
    column: $table.ratePct,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSavingKindsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSavingKindsTable> {
  $$LocalSavingKindsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<double> get ratePct =>
      $composableBuilder(column: $table.ratePct, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<DateTime> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );
}

class $$LocalSavingKindsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalSavingKindsTable,
          LocalSavingKind,
          $$LocalSavingKindsTableFilterComposer,
          $$LocalSavingKindsTableOrderingComposer,
          $$LocalSavingKindsTableAnnotationComposer,
          $$LocalSavingKindsTableCreateCompanionBuilder,
          $$LocalSavingKindsTableUpdateCompanionBuilder,
          (
            LocalSavingKind,
            BaseReferences<
              _$AppDatabase,
              $LocalSavingKindsTable,
              LocalSavingKind
            >,
          ),
          LocalSavingKind,
          PrefetchHooks Function()
        > {
  $$LocalSavingKindsTableTableManager(
    _$AppDatabase db,
    $LocalSavingKindsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSavingKindsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSavingKindsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSavingKindsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> key = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<double?> ratePct = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<DateTime?> archivedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingKindsCompanion(
                id: id,
                homeId: homeId,
                key: key,
                name: name,
                ratePct: ratePct,
                createdAt: createdAt,
                createdBy: createdBy,
                archivedAt: archivedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String key,
                required String name,
                Value<double?> ratePct = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                Value<DateTime?> archivedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingKindsCompanion.insert(
                id: id,
                homeId: homeId,
                key: key,
                name: name,
                ratePct: ratePct,
                createdAt: createdAt,
                createdBy: createdBy,
                archivedAt: archivedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSavingKindsTable, LocalSavingKind>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalSavingKindsTable,
                    LocalSavingKind
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSavingKindsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalSavingKindsTable,
      LocalSavingKind,
      $$LocalSavingKindsTableFilterComposer,
      $$LocalSavingKindsTableOrderingComposer,
      $$LocalSavingKindsTableAnnotationComposer,
      $$LocalSavingKindsTableCreateCompanionBuilder,
      $$LocalSavingKindsTableUpdateCompanionBuilder,
      (
        LocalSavingKind,
        BaseReferences<_$AppDatabase, $LocalSavingKindsTable, LocalSavingKind>,
      ),
      LocalSavingKind,
      PrefetchHooks Function()
    >;
typedef $$LocalSavingGoalsTableCreateCompanionBuilder =
    LocalSavingGoalsCompanion Function({
      required String id,
      required String homeId,
      required String name,
      required double targetAmount,
      Value<String?> targetMonth,
      Value<String> putInBy,
      Value<bool> isEmergencyFund,
      required String startedOn,
      Value<String?> note,
      Value<String?> reachedOn,
      Value<String?> usedOn,
      Value<DateTime?> closedAt,
      required DateTime createdAt,
      required String createdBy,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$LocalSavingGoalsTableUpdateCompanionBuilder =
    LocalSavingGoalsCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> name,
      Value<double> targetAmount,
      Value<String?> targetMonth,
      Value<String> putInBy,
      Value<bool> isEmergencyFund,
      Value<String> startedOn,
      Value<String?> note,
      Value<String?> reachedOn,
      Value<String?> usedOn,
      Value<DateTime?> closedAt,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$LocalSavingGoalsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSavingGoalsTable> {
  $$LocalSavingGoalsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get targetAmount => $composableBuilder(
    column: $table.targetAmount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get targetMonth => $composableBuilder(
    column: $table.targetMonth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get putInBy => $composableBuilder(
    column: $table.putInBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isEmergencyFund => $composableBuilder(
    column: $table.isEmergencyFund,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startedOn => $composableBuilder(
    column: $table.startedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reachedOn => $composableBuilder(
    column: $table.reachedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get usedOn => $composableBuilder(
    column: $table.usedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get closedAt => $composableBuilder(
    column: $table.closedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSavingGoalsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSavingGoalsTable> {
  $$LocalSavingGoalsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get targetAmount => $composableBuilder(
    column: $table.targetAmount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get targetMonth => $composableBuilder(
    column: $table.targetMonth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get putInBy => $composableBuilder(
    column: $table.putInBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isEmergencyFund => $composableBuilder(
    column: $table.isEmergencyFund,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startedOn => $composableBuilder(
    column: $table.startedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reachedOn => $composableBuilder(
    column: $table.reachedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get usedOn => $composableBuilder(
    column: $table.usedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get closedAt => $composableBuilder(
    column: $table.closedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSavingGoalsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSavingGoalsTable> {
  $$LocalSavingGoalsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<double> get targetAmount => $composableBuilder(
    column: $table.targetAmount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get targetMonth => $composableBuilder(
    column: $table.targetMonth,
    builder: (column) => column,
  );

  GeneratedColumn<String> get putInBy =>
      $composableBuilder(column: $table.putInBy, builder: (column) => column);

  GeneratedColumn<bool> get isEmergencyFund => $composableBuilder(
    column: $table.isEmergencyFund,
    builder: (column) => column,
  );

  GeneratedColumn<String> get startedOn =>
      $composableBuilder(column: $table.startedOn, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get reachedOn =>
      $composableBuilder(column: $table.reachedOn, builder: (column) => column);

  GeneratedColumn<String> get usedOn =>
      $composableBuilder(column: $table.usedOn, builder: (column) => column);

  GeneratedColumn<DateTime> get closedAt =>
      $composableBuilder(column: $table.closedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$LocalSavingGoalsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalSavingGoalsTable,
          LocalSavingGoal,
          $$LocalSavingGoalsTableFilterComposer,
          $$LocalSavingGoalsTableOrderingComposer,
          $$LocalSavingGoalsTableAnnotationComposer,
          $$LocalSavingGoalsTableCreateCompanionBuilder,
          $$LocalSavingGoalsTableUpdateCompanionBuilder,
          (
            LocalSavingGoal,
            BaseReferences<
              _$AppDatabase,
              $LocalSavingGoalsTable,
              LocalSavingGoal
            >,
          ),
          LocalSavingGoal,
          PrefetchHooks Function()
        > {
  $$LocalSavingGoalsTableTableManager(
    _$AppDatabase db,
    $LocalSavingGoalsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSavingGoalsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSavingGoalsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSavingGoalsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<double> targetAmount = const Value.absent(),
                Value<String?> targetMonth = const Value.absent(),
                Value<String> putInBy = const Value.absent(),
                Value<bool> isEmergencyFund = const Value.absent(),
                Value<String> startedOn = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String?> reachedOn = const Value.absent(),
                Value<String?> usedOn = const Value.absent(),
                Value<DateTime?> closedAt = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingGoalsCompanion(
                id: id,
                homeId: homeId,
                name: name,
                targetAmount: targetAmount,
                targetMonth: targetMonth,
                putInBy: putInBy,
                isEmergencyFund: isEmergencyFund,
                startedOn: startedOn,
                note: note,
                reachedOn: reachedOn,
                usedOn: usedOn,
                closedAt: closedAt,
                createdAt: createdAt,
                createdBy: createdBy,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String name,
                required double targetAmount,
                Value<String?> targetMonth = const Value.absent(),
                Value<String> putInBy = const Value.absent(),
                Value<bool> isEmergencyFund = const Value.absent(),
                required String startedOn,
                Value<String?> note = const Value.absent(),
                Value<String?> reachedOn = const Value.absent(),
                Value<String?> usedOn = const Value.absent(),
                Value<DateTime?> closedAt = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingGoalsCompanion.insert(
                id: id,
                homeId: homeId,
                name: name,
                targetAmount: targetAmount,
                targetMonth: targetMonth,
                putInBy: putInBy,
                isEmergencyFund: isEmergencyFund,
                startedOn: startedOn,
                note: note,
                reachedOn: reachedOn,
                usedOn: usedOn,
                closedAt: closedAt,
                createdAt: createdAt,
                createdBy: createdBy,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSavingGoalsTable, LocalSavingGoal>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalSavingGoalsTable,
                    LocalSavingGoal
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSavingGoalsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalSavingGoalsTable,
      LocalSavingGoal,
      $$LocalSavingGoalsTableFilterComposer,
      $$LocalSavingGoalsTableOrderingComposer,
      $$LocalSavingGoalsTableAnnotationComposer,
      $$LocalSavingGoalsTableCreateCompanionBuilder,
      $$LocalSavingGoalsTableUpdateCompanionBuilder,
      (
        LocalSavingGoal,
        BaseReferences<_$AppDatabase, $LocalSavingGoalsTable, LocalSavingGoal>,
      ),
      LocalSavingGoal,
      PrefetchHooks Function()
    >;
typedef $$LocalSavingPlansTableCreateCompanionBuilder =
    LocalSavingPlansCompanion Function({
      required String subscriptionId,
      required String kindKey,
      Value<String> heldWith,
      Value<String?> goalRef,
      Value<String> howItGoesIn,
      required String startsOn,
      Value<String> fundName,
      Value<String?> folio,
      Value<String> whoPutsIn,
      Value<int> rowid,
    });
typedef $$LocalSavingPlansTableUpdateCompanionBuilder =
    LocalSavingPlansCompanion Function({
      Value<String> subscriptionId,
      Value<String> kindKey,
      Value<String> heldWith,
      Value<String?> goalRef,
      Value<String> howItGoesIn,
      Value<String> startsOn,
      Value<String> fundName,
      Value<String?> folio,
      Value<String> whoPutsIn,
      Value<int> rowid,
    });

class $$LocalSavingPlansTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSavingPlansTable> {
  $$LocalSavingPlansTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get subscriptionId => $composableBuilder(
    column: $table.subscriptionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kindKey => $composableBuilder(
    column: $table.kindKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get heldWith => $composableBuilder(
    column: $table.heldWith,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get goalRef => $composableBuilder(
    column: $table.goalRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get howItGoesIn => $composableBuilder(
    column: $table.howItGoesIn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startsOn => $composableBuilder(
    column: $table.startsOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fundName => $composableBuilder(
    column: $table.fundName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get folio => $composableBuilder(
    column: $table.folio,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get whoPutsIn => $composableBuilder(
    column: $table.whoPutsIn,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSavingPlansTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSavingPlansTable> {
  $$LocalSavingPlansTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get subscriptionId => $composableBuilder(
    column: $table.subscriptionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kindKey => $composableBuilder(
    column: $table.kindKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get heldWith => $composableBuilder(
    column: $table.heldWith,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get goalRef => $composableBuilder(
    column: $table.goalRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get howItGoesIn => $composableBuilder(
    column: $table.howItGoesIn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startsOn => $composableBuilder(
    column: $table.startsOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fundName => $composableBuilder(
    column: $table.fundName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get folio => $composableBuilder(
    column: $table.folio,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get whoPutsIn => $composableBuilder(
    column: $table.whoPutsIn,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSavingPlansTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSavingPlansTable> {
  $$LocalSavingPlansTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get subscriptionId => $composableBuilder(
    column: $table.subscriptionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kindKey =>
      $composableBuilder(column: $table.kindKey, builder: (column) => column);

  GeneratedColumn<String> get heldWith =>
      $composableBuilder(column: $table.heldWith, builder: (column) => column);

  GeneratedColumn<String> get goalRef =>
      $composableBuilder(column: $table.goalRef, builder: (column) => column);

  GeneratedColumn<String> get howItGoesIn => $composableBuilder(
    column: $table.howItGoesIn,
    builder: (column) => column,
  );

  GeneratedColumn<String> get startsOn =>
      $composableBuilder(column: $table.startsOn, builder: (column) => column);

  GeneratedColumn<String> get fundName =>
      $composableBuilder(column: $table.fundName, builder: (column) => column);

  GeneratedColumn<String> get folio =>
      $composableBuilder(column: $table.folio, builder: (column) => column);

  GeneratedColumn<String> get whoPutsIn =>
      $composableBuilder(column: $table.whoPutsIn, builder: (column) => column);
}

class $$LocalSavingPlansTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalSavingPlansTable,
          LocalSavingPlan,
          $$LocalSavingPlansTableFilterComposer,
          $$LocalSavingPlansTableOrderingComposer,
          $$LocalSavingPlansTableAnnotationComposer,
          $$LocalSavingPlansTableCreateCompanionBuilder,
          $$LocalSavingPlansTableUpdateCompanionBuilder,
          (
            LocalSavingPlan,
            BaseReferences<
              _$AppDatabase,
              $LocalSavingPlansTable,
              LocalSavingPlan
            >,
          ),
          LocalSavingPlan,
          PrefetchHooks Function()
        > {
  $$LocalSavingPlansTableTableManager(
    _$AppDatabase db,
    $LocalSavingPlansTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSavingPlansTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSavingPlansTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSavingPlansTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> subscriptionId = const Value.absent(),
                Value<String> kindKey = const Value.absent(),
                Value<String> heldWith = const Value.absent(),
                Value<String?> goalRef = const Value.absent(),
                Value<String> howItGoesIn = const Value.absent(),
                Value<String> startsOn = const Value.absent(),
                Value<String> fundName = const Value.absent(),
                Value<String?> folio = const Value.absent(),
                Value<String> whoPutsIn = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingPlansCompanion(
                subscriptionId: subscriptionId,
                kindKey: kindKey,
                heldWith: heldWith,
                goalRef: goalRef,
                howItGoesIn: howItGoesIn,
                startsOn: startsOn,
                fundName: fundName,
                folio: folio,
                whoPutsIn: whoPutsIn,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String subscriptionId,
                required String kindKey,
                Value<String> heldWith = const Value.absent(),
                Value<String?> goalRef = const Value.absent(),
                Value<String> howItGoesIn = const Value.absent(),
                required String startsOn,
                Value<String> fundName = const Value.absent(),
                Value<String?> folio = const Value.absent(),
                Value<String> whoPutsIn = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingPlansCompanion.insert(
                subscriptionId: subscriptionId,
                kindKey: kindKey,
                heldWith: heldWith,
                goalRef: goalRef,
                howItGoesIn: howItGoesIn,
                startsOn: startsOn,
                fundName: fundName,
                folio: folio,
                whoPutsIn: whoPutsIn,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSavingPlansTable, LocalSavingPlan>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalSavingPlansTable,
                    LocalSavingPlan
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSavingPlansTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalSavingPlansTable,
      LocalSavingPlan,
      $$LocalSavingPlansTableFilterComposer,
      $$LocalSavingPlansTableOrderingComposer,
      $$LocalSavingPlansTableAnnotationComposer,
      $$LocalSavingPlansTableCreateCompanionBuilder,
      $$LocalSavingPlansTableUpdateCompanionBuilder,
      (
        LocalSavingPlan,
        BaseReferences<_$AppDatabase, $LocalSavingPlansTable, LocalSavingPlan>,
      ),
      LocalSavingPlan,
      PrefetchHooks Function()
    >;
typedef $$LocalSavingEntriesTableCreateCompanionBuilder =
    LocalSavingEntriesCompanion Function({
      required String id,
      required String homeId,
      required String kindKey,
      Value<String> heldWith,
      required double amount,
      required String onDate,
      required String source,
      Value<String?> subscriptionRef,
      Value<String?> dueOn,
      Value<String?> accountRef,
      Value<String?> goalRef,
      Value<String> putInBy,
      Value<String?> maturesOn,
      Value<String?> note,
      required DateTime createdAt,
      required String createdBy,
      Value<int> rowid,
    });
typedef $$LocalSavingEntriesTableUpdateCompanionBuilder =
    LocalSavingEntriesCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> kindKey,
      Value<String> heldWith,
      Value<double> amount,
      Value<String> onDate,
      Value<String> source,
      Value<String?> subscriptionRef,
      Value<String?> dueOn,
      Value<String?> accountRef,
      Value<String?> goalRef,
      Value<String> putInBy,
      Value<String?> maturesOn,
      Value<String?> note,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<int> rowid,
    });

class $$LocalSavingEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSavingEntriesTable> {
  $$LocalSavingEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kindKey => $composableBuilder(
    column: $table.kindKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get heldWith => $composableBuilder(
    column: $table.heldWith,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get onDate => $composableBuilder(
    column: $table.onDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subscriptionRef => $composableBuilder(
    column: $table.subscriptionRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueOn => $composableBuilder(
    column: $table.dueOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get goalRef => $composableBuilder(
    column: $table.goalRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get putInBy => $composableBuilder(
    column: $table.putInBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get maturesOn => $composableBuilder(
    column: $table.maturesOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSavingEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSavingEntriesTable> {
  $$LocalSavingEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kindKey => $composableBuilder(
    column: $table.kindKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get heldWith => $composableBuilder(
    column: $table.heldWith,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get onDate => $composableBuilder(
    column: $table.onDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subscriptionRef => $composableBuilder(
    column: $table.subscriptionRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueOn => $composableBuilder(
    column: $table.dueOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get goalRef => $composableBuilder(
    column: $table.goalRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get putInBy => $composableBuilder(
    column: $table.putInBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get maturesOn => $composableBuilder(
    column: $table.maturesOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSavingEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSavingEntriesTable> {
  $$LocalSavingEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get kindKey =>
      $composableBuilder(column: $table.kindKey, builder: (column) => column);

  GeneratedColumn<String> get heldWith =>
      $composableBuilder(column: $table.heldWith, builder: (column) => column);

  GeneratedColumn<double> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<String> get onDate =>
      $composableBuilder(column: $table.onDate, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get subscriptionRef => $composableBuilder(
    column: $table.subscriptionRef,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dueOn =>
      $composableBuilder(column: $table.dueOn, builder: (column) => column);

  GeneratedColumn<String> get accountRef => $composableBuilder(
    column: $table.accountRef,
    builder: (column) => column,
  );

  GeneratedColumn<String> get goalRef =>
      $composableBuilder(column: $table.goalRef, builder: (column) => column);

  GeneratedColumn<String> get putInBy =>
      $composableBuilder(column: $table.putInBy, builder: (column) => column);

  GeneratedColumn<String> get maturesOn =>
      $composableBuilder(column: $table.maturesOn, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);
}

class $$LocalSavingEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalSavingEntriesTable,
          LocalSavingEntry,
          $$LocalSavingEntriesTableFilterComposer,
          $$LocalSavingEntriesTableOrderingComposer,
          $$LocalSavingEntriesTableAnnotationComposer,
          $$LocalSavingEntriesTableCreateCompanionBuilder,
          $$LocalSavingEntriesTableUpdateCompanionBuilder,
          (
            LocalSavingEntry,
            BaseReferences<
              _$AppDatabase,
              $LocalSavingEntriesTable,
              LocalSavingEntry
            >,
          ),
          LocalSavingEntry,
          PrefetchHooks Function()
        > {
  $$LocalSavingEntriesTableTableManager(
    _$AppDatabase db,
    $LocalSavingEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSavingEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSavingEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSavingEntriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> kindKey = const Value.absent(),
                Value<String> heldWith = const Value.absent(),
                Value<double> amount = const Value.absent(),
                Value<String> onDate = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> subscriptionRef = const Value.absent(),
                Value<String?> dueOn = const Value.absent(),
                Value<String?> accountRef = const Value.absent(),
                Value<String?> goalRef = const Value.absent(),
                Value<String> putInBy = const Value.absent(),
                Value<String?> maturesOn = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingEntriesCompanion(
                id: id,
                homeId: homeId,
                kindKey: kindKey,
                heldWith: heldWith,
                amount: amount,
                onDate: onDate,
                source: source,
                subscriptionRef: subscriptionRef,
                dueOn: dueOn,
                accountRef: accountRef,
                goalRef: goalRef,
                putInBy: putInBy,
                maturesOn: maturesOn,
                note: note,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String kindKey,
                Value<String> heldWith = const Value.absent(),
                required double amount,
                required String onDate,
                required String source,
                Value<String?> subscriptionRef = const Value.absent(),
                Value<String?> dueOn = const Value.absent(),
                Value<String?> accountRef = const Value.absent(),
                Value<String?> goalRef = const Value.absent(),
                Value<String> putInBy = const Value.absent(),
                Value<String?> maturesOn = const Value.absent(),
                Value<String?> note = const Value.absent(),
                required DateTime createdAt,
                required String createdBy,
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingEntriesCompanion.insert(
                id: id,
                homeId: homeId,
                kindKey: kindKey,
                heldWith: heldWith,
                amount: amount,
                onDate: onDate,
                source: source,
                subscriptionRef: subscriptionRef,
                dueOn: dueOn,
                accountRef: accountRef,
                goalRef: goalRef,
                putInBy: putInBy,
                maturesOn: maturesOn,
                note: note,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSavingEntriesTable, LocalSavingEntry>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalSavingEntriesTable,
                    LocalSavingEntry
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSavingEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalSavingEntriesTable,
      LocalSavingEntry,
      $$LocalSavingEntriesTableFilterComposer,
      $$LocalSavingEntriesTableOrderingComposer,
      $$LocalSavingEntriesTableAnnotationComposer,
      $$LocalSavingEntriesTableCreateCompanionBuilder,
      $$LocalSavingEntriesTableUpdateCompanionBuilder,
      (
        LocalSavingEntry,
        BaseReferences<
          _$AppDatabase,
          $LocalSavingEntriesTable,
          LocalSavingEntry
        >,
      ),
      LocalSavingEntry,
      PrefetchHooks Function()
    >;
typedef $$LocalSavingValuesTableCreateCompanionBuilder =
    LocalSavingValuesCompanion Function({
      required String id,
      required String homeId,
      required String kindKey,
      required double worth,
      required String asOn,
      required DateTime createdAt,
      required String createdBy,
      Value<int> rowid,
    });
typedef $$LocalSavingValuesTableUpdateCompanionBuilder =
    LocalSavingValuesCompanion Function({
      Value<String> id,
      Value<String> homeId,
      Value<String> kindKey,
      Value<double> worth,
      Value<String> asOn,
      Value<DateTime> createdAt,
      Value<String> createdBy,
      Value<int> rowid,
    });

class $$LocalSavingValuesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSavingValuesTable> {
  $$LocalSavingValuesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kindKey => $composableBuilder(
    column: $table.kindKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get worth => $composableBuilder(
    column: $table.worth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get asOn => $composableBuilder(
    column: $table.asOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSavingValuesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSavingValuesTable> {
  $$LocalSavingValuesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeId => $composableBuilder(
    column: $table.homeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kindKey => $composableBuilder(
    column: $table.kindKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get worth => $composableBuilder(
    column: $table.worth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get asOn => $composableBuilder(
    column: $table.asOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSavingValuesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSavingValuesTable> {
  $$LocalSavingValuesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get homeId =>
      $composableBuilder(column: $table.homeId, builder: (column) => column);

  GeneratedColumn<String> get kindKey =>
      $composableBuilder(column: $table.kindKey, builder: (column) => column);

  GeneratedColumn<double> get worth =>
      $composableBuilder(column: $table.worth, builder: (column) => column);

  GeneratedColumn<String> get asOn =>
      $composableBuilder(column: $table.asOn, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);
}

class $$LocalSavingValuesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalSavingValuesTable,
          LocalSavingValue,
          $$LocalSavingValuesTableFilterComposer,
          $$LocalSavingValuesTableOrderingComposer,
          $$LocalSavingValuesTableAnnotationComposer,
          $$LocalSavingValuesTableCreateCompanionBuilder,
          $$LocalSavingValuesTableUpdateCompanionBuilder,
          (
            LocalSavingValue,
            BaseReferences<
              _$AppDatabase,
              $LocalSavingValuesTable,
              LocalSavingValue
            >,
          ),
          LocalSavingValue,
          PrefetchHooks Function()
        > {
  $$LocalSavingValuesTableTableManager(
    _$AppDatabase db,
    $LocalSavingValuesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSavingValuesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSavingValuesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSavingValuesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> homeId = const Value.absent(),
                Value<String> kindKey = const Value.absent(),
                Value<double> worth = const Value.absent(),
                Value<String> asOn = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingValuesCompanion(
                id: id,
                homeId: homeId,
                kindKey: kindKey,
                worth: worth,
                asOn: asOn,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String homeId,
                required String kindKey,
                required double worth,
                required String asOn,
                required DateTime createdAt,
                required String createdBy,
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingValuesCompanion.insert(
                id: id,
                homeId: homeId,
                kindKey: kindKey,
                worth: worth,
                asOn: asOn,
                createdAt: createdAt,
                createdBy: createdBy,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSavingValuesTable, LocalSavingValue>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalSavingValuesTable,
                    LocalSavingValue
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSavingValuesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalSavingValuesTable,
      LocalSavingValue,
      $$LocalSavingValuesTableFilterComposer,
      $$LocalSavingValuesTableOrderingComposer,
      $$LocalSavingValuesTableAnnotationComposer,
      $$LocalSavingValuesTableCreateCompanionBuilder,
      $$LocalSavingValuesTableUpdateCompanionBuilder,
      (
        LocalSavingValue,
        BaseReferences<
          _$AppDatabase,
          $LocalSavingValuesTable,
          LocalSavingValue
        >,
      ),
      LocalSavingValue,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$LocalHomesTableTableManager get localHomes =>
      $$LocalHomesTableTableManager(_db, _db.localHomes);
  $$LocalListsTableTableManager get localLists =>
      $$LocalListsTableTableManager(_db, _db.localLists);
  $$LocalListItemsTableTableManager get localListItems =>
      $$LocalListItemsTableTableManager(_db, _db.localListItems);
  $$LocalSubscriptionsTableTableManager get localSubscriptions =>
      $$LocalSubscriptionsTableTableManager(_db, _db.localSubscriptions);
  $$LocalExpensesTableTableManager get localExpenses =>
      $$LocalExpensesTableTableManager(_db, _db.localExpenses);
  $$LocalHabitsTableTableManager get localHabits =>
      $$LocalHabitsTableTableManager(_db, _db.localHabits);
  $$LocalHabitCheckinsTableTableManager get localHabitCheckins =>
      $$LocalHabitCheckinsTableTableManager(_db, _db.localHabitCheckins);
  $$LocalCalendarEventsTableTableManager get localCalendarEvents =>
      $$LocalCalendarEventsTableTableManager(_db, _db.localCalendarEvents);
  $$LocalOutboxEventsTableTableManager get localOutboxEvents =>
      $$LocalOutboxEventsTableTableManager(_db, _db.localOutboxEvents);
  $$LocalActivityEventsTableTableManager get localActivityEvents =>
      $$LocalActivityEventsTableTableManager(_db, _db.localActivityEvents);
  $$LocalNotificationPreferencesTableTableManager
  get localNotificationPreferences =>
      $$LocalNotificationPreferencesTableTableManager(
        _db,
        _db.localNotificationPreferences,
      );
  $$LocalRoadmapItemsTableTableManager get localRoadmapItems =>
      $$LocalRoadmapItemsTableTableManager(_db, _db.localRoadmapItems);
  $$LocalRoutinesTableTableManager get localRoutines =>
      $$LocalRoutinesTableTableManager(_db, _db.localRoutines);
  $$LocalRoutineEventsTableTableManager get localRoutineEvents =>
      $$LocalRoutineEventsTableTableManager(_db, _db.localRoutineEvents);
  $$LocalAppliedEventsTableTableManager get localAppliedEvents =>
      $$LocalAppliedEventsTableTableManager(_db, _db.localAppliedEvents);
  $$LocalDeletedTombstonesTableTableManager get localDeletedTombstones =>
      $$LocalDeletedTombstonesTableTableManager(
        _db,
        _db.localDeletedTombstones,
      );
  $$LocalCheckinRemindersTableTableManager get localCheckinReminders =>
      $$LocalCheckinRemindersTableTableManager(_db, _db.localCheckinReminders);
  $$LocalPetsTableTableManager get localPets =>
      $$LocalPetsTableTableManager(_db, _db.localPets);
  $$LocalPetTagsTableTableManager get localPetTags =>
      $$LocalPetTagsTableTableManager(_db, _db.localPetTags);
  $$LocalHomeLayoutsTableTableManager get localHomeLayouts =>
      $$LocalHomeLayoutsTableTableManager(_db, _db.localHomeLayouts);
  $$LocalBudgetMonthsTableTableManager get localBudgetMonths =>
      $$LocalBudgetMonthsTableTableManager(_db, _db.localBudgetMonths);
  $$LocalIncomesTableTableManager get localIncomes =>
      $$LocalIncomesTableTableManager(_db, _db.localIncomes);
  $$LocalIncomeAmountsTableTableManager get localIncomeAmounts =>
      $$LocalIncomeAmountsTableTableManager(_db, _db.localIncomeAmounts);
  $$LocalIncomeReceiptsTableTableManager get localIncomeReceipts =>
      $$LocalIncomeReceiptsTableTableManager(_db, _db.localIncomeReceipts);
  $$LocalMoneyDateMarksTableTableManager get localMoneyDateMarks =>
      $$LocalMoneyDateMarksTableTableManager(_db, _db.localMoneyDateMarks);
  $$LocalPayAllocationsTableTableManager get localPayAllocations =>
      $$LocalPayAllocationsTableTableManager(_db, _db.localPayAllocations);
  $$LocalCommitmentPaymentsTableTableManager get localCommitmentPayments =>
      $$LocalCommitmentPaymentsTableTableManager(
        _db,
        _db.localCommitmentPayments,
      );
  $$LocalAccountsTableTableManager get localAccounts =>
      $$LocalAccountsTableTableManager(_db, _db.localAccounts);
  $$LocalStatementChecksTableTableManager get localStatementChecks =>
      $$LocalStatementChecksTableTableManager(_db, _db.localStatementChecks);
  $$LocalSavingKindsTableTableManager get localSavingKinds =>
      $$LocalSavingKindsTableTableManager(_db, _db.localSavingKinds);
  $$LocalSavingGoalsTableTableManager get localSavingGoals =>
      $$LocalSavingGoalsTableTableManager(_db, _db.localSavingGoals);
  $$LocalSavingPlansTableTableManager get localSavingPlans =>
      $$LocalSavingPlansTableTableManager(_db, _db.localSavingPlans);
  $$LocalSavingEntriesTableTableManager get localSavingEntries =>
      $$LocalSavingEntriesTableTableManager(_db, _db.localSavingEntries);
  $$LocalSavingValuesTableTableManager get localSavingValues =>
      $$LocalSavingValuesTableTableManager(_db, _db.localSavingValues);
}
