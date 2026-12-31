// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'fuzzy_trip_rules.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$FuzzyTripRules {

/// Multiplier on the raw physics litres per driving regime, in
/// `FuzzyRegime` order.
 List<double> get factors;/// `kFuzzySharesVersion` the factors were fitted under.
 int get sharesVersion;/// Full tanks the fit used.
 int get tanks;/// Tanks predicted BEFORE they were learned from — the proof.
 int get testedTanks;/// Mean absolute error over [testedTanks], in percent: the rules, and
/// the single pump gain on exactly the same tanks.
 double? get rulesErrorPct; double? get gainErrorPct;/// The rules beat the single gain clearly enough to be used.
 bool get active;
/// Create a copy of FuzzyTripRules
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$FuzzyTripRulesCopyWith<FuzzyTripRules> get copyWith => _$FuzzyTripRulesCopyWithImpl<FuzzyTripRules>(this as FuzzyTripRules, _$identity);

  /// Serializes this FuzzyTripRules to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is FuzzyTripRules&&const DeepCollectionEquality().equals(other.factors, factors)&&(identical(other.sharesVersion, sharesVersion) || other.sharesVersion == sharesVersion)&&(identical(other.tanks, tanks) || other.tanks == tanks)&&(identical(other.testedTanks, testedTanks) || other.testedTanks == testedTanks)&&(identical(other.rulesErrorPct, rulesErrorPct) || other.rulesErrorPct == rulesErrorPct)&&(identical(other.gainErrorPct, gainErrorPct) || other.gainErrorPct == gainErrorPct)&&(identical(other.active, active) || other.active == active));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,const DeepCollectionEquality().hash(factors),sharesVersion,tanks,testedTanks,rulesErrorPct,gainErrorPct,active);

@override
String toString() {
  return 'FuzzyTripRules(factors: $factors, sharesVersion: $sharesVersion, tanks: $tanks, testedTanks: $testedTanks, rulesErrorPct: $rulesErrorPct, gainErrorPct: $gainErrorPct, active: $active)';
}


}

