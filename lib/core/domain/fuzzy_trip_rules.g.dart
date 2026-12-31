// GENERATED CODE - DO NOT MODIFY BY HAND

// ignore_for_file: deprecated_member_use_from_same_package

part of 'fuzzy_trip_rules.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_FuzzyTripRules _$FuzzyTripRulesFromJson(Map<String, dynamic> json) =>
    _FuzzyTripRules(
      factors:
          (json['factors'] as List<dynamic>?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          const <double>[],
      sharesVersion: (json['sharesVersion'] as num?)?.toInt() ?? 0,
      tanks: (json['tanks'] as num?)?.toInt() ?? 0,
      testedTanks: (json['testedTanks'] as num?)?.toInt() ?? 0,
      rulesErrorPct: (json['rulesErrorPct'] as num?)?.toDouble(),
      gainErrorPct: (json['gainErrorPct'] as num?)?.toDouble(),
      active: json['active'] as bool? ?? false,
    );

Map<String, dynamic> _$FuzzyTripRulesToJson(_FuzzyTripRules instance) =>
    <String, dynamic>{
      'factors': instance.factors,
      'sharesVersion': instance.sharesVersion,
      'tanks': instance.tanks,
      'testedTanks': instance.testedTanks,
      'rulesErrorPct': instance.rulesErrorPct,
      'gainErrorPct': instance.gainErrorPct,
      'active': instance.active,
    };