/// @nodoc
abstract mixin class $FuzzyTripRulesCopyWith<$Res>  {
  factory $FuzzyTripRulesCopyWith(FuzzyTripRules value, $Res Function(FuzzyTripRules) _then) = _$FuzzyTripRulesCopyWithImpl;
@useResult
$Res call({
 List<double> factors, int sharesVersion, int tanks, int testedTanks, double? rulesErrorPct, double? gainErrorPct, bool active
});




}
/// @nodoc
class _$FuzzyTripRulesCopyWithImpl<$Res>
    implements $FuzzyTripRulesCopyWith<$Res> {
  _$FuzzyTripRulesCopyWithImpl(this._self, this._then);

  final FuzzyTripRules _self;
  final $Res Function(FuzzyTripRules) _then;

/// Create a copy of FuzzyTripRules
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? factors = null,Object? sharesVersion = null,Object? tanks = null,Object? testedTanks = null,Object? rulesErrorPct = freezed,Object? gainErrorPct = freezed,Object? active = null,}) {
  return _then(_self.copyWith(
factors: null == factors ? _self.factors : factors // ignore: cast_nullable_to_non_nullable
as List<double>,sharesVersion: null == sharesVersion ? _self.sharesVersion : sharesVersion // ignore: cast_nullable_to_non_nullable
as int,tanks: null == tanks ? _self.tanks : tanks // ignore: cast_nullable_to_non_nullable
as int,testedTanks: null == testedTanks ? _self.testedTanks : testedTanks // ignore: cast_nullable_to_non_nullable
as int,rulesErrorPct: freezed == rulesErrorPct ? _self.rulesErrorPct : rulesErrorPct // ignore: cast_nullable_to_non_nullable
as double?,gainErrorPct: freezed == gainErrorPct ? _self.gainErrorPct : gainErrorPct // ignore: cast_nullable_to_non_nullable
as double?,active: null == active ? _self.active : active // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [FuzzyTripRules].
extension FuzzyTripRulesPatterns on FuzzyTripRules {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _FuzzyTripRules value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _FuzzyTripRules() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _FuzzyTripRules value)  $default,){
final _that = this;
switch (_that) {
case _FuzzyTripRules():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _FuzzyTripRules value)?  $default,){
final _that = this;
switch (_that) {
case _FuzzyTripRules() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<double> factors,  int sharesVersion,  int tanks,  int testedTanks,  double? rulesErrorPct,  double? gainErrorPct,  bool active)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _FuzzyTripRules() when $default != null:
return $default(_that.factors,_that.sharesVersion,_that.tanks,_that.testedTanks,_that.rulesErrorPct,_that.gainErrorPct,_that.active);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<double> factors,  int sharesVersion,  int tanks,  int testedTanks,  double? rulesErrorPct,  double? gainErrorPct,  bool active)  $default,) {final _that = this;
switch (_that) {
case _FuzzyTripRules():
return $default(_that.factors,_that.sharesVersion,_that.tanks,_that.testedTanks,_that.rulesErrorPct,_that.gainErrorPct,_that.active);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<double> factors,  int sharesVersion,  int tanks,  int testedTanks,  double? rulesErrorPct,  double? gainErrorPct,  bool active)?  $default,) {final _that = this;
switch (_that) {
case _FuzzyTripRules() when $default != null:
return $default(_that.factors,_that.sharesVersion,_that.tanks,_that.testedTanks,_that.rulesErrorPct,_that.gainErrorPct,_that.active);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _FuzzyTripRules implements FuzzyTripRules {
  const _FuzzyTripRules({final  List<double> factors = const <double>[], this.sharesVersion = 0, this.tanks = 0, this.testedTanks = 0, this.rulesErrorPct, this.gainErrorPct, this.active = false}): _factors = factors;
  factory _FuzzyTripRules.fromJson(Map<String, dynamic> json) => _$FuzzyTripRulesFromJson(json);

/// Multiplier on the raw physics litres per driving regime, in
/// `FuzzyRegime` order.
 final  List<double> _factors;
/// Multiplier on the raw physics litres per driving regime, in
/// `FuzzyRegime` order.
@override@JsonKey() List<double> get factors {
  if (_factors is EqualUnmodifiableListView) return _factors;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_factors);
}

/// `kFuzzySharesVersion` the factors were fitted under.
@override@JsonKey() final  int sharesVersion;
/// Full tanks the fit used.
@override@JsonKey() final  int tanks;
/// Tanks predicted BEFORE they were learned from — the proof.
@override@JsonKey() final  int testedTanks;
/// Mean absolute error over [testedTanks], in percent: the rules, and
/// the single pump gain on exactly the same tanks.
@override final  double? rulesErrorPct;
@override final  double? gainErrorPct;
/// The rules beat the single gain clearly enough to be used.
@override@JsonKey() final  bool active;

/// Create a copy of FuzzyTripRules
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$FuzzyTripRulesCopyWith<_FuzzyTripRules> get copyWith => __$FuzzyTripRulesCopyWithImpl<_FuzzyTripRules>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$FuzzyTripRulesToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _FuzzyTripRules&&const DeepCollectionEquality().equals(other._factors, _factors)&&(identical(other.sharesVersion, sharesVersion) || other.sharesVersion == sharesVersion)&&(identical(other.tanks, tanks) || other.tanks == tanks)&&(identical(other.testedTanks, testedTanks) || other.testedTanks == testedTanks)&&(identical(other.rulesErrorPct, rulesErrorPct) || other.rulesErrorPct == rulesErrorPct)&&(identical(other.gainErrorPct, gainErrorPct) || other.gainErrorPct == gainErrorPct)&&(identical(other.active, active) || other.active == active));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,const DeepCollectionEquality().hash(_factors),sharesVersion,tanks,testedTanks,rulesErrorPct,gainErrorPct,active);

@override
String toString() {
  return 'FuzzyTripRules(factors: $factors, sharesVersion: $sharesVersion, tanks: $tanks, testedTanks: $testedTanks, rulesErrorPct: $rulesErrorPct, gainErrorPct: $gainErrorPct, active: $active)';
}


}

/// @nodoc
abstract mixin class _$FuzzyTripRulesCopyWith<$Res> implements $FuzzyTripRulesCopyWith<$Res> {
  factory _$FuzzyTripRulesCopyWith(_FuzzyTripRules value, $Res Function(_FuzzyTripRules) _then) = __$FuzzyTripRulesCopyWithImpl;
@override @useResult
$Res call({
 List<double> factors, int sharesVersion, int tanks, int testedTanks, double? rulesErrorPct, double? gainErrorPct, bool active
});




}
/// @nodoc
class __$FuzzyTripRulesCopyWithImpl<$Res>
    implements _$FuzzyTripRulesCopyWith<$Res> {
  __$FuzzyTripRulesCopyWithImpl(this._self, this._then);

  final _FuzzyTripRules _self;
  final $Res Function(_FuzzyTripRules) _then;

/// Create a copy of FuzzyTripRules
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? factors = null,Object? sharesVersion = null,Object? tanks = null,Object? testedTanks = null,Object? rulesErrorPct = freezed,Object? gainErrorPct = freezed,Object? active = null,}) {
  return _then(_FuzzyTripRules(
factors: null == factors ? _self._factors : factors // ignore: cast_nullable_to_non_nullable
as List<double>,sharesVersion: null == sharesVersion ? _self.sharesVersion : sharesVersion // ignore: cast_nullable_to_non_nullable
as int,tanks: null == tanks ? _self.tanks : tanks // ignore: cast_nullable_to_non_nullable
as int,testedTanks: null == testedTanks ? _self.testedTanks : testedTanks // ignore: cast_nullable_to_non_nullable
as int,rulesErrorPct: freezed == rulesErrorPct ? _self.rulesErrorPct : rulesErrorPct // ignore: cast_nullable_to_non_nullable
as double?,gainErrorPct: freezed == gainErrorPct ? _self.gainErrorPct : gainErrorPct // ignore: cast_nullable_to_non_nullable
as double?,active: null == active ? _self.active : active // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
