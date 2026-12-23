// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'vehicle_profile.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ChargingPreferences {

 int get minSocPercent; int get maxSocPercent; List<String> get preferredNetworks;
/// Create a copy of ChargingPreferences
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ChargingPreferencesCopyWith<ChargingPreferences> get copyWith => _$ChargingPreferencesCopyWithImpl<ChargingPreferences>(this as ChargingPreferences, _$identity);

  /// Serializes this ChargingPreferences to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ChargingPreferences&&(identical(other.minSocPercent, minSocPercent) || other.minSocPercent == minSocPercent)&&(identical(other.maxSocPercent, maxSocPercent) || other.maxSocPercent == maxSocPercent)&&const DeepCollectionEquality().equals(other.preferredNetworks, preferredNetworks));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,minSocPercent,maxSocPercent,const DeepCollectionEquality().hash(preferredNetworks));

@override
String toString() {
  return 'ChargingPreferences(minSocPercent: $minSocPercent, maxSocPercent: $maxSocPercent, preferredNetworks: $preferredNetworks)';
}


}

/// @nodoc
abstract mixin class $ChargingPreferencesCopyWith<$Res>  {
  factory $ChargingPreferencesCopyWith(ChargingPreferences value, $Res Function(ChargingPreferences) _then) = _$ChargingPreferencesCopyWithImpl;
@useResult
$Res call({
 int minSocPercent, int maxSocPercent, List<String> preferredNetworks
});




}
/// @nodoc
class _$ChargingPreferencesCopyWithImpl<$Res>
    implements $ChargingPreferencesCopyWith<$Res> {
  _$ChargingPreferencesCopyWithImpl(this._self, this._then);

  final ChargingPreferences _self;
  final $Res Function(ChargingPreferences) _then;

/// Create a copy of ChargingPreferences
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? minSocPercent = null,Object? maxSocPercent = null,Object? preferredNetworks = null,}) {
  return _then(_self.copyWith(
minSocPercent: null == minSocPercent ? _self.minSocPercent : minSocPercent // ignore: cast_nullable_to_non_nullable
as int,maxSocPercent: null == maxSocPercent ? _self.maxSocPercent : maxSocPercent // ignore: cast_nullable_to_non_nullable
as int,preferredNetworks: null == preferredNetworks ? _self.preferredNetworks : preferredNetworks // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}

}


/// Adds pattern-matching-related methods to [ChargingPreferences].
extension ChargingPreferencesPatterns on ChargingPreferences {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ChargingPreferences value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ChargingPreferences() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ChargingPreferences value)  $default,){
final _that = this;
switch (_that) {
case _ChargingPreferences():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ChargingPreferences value)?  $default,){
final _that = this;
switch (_that) {
case _ChargingPreferences() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int minSocPercent,  int maxSocPercent,  List<String> preferredNetworks)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ChargingPreferences() when $default != null:
return $default(_that.minSocPercent,_that.maxSocPercent,_that.preferredNetworks);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int minSocPercent,  int maxSocPercent,  List<String> preferredNetworks)  $default,) {final _that = this;
switch (_that) {
case _ChargingPreferences():
return $default(_that.minSocPercent,_that.maxSocPercent,_that.preferredNetworks);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int minSocPercent,  int maxSocPercent,  List<String> preferredNetworks)?  $default,) {final _that = this;
switch (_that) {
case _ChargingPreferences() when $default != null:
return $default(_that.minSocPercent,_that.maxSocPercent,_that.preferredNetworks);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ChargingPreferences implements ChargingPreferences {
  const _ChargingPreferences({this.minSocPercent = 20, this.maxSocPercent = 80, final  List<String> preferredNetworks = const <String>[]}): _preferredNetworks = preferredNetworks;
  factory _ChargingPreferences.fromJson(Map<String, dynamic> json) => _$ChargingPreferencesFromJson(json);

@override@JsonKey() final  int minSocPercent;
@override@JsonKey() final  int maxSocPercent;
 final  List<String> _preferredNetworks;
@override@JsonKey() List<String> get preferredNetworks {
  if (_preferredNetworks is EqualUnmodifiableListView) return _preferredNetworks;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_preferredNetworks);
}


/// Create a copy of ChargingPreferences
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ChargingPreferencesCopyWith<_ChargingPreferences> get copyWith => __$ChargingPreferencesCopyWithImpl<_ChargingPreferences>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ChargingPreferencesToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ChargingPreferences&&(identical(other.minSocPercent, minSocPercent) || other.minSocPercent == minSocPercent)&&(identical(other.maxSocPercent, maxSocPercent) || other.maxSocPercent == maxSocPercent)&&const DeepCollectionEquality().equals(other._preferredNetworks, _preferredNetworks));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,minSocPercent,maxSocPercent,const DeepCollectionEquality().hash(_preferredNetworks));

@override
String toString() {
  return 'ChargingPreferences(minSocPercent: $minSocPercent, maxSocPercent: $maxSocPercent, preferredNetworks: $preferredNetworks)';
}


}

/// @nodoc
abstract mixin class _$ChargingPreferencesCopyWith<$Res> implements $ChargingPreferencesCopyWith<$Res> {
  factory _$ChargingPreferencesCopyWith(_ChargingPreferences value, $Res Function(_ChargingPreferences) _then) = __$ChargingPreferencesCopyWithImpl;
@override @useResult
$Res call({
 int minSocPercent, int maxSocPercent, List<String> preferredNetworks
});




}
/// @nodoc
class __$ChargingPreferencesCopyWithImpl<$Res>
    implements _$ChargingPreferencesCopyWith<$Res> {
  __$ChargingPreferencesCopyWithImpl(this._self, this._then);

  final _ChargingPreferences _self;
  final $Res Function(_ChargingPreferences) _then;

/// Create a copy of ChargingPreferences
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? minSocPercent = null,Object? maxSocPercent = null,Object? preferredNetworks = null,}) {
  return _then(_ChargingPreferences(
minSocPercent: null == minSocPercent ? _self.minSocPercent : minSocPercent // ignore: cast_nullable_to_non_nullable
as int,maxSocPercent: null == maxSocPercent ? _self.maxSocPercent : maxSocPercent // ignore: cast_nullable_to_non_nullable
as int,preferredNetworks: null == preferredNetworks ? _self._preferredNetworks : preferredNetworks // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}


/// @nodoc
mixin _$VehicleProfile {

 String get id; String get name;@VehicleTypeJsonConverter() VehicleType get type;// EV fields
 double? get batteryKwh; double? get maxChargingKw;@ConnectorTypeSetConverter() Set<ConnectorType> get supportedConnectors;@ChargingPreferencesJsonConverter() ChargingPreferences get chargingPreferences;// Combustion fields
 double? get tankCapacityL; String? get preferredFuelType;// Multi-fuel capability (#2885 / Epic #2881). When `true` the user
// has declared this vehicle may be filled with more than one fuel
// type — the canonical case is a flex-fuel petrol car alternating
// E85 / E10 / E5 depending on availability. Drives:
//   * the per-fill fuel prompt on the Add-Fill-up form (#2886): the
//     fuel picker is seeded from the LAST-USED fuel rather than the
//     vehicle default, so the user logs the fuel they actually
//     pumped this tank.
//   * the per-fuel €/km comparison card on the consumption stats
//     page (#2887): the card self-hides unless the active vehicle is
//     `multiFuelCapable`.
// The vehicle form only OFFERS the toggle for E10 / E85 petrol-family
// vehicles (#2885) — the comparison is meaningless for a single-fuel
// diesel / LPG / CNG / EV. Defaults `false` so legacy profiles
// deserialize cleanly via freezed's `@Default`.
 bool get multiFuelCapable;// #4324 — grades the user declared manufacturer-approved (FuelGrade
// keys, e.g. a flex-fuel car filled with E10). Empty = derive from the
// fuel + multi-fuel flag, as before. JSONB field-add, sync-transparent.
 List<String> get approvedFuelGrades;// Engine parameters for the speed-density fuel-rate fallback
// (#812). Only populated when the VIN decoder or the user's
// manual onboarding entry provides them. The live fuel-rate derivation
// on a vehicle without these falls back to its generic 1.0 L /
// η_v 0.85 defaults — still better than the NO DATA blanks the
// Peugeot 107 class was producing before #810.
//
//   engineDisplacementCc: total swept volume in cubic
//     centimetres (e.g. 998 for a 1.0 L 1KR-FE). Null when
//     unknown — the math falls back to 1000 cc.
//   engineCylinders: used by future features (firing-event-
//     based fuel estimation, engine-stress indicators). No
//     default — null is honest.
//   volumetricEfficiency: 0.60–0.95 range. Default 0.85 is
//     reasonable for a typical NA petrol engine at cruise.
//     Adaptive calibration (#815) narrows this per vehicle
//     from tankful reconciliation — see [VeLearner].
//   volumetricEfficiencySamples: EWMA sample counter for η_v
//     (#815). 0 at first fill-up; bumps by 1 every time the
//     reconciliation pipeline accepts a pumped/integrated pair.
//     Used for debugging and UX — e.g. "calibrated from 3
//     tankfuls" — and as a future ramp for the EWMA alpha if
//     the fixed 0.3 blend ever needs to soften during early
//     samples.
 int? get engineDisplacementCc; int? get engineCylinders;// Rated engine power in kilowatts (kW) (Epic #3015). Pre-filled from
// the matched [ReferenceVehicle.powerKw] when the user picks a
// catalog row, but fully user-overridable from the edit-vehicle
// form's Combustion section. Canonical unit is kW; PS is derived for
// display via [powerKwToPs], never stored. Null when unknown — the
// power-aware features that consume it (Epic #3015 follow-up) fall
// back to a power-agnostic path. JSONB-stored field-add, so it is
// sync-transparent (no Supabase schema change).
 int? get enginePowerKw; double get volumetricEfficiency; int get volumetricEfficiencySamples;// #3887 (Epic #3886) — pump-anchored fuel gain: the multiplier every
// ESTIMATED fuel-rate branch (speed-density, MAF) carries so the
// recordings land on the pump's litres (`PumpGainLearner`). JSONB.
 double get pumpGain; int get pumpGainSamples; DateTime? get pumpGainUpdatedAt;// #3918 — per-fuel gains for a multi-fuel vehicle, keyed by the
// fill's `FuelType.apiValue`; the scalar above stays the fallback.
// `tankFuelKey`: the tank's dominant grade, stamped on every fill.
 Map<String, PumpGainEntry> get pumpGainByFuel; String? get tankFuelKey;// ADR 0029 — learned fuzzy rules per fuel; `Since` marks their reset.
 Map<String, FuzzyTripRules> get fuzzyTripRules; DateTime? get fuzzyTripRulesSince;// User-editable calibration overrides (#1397). Each is null until
// the user types a value into the "Advanced calibration" section
// of the edit-vehicle screen; non-null values take precedence over
// every other source in the resolution chain
//   manualOverride → vehicle.<field> → referenceVehicle.<field> → kDefault
// wired through `lib/features/obd2/data/obd2_service.dart`
// and `trip_recording_controller.dart`. The "Reset to detected"
// button in the calibration card simply nulls the matching field.
//
//   manualEngineDisplacementCcOverride: cubic centimetres, free-text
//     input. Stored as `double?` (not `int?`) so the user can enter
//     fractional values that the form parser turns into a clean
//     double; the OBD2 callers `.round().toInt()` it before
//     forwarding to the int-typed estimator.
//   manualVolumetricEfficiencyOverride: 0.50–1.00 — same physical
//     range the [VeLearner] enforces.
//   manualAfrOverride: stoichiometric AFR in kg/kg. ~14.7 for petrol,
//     ~14.5 for diesel; users with LPG conversions / E85 can override.
//   manualFuelDensityGPerLOverride: density in g/L at ~15 °C. Petrol
//     ~740, diesel ~832; for unusual blends the user can override.
 double? get manualEngineDisplacementCcOverride; double? get manualVolumetricEfficiencyOverride; double? get manualAfrOverride; double? get manualFuelDensityGPerLOverride;// Curb weight in kilograms (#812). Populated by the VIN decoder
// phase 2 onboarding flow (GVWR-minus-payload on the NHTSA side,
// or manufacturer spec sheets via a future secondary lookup).
// Null means "unknown" — consumers like the rolling-resistance
// estimator fall back to a 1500 kg reference, so the field being
// null is not fatal.
 int? get curbWeightKg;// OBD2 adapter pairing (#784). Persisted so the app can
// transparently reconnect on launch without prompting the user
// again. Both fields are nullable — unpaired vehicles carry
// null. The MAC is the stable key; the name is the label shown
// to the user ("vLinker FS").
 String? get obd2AdapterMac; String? get obd2AdapterName;// iOS CoreBluetooth peripheral UUID for the paired adapter (#2282
// concern 3). iOS does not expose a stable BLE MAC — every app sees
// a per-app CBPeripheral UUID instead, and CoreBluetooth state
// restoration (the iOS analogue of the Android foreground service)
// keys reconnection on that UUID, NOT on a MAC. We capture it at
// pairing time (it is the same `deviceId` flutter_blue_plus reports
// as `remoteId.str`, which on iOS IS the CBPeripheral UUID) so the
// later iOS auto-record path has the restoration key it needs. Null
// on Android profiles + on every profile paired before this field
// shipped — those deserialize cleanly via `@Default(null)`.
 String? get pairedAdapterUuidIos;// Vehicle Identification Number (#812 phase 2). Optional — the
// VIN decoder may pre-fill engine fields when present, and the
// value is persisted so a subsequent edit still shows what the
// user entered. No format validation at the model level — the
// UI rejects clearly-invalid input via the decoder, but users
// should be free to save a stub profile with a partial VIN.
 String? get vin;// Baseline calibration mode (#894). `rule` keeps the original
// winner-take-all classifier from #779; `fuzzy` re-weights each
// sample across all situations via [FuzzyClassifier]. Default
// stays on `rule` so existing profiles deserialize without a
// migration — users opt in from the vehicle edit screen.
@VehicleCalibrationModeJsonConverter() VehicleCalibrationMode get calibrationMode;// Hands-free auto-record configuration (#1004 phase 1). All
// fields default to "off" or to safe values so pre-#1004 Hive
// profiles deserialize cleanly via freezed's `@Default`. Phases
// 2-6 layer the background service, movement-detection,
// disconnect-save, badge counter and UI on top of these fields
// — phase 1 ships the data layer only.
//
//   autoRecord: master toggle. Off by default — every user must
//     opt in explicitly from the vehicle edit screen.
//   movementStartThresholdKmh: speed (OBD2 PID 0x0D OR phone
//     GPS, whichever fires first) above which auto-record fires
//     `startTrip()`. Default 5 km/h — low enough to catch
//     pulling out of a parking spot, high enough to ignore the
//     adapter waking up while the car is stationary.
//   disconnectSaveDelaySec: debounce window in seconds before a
//     BT disconnect triggers `stopAndSave`. Default 60 s — long
//     enough to absorb a tunnel or a parking-garage lift, short
//     enough that the user sees a saved trip when they walk
//     into the kitchen.
//   backgroundLocationConsent: separate from runtime location
//     permission — this is the user's stored answer to "may we
//     record GPS while the screen is off?" Without it, the
//     auto-flow runs BT-only and skips GPS-based trip metadata.
 bool get autoRecord; double get movementStartThresholdKmh; int get disconnectSaveDelaySec; bool get backgroundLocationConsent;// Reference catalog identification (#950 phase 4). Optional fields
// populated during onboarding (VIN decoder pre-fill or manual user
// entry) so the migrator and the OBD-II layer can resolve the
// vehicle to a [ReferenceVehicle]. All three default to null so
// pre-#950 profiles deserialize without losing data — the migrator
// fills them in on first launch.
//
//   make: marketing brand name, e.g. "Peugeot", "Renault".
//   model: model name as marketed in Europe, e.g. "208", "Clio".
//   year: model year (4-digit), used to disambiguate generations.
//   referenceVehicleId: slug of the matching catalog entry, e.g.
//     "peugeot-208-ii-2019-". Format is `<make>-<model>-<generation>`
//     lowercased with non-alphanumerics collapsed to dashes. The
//     consumer side (obd2_service) resolves the slug back to a
//     [ReferenceVehicle] via the catalog provider.
 String? get make; String? get model; int? get year; String? get referenceVehicleId;// Rolling per-vehicle driving aggregates (#1193 phase 1). All four
// fields are nullable; they remain null until the first trip
// aggregator pass writes them, and a null bucket entry inside the
// populated [TripLengthBreakdown] / [SpeedConsumptionHistogram]
// means the vehicle has trips overall but not yet enough in that
// specific bucket to clear the per-bucket min-sample threshold.
//
// The phase-1 PR ships these storage fields and the value-object
// schemas only — the aggregator service that fills them lives in
// `lib/features/vehicle/data/vehicle_aggregate_updater.dart`
// (#1193 phase 2), and the vehicle-profile UI section that reads
// them lives in the edit/view screens (#1193 phase 3).
//
//   tripLengthAggregates:    short / medium / long bucket stats.
//   speedConsumptionAggregates: per-speed-band L/100 km histogram.
//   aggregatesUpdatedAt:     wall-clock time of the last refresh.
//   aggregatesTripCount:     # trips folded into the current pass
//                            (used by the UI to gate the section
//                            below a min-trips threshold).
 TripLengthBreakdown? get tripLengthAggregates; SpeedConsumptionHistogram? get speedConsumptionAggregates; DateTime? get aggregatesUpdatedAt; int? get aggregatesTripCount;// Gear-inference per-vehicle calibration (#1263 phase 2). The
// pure-logic clusterer in [gear_inference.dart] needs the driven-
// wheel circumference to derive the engine-RPM / wheel-RPM ratio
// it clusters on; persisted centroids let the next trip seed
// k-means with the previous trip's converged values instead of
// cold-starting from this trip's percentiles.
//
//   tireCircumferenceMeters: circumference in metres of the driven
//     wheel — used by gear-inference (#1263). 1.95 m is the default
//     for a typical 195/65R15, the most common factory size on the
//     European compact-car class this app targets. Users can
//     override from the vehicle edit screen (phase 3) if their car
//     runs a different tyre.
//   gearCentroids: persisted cluster centroids from the most
//     recent trip (sorted ascending). Null when no trip has run
//     yet — the clusterer cold-starts in that case. Phase 3 wires
//     the centroid-write side of this field; this phase ships the
//     storage so the read path is ready when it lands.
 double get tireCircumferenceMeters; List<double>? get gearCentroids;// VIN-driven auto-population fields (#1399). Stored separately from
// the user-entered fields above so the UI can:
//   1. Render a "(detected)" badge next to any user field whose
//      value matches the corresponding `detectedX` field.
//   2. Decide whether to auto-fill empty user fields on adapter
//      pair (yes when user field is null and detected is non-null).
//   3. Surface a "differs from detected — apply?" snackbar when
//      the user has manually entered a value that contradicts the
//      decoded one (no silent overwrite).
//
// `lastReadVin` / `lastVinReadAt` capture the timestamp of the
// most recent Mode 09 PID 02 read; the rest are the decoded fields
// from the offline WMI table + (optional) NHTSA vPIC response.
 String? get lastReadVin; DateTime? get lastVinReadAt; String? get detectedMake; String? get detectedModel; int? get detectedYear; int? get detectedEngineDisplacementCc; String? get detectedFuelType;/// Per-vehicle GPS driving-style calibration matrix (#2079 / Epic
/// #2055). Null on legacy profiles + on profiles created before
/// the first GPS-only trajet; the trip-recorder seeds it lazily
/// via [GpsCalibrationMatrix.coldStart] on first use. The
/// reconciler (#2081) refines it after every fill-up. The
/// estimator (#2080) reads it to impute `fuelLitersConsumed` +
/// `avgLPer100Km` on `gpsOnly` and `hybrid` trips.
///
/// Independent of the existing OBD2 calibration
/// ([volumetricEfficiency] et al.) — OBD2 trips with full
/// coverage continue to use the OBD2 path; the GPS matrix is
/// only consulted when the trajet's `obd2CoverageRatio < 0.95`.
 GpsCalibrationMatrix? get gpsCalibration;/// When this profile was last created/edited on a device, in UTC
/// (#3122). The last-write-wins sync merge compares it against the
/// server row's `updated_at` to decide which side's copy of a
/// both-sides id wins. Stamped by the `VehicleProfileList` mutation
/// paths (and the calibration writers); `null` for profiles last
/// written before LWW shipped — the merge then skips the record (no
/// propagation, no clobbering) until its next edit stamps it.
/// Travels inside the JSONB `data` blob: a sync-transparent
/// field-add, no Supabase schema change.
 DateTime? get updatedAt;
/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VehicleProfileCopyWith<VehicleProfile> get copyWith => _$VehicleProfileCopyWithImpl<VehicleProfile>(this as VehicleProfile, _$identity);

  /// Serializes this VehicleProfile to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VehicleProfile&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.type, type) || other.type == type)&&(identical(other.batteryKwh, batteryKwh) || other.batteryKwh == batteryKwh)&&(identical(other.maxChargingKw, maxChargingKw) || other.maxChargingKw == maxChargingKw)&&const DeepCollectionEquality().equals(other.supportedConnectors, supportedConnectors)&&(identical(other.chargingPreferences, chargingPreferences) || other.chargingPreferences == chargingPreferences)&&(identical(other.tankCapacityL, tankCapacityL) || other.tankCapacityL == tankCapacityL)&&(identical(other.preferredFuelType, preferredFuelType) || other.preferredFuelType == preferredFuelType)&&(identical(other.multiFuelCapable, multiFuelCapable) || other.multiFuelCapable == multiFuelCapable)&&const DeepCollectionEquality().equals(other.approvedFuelGrades, approvedFuelGrades)&&(identical(other.engineDisplacementCc, engineDisplacementCc) || other.engineDisplacementCc == engineDisplacementCc)&&(identical(other.engineCylinders, engineCylinders) || other.engineCylinders == engineCylinders)&&(identical(other.enginePowerKw, enginePowerKw) || other.enginePowerKw == enginePowerKw)&&(identical(other.volumetricEfficiency, volumetricEfficiency) || other.volumetricEfficiency == volumetricEfficiency)&&(identical(other.volumetricEfficiencySamples, volumetricEfficiencySamples) || other.volumetricEfficiencySamples == volumetricEfficiencySamples)&&(identical(other.pumpGain, pumpGain) || other.pumpGain == pumpGain)&&(identical(other.pumpGainSamples, pumpGainSamples) || other.pumpGainSamples == pumpGainSamples)&&(identical(other.pumpGainUpdatedAt, pumpGainUpdatedAt) || other.pumpGainUpdatedAt == pumpGainUpdatedAt)&&const DeepCollectionEquality().equals(other.pumpGainByFuel, pumpGainByFuel)&&(identical(other.tankFuelKey, tankFuelKey) || other.tankFuelKey == tankFuelKey)&&const DeepCollectionEquality().equals(other.fuzzyTripRules, fuzzyTripRules)&&(identical(other.fuzzyTripRulesSince, fuzzyTripRulesSince) || other.fuzzyTripRulesSince == fuzzyTripRulesSince)&&(identical(other.manualEngineDisplacementCcOverride, manualEngineDisplacementCcOverride) || other.manualEngineDisplacementCcOverride == manualEngineDisplacementCcOverride)&&(identical(other.manualVolumetricEfficiencyOverride, manualVolumetricEfficiencyOverride) || other.manualVolumetricEfficiencyOverride == manualVolumetricEfficiencyOverride)&&(identical(other.manualAfrOverride, manualAfrOverride) || other.manualAfrOverride == manualAfrOverride)&&(identical(other.manualFuelDensityGPerLOverride, manualFuelDensityGPerLOverride) || other.manualFuelDensityGPerLOverride == manualFuelDensityGPerLOverride)&&(identical(other.curbWeightKg, curbWeightKg) || other.curbWeightKg == curbWeightKg)&&(identical(other.obd2AdapterMac, obd2AdapterMac) || other.obd2AdapterMac == obd2AdapterMac)&&(identical(other.obd2AdapterName, obd2AdapterName) || other.obd2AdapterName == obd2AdapterName)&&(identical(other.pairedAdapterUuidIos, pairedAdapterUuidIos) || other.pairedAdapterUuidIos == pairedAdapterUuidIos)&&(identical(other.vin, vin) || other.vin == vin)&&(identical(other.calibrationMode, calibrationMode) || other.calibrationMode == calibrationMode)&&(identical(other.autoRecord, autoRecord) || other.autoRecord == autoRecord)&&(identical(other.movementStartThresholdKmh, movementStartThresholdKmh) || other.movementStartThresholdKmh == movementStartThresholdKmh)&&(identical(other.disconnectSaveDelaySec, disconnectSaveDelaySec) || other.disconnectSaveDelaySec == disconnectSaveDelaySec)&&(identical(other.backgroundLocationConsent, backgroundLocationConsent) || other.backgroundLocationConsent == backgroundLocationConsent)&&(identical(other.make, make) || other.make == make)&&(identical(other.model, model) || other.model == model)&&(identical(other.year, year) || other.year == year)&&(identical(other.referenceVehicleId, referenceVehicleId) || other.referenceVehicleId == referenceVehicleId)&&(identical(other.tripLengthAggregates, tripLengthAggregates) || other.tripLengthAggregates == tripLengthAggregates)&&(identical(other.speedConsumptionAggregates, speedConsumptionAggregates) || other.speedConsumptionAggregates == speedConsumptionAggregates)&&(identical(other.aggregatesUpdatedAt, aggregatesUpdatedAt) || other.aggregatesUpdatedAt == aggregatesUpdatedAt)&&(identical(other.aggregatesTripCount, aggregatesTripCount) || other.aggregatesTripCount == aggregatesTripCount)&&(identical(other.tireCircumferenceMeters, tireCircumferenceMeters) || other.tireCircumferenceMeters == tireCircumferenceMeters)&&const DeepCollectionEquality().equals(other.gearCentroids, gearCentroids)&&(identical(other.lastReadVin, lastReadVin) || other.lastReadVin == lastReadVin)&&(identical(other.lastVinReadAt, lastVinReadAt) || other.lastVinReadAt == lastVinReadAt)&&(identical(other.detectedMake, detectedMake) || other.detectedMake == detectedMake)&&(identical(other.detectedModel, detectedModel) || other.detectedModel == detectedModel)&&(identical(other.detectedYear, detectedYear) || other.detectedYear == detectedYear)&&(identical(other.detectedEngineDisplacementCc, detectedEngineDisplacementCc) || other.detectedEngineDisplacementCc == detectedEngineDisplacementCc)&&(identical(other.detectedFuelType, detectedFuelType) || other.detectedFuelType == detectedFuelType)&&(identical(other.gpsCalibration, gpsCalibration) || other.gpsCalibration == gpsCalibration)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,name,type,batteryKwh,maxChargingKw,const DeepCollectionEquality().hash(supportedConnectors),chargingPreferences,tankCapacityL,preferredFuelType,multiFuelCapable,const DeepCollectionEquality().hash(approvedFuelGrades),engineDisplacementCc,engineCylinders,enginePowerKw,volumetricEfficiency,volumetricEfficiencySamples,pumpGain,pumpGainSamples,pumpGainUpdatedAt,const DeepCollectionEquality().hash(pumpGainByFuel),tankFuelKey,const DeepCollectionEquality().hash(fuzzyTripRules),fuzzyTripRulesSince,manualEngineDisplacementCcOverride,manualVolumetricEfficiencyOverride,manualAfrOverride,manualFuelDensityGPerLOverride,curbWeightKg,obd2AdapterMac,obd2AdapterName,pairedAdapterUuidIos,vin,calibrationMode,autoRecord,movementStartThresholdKmh,disconnectSaveDelaySec,backgroundLocationConsent,make,model,year,referenceVehicleId,tripLengthAggregates,speedConsumptionAggregates,aggregatesUpdatedAt,aggregatesTripCount,tireCircumferenceMeters,const DeepCollectionEquality().hash(gearCentroids),lastReadVin,lastVinReadAt,detectedMake,detectedModel,detectedYear,detectedEngineDisplacementCc,detectedFuelType,gpsCalibration,updatedAt]);

@override
String toString() {
  return 'VehicleProfile(id: $id, name: $name, type: $type, batteryKwh: $batteryKwh, maxChargingKw: $maxChargingKw, supportedConnectors: $supportedConnectors, chargingPreferences: $chargingPreferences, tankCapacityL: $tankCapacityL, preferredFuelType: $preferredFuelType, multiFuelCapable: $multiFuelCapable, approvedFuelGrades: $approvedFuelGrades, engineDisplacementCc: $engineDisplacementCc, engineCylinders: $engineCylinders, enginePowerKw: $enginePowerKw, volumetricEfficiency: $volumetricEfficiency, volumetricEfficiencySamples: $volumetricEfficiencySamples, pumpGain: $pumpGain, pumpGainSamples: $pumpGainSamples, pumpGainUpdatedAt: $pumpGainUpdatedAt, pumpGainByFuel: $pumpGainByFuel, tankFuelKey: $tankFuelKey, fuzzyTripRules: $fuzzyTripRules, fuzzyTripRulesSince: $fuzzyTripRulesSince, manualEngineDisplacementCcOverride: $manualEngineDisplacementCcOverride, manualVolumetricEfficiencyOverride: $manualVolumetricEfficiencyOverride, manualAfrOverride: $manualAfrOverride, manualFuelDensityGPerLOverride: $manualFuelDensityGPerLOverride, curbWeightKg: $curbWeightKg, obd2AdapterMac: $obd2AdapterMac, obd2AdapterName: $obd2AdapterName, pairedAdapterUuidIos: $pairedAdapterUuidIos, vin: $vin, calibrationMode: $calibrationMode, autoRecord: $autoRecord, movementStartThresholdKmh: $movementStartThresholdKmh, disconnectSaveDelaySec: $disconnectSaveDelaySec, backgroundLocationConsent: $backgroundLocationConsent, make: $make, model: $model, year: $year, referenceVehicleId: $referenceVehicleId, tripLengthAggregates: $tripLengthAggregates, speedConsumptionAggregates: $speedConsumptionAggregates, aggregatesUpdatedAt: $aggregatesUpdatedAt, aggregatesTripCount: $aggregatesTripCount, tireCircumferenceMeters: $tireCircumferenceMeters, gearCentroids: $gearCentroids, lastReadVin: $lastReadVin, lastVinReadAt: $lastVinReadAt, detectedMake: $detectedMake, detectedModel: $detectedModel, detectedYear: $detectedYear, detectedEngineDisplacementCc: $detectedEngineDisplacementCc, detectedFuelType: $detectedFuelType, gpsCalibration: $gpsCalibration, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class $VehicleProfileCopyWith<$Res>  {
  factory $VehicleProfileCopyWith(VehicleProfile value, $Res Function(VehicleProfile) _then) = _$VehicleProfileCopyWithImpl;
@useResult
$Res call({
 String id, String name,@VehicleTypeJsonConverter() VehicleType type, double? batteryKwh, double? maxChargingKw,@ConnectorTypeSetConverter() Set<ConnectorType> supportedConnectors,@ChargingPreferencesJsonConverter() ChargingPreferences chargingPreferences, double? tankCapacityL, String? preferredFuelType, bool multiFuelCapable, List<String> approvedFuelGrades, int? engineDisplacementCc, int? engineCylinders, int? enginePowerKw, double volumetricEfficiency, int volumetricEfficiencySamples, double pumpGain, int pumpGainSamples, DateTime? pumpGainUpdatedAt, Map<String, PumpGainEntry> pumpGainByFuel, String? tankFuelKey, Map<String, FuzzyTripRules> fuzzyTripRules, DateTime? fuzzyTripRulesSince, double? manualEngineDisplacementCcOverride, double? manualVolumetricEfficiencyOverride, double? manualAfrOverride, double? manualFuelDensityGPerLOverride, int? curbWeightKg, String? obd2AdapterMac, String? obd2AdapterName, String? pairedAdapterUuidIos, String? vin,@VehicleCalibrationModeJsonConverter() VehicleCalibrationMode calibrationMode, bool autoRecord, double movementStartThresholdKmh, int disconnectSaveDelaySec, bool backgroundLocationConsent, String? make, String? model, int? year, String? referenceVehicleId, TripLengthBreakdown? tripLengthAggregates, SpeedConsumptionHistogram? speedConsumptionAggregates, DateTime? aggregatesUpdatedAt, int? aggregatesTripCount, double tireCircumferenceMeters, List<double>? gearCentroids, String? lastReadVin, DateTime? lastVinReadAt, String? detectedMake, String? detectedModel, int? detectedYear, int? detectedEngineDisplacementCc, String? detectedFuelType, GpsCalibrationMatrix? gpsCalibration, DateTime? updatedAt
});


$ChargingPreferencesCopyWith<$Res> get chargingPreferences;$TripLengthBreakdownCopyWith<$Res>? get tripLengthAggregates;$SpeedConsumptionHistogramCopyWith<$Res>? get speedConsumptionAggregates;$GpsCalibrationMatrixCopyWith<$Res>? get gpsCalibration;

}
/// @nodoc
class _$VehicleProfileCopyWithImpl<$Res>
    implements $VehicleProfileCopyWith<$Res> {
  _$VehicleProfileCopyWithImpl(this._self, this._then);

  final VehicleProfile _self;
  final $Res Function(VehicleProfile) _then;

/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? type = null,Object? batteryKwh = freezed,Object? maxChargingKw = freezed,Object? supportedConnectors = null,Object? chargingPreferences = null,Object? tankCapacityL = freezed,Object? preferredFuelType = freezed,Object? multiFuelCapable = null,Object? approvedFuelGrades = null,Object? engineDisplacementCc = freezed,Object? engineCylinders = freezed,Object? enginePowerKw = freezed,Object? volumetricEfficiency = null,Object? volumetricEfficiencySamples = null,Object? pumpGain = null,Object? pumpGainSamples = null,Object? pumpGainUpdatedAt = freezed,Object? pumpGainByFuel = null,Object? tankFuelKey = freezed,Object? fuzzyTripRules = null,Object? fuzzyTripRulesSince = freezed,Object? manualEngineDisplacementCcOverride = freezed,Object? manualVolumetricEfficiencyOverride = freezed,Object? manualAfrOverride = freezed,Object? manualFuelDensityGPerLOverride = freezed,Object? curbWeightKg = freezed,Object? obd2AdapterMac = freezed,Object? obd2AdapterName = freezed,Object? pairedAdapterUuidIos = freezed,Object? vin = freezed,Object? calibrationMode = null,Object? autoRecord = null,Object? movementStartThresholdKmh = null,Object? disconnectSaveDelaySec = null,Object? backgroundLocationConsent = null,Object? make = freezed,Object? model = freezed,Object? year = freezed,Object? referenceVehicleId = freezed,Object? tripLengthAggregates = freezed,Object? speedConsumptionAggregates = freezed,Object? aggregatesUpdatedAt = freezed,Object? aggregatesTripCount = freezed,Object? tireCircumferenceMeters = null,Object? gearCentroids = freezed,Object? lastReadVin = freezed,Object? lastVinReadAt = freezed,Object? detectedMake = freezed,Object? detectedModel = freezed,Object? detectedYear = freezed,Object? detectedEngineDisplacementCc = freezed,Object? detectedFuelType = freezed,Object? gpsCalibration = freezed,Object? updatedAt = freezed,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as VehicleType,batteryKwh: freezed == batteryKwh ? _self.batteryKwh : batteryKwh // ignore: cast_nullable_to_non_nullable
as double?,maxChargingKw: freezed == maxChargingKw ? _self.maxChargingKw : maxChargingKw // ignore: cast_nullable_to_non_nullable
as double?,supportedConnectors: null == supportedConnectors ? _self.supportedConnectors : supportedConnectors // ignore: cast_nullable_to_non_nullable
as Set<ConnectorType>,chargingPreferences: null == chargingPreferences ? _self.chargingPreferences : chargingPreferences // ignore: cast_nullable_to_non_nullable
as ChargingPreferences,tankCapacityL: freezed == tankCapacityL ? _self.tankCapacityL : tankCapacityL // ignore: cast_nullable_to_non_nullable
as double?,preferredFuelType: freezed == preferredFuelType ? _self.preferredFuelType : preferredFuelType // ignore: cast_nullable_to_non_nullable
as String?,multiFuelCapable: null == multiFuelCapable ? _self.multiFuelCapable : multiFuelCapable // ignore: cast_nullable_to_non_nullable
as bool,approvedFuelGrades: null == approvedFuelGrades ? _self.approvedFuelGrades : approvedFuelGrades // ignore: cast_nullable_to_non_nullable
as List<String>,engineDisplacementCc: freezed == engineDisplacementCc ? _self.engineDisplacementCc : engineDisplacementCc // ignore: cast_nullable_to_non_nullable
as int?,engineCylinders: freezed == engineCylinders ? _self.engineCylinders : engineCylinders // ignore: cast_nullable_to_non_nullable
as int?,enginePowerKw: freezed == enginePowerKw ? _self.enginePowerKw : enginePowerKw // ignore: cast_nullable_to_non_nullable
as int?,volumetricEfficiency: null == volumetricEfficiency ? _self.volumetricEfficiency : volumetricEfficiency // ignore: cast_nullable_to_non_nullable
as double,volumetricEfficiencySamples: null == volumetricEfficiencySamples ? _self.volumetricEfficiencySamples : volumetricEfficiencySamples // ignore: cast_nullable_to_non_nullable
as int,pumpGain: null == pumpGain ? _self.pumpGain : pumpGain // ignore: cast_nullable_to_non_nullable
as double,pumpGainSamples: null == pumpGainSamples ? _self.pumpGainSamples : pumpGainSamples // ignore: cast_nullable_to_non_nullable
as int,pumpGainUpdatedAt: freezed == pumpGainUpdatedAt ? _self.pumpGainUpdatedAt : pumpGainUpdatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,pumpGainByFuel: null == pumpGainByFuel ? _self.pumpGainByFuel : pumpGainByFuel // ignore: cast_nullable_to_non_nullable
as Map<String, PumpGainEntry>,tankFuelKey: freezed == tankFuelKey ? _self.tankFuelKey : tankFuelKey // ignore: cast_nullable_to_non_nullable
as String?,fuzzyTripRules: null == fuzzyTripRules ? _self.fuzzyTripRules : fuzzyTripRules // ignore: cast_nullable_to_non_nullable
as Map<String, FuzzyTripRules>,fuzzyTripRulesSince: freezed == fuzzyTripRulesSince ? _self.fuzzyTripRulesSince : fuzzyTripRulesSince // ignore: cast_nullable_to_non_nullable
as DateTime?,manualEngineDisplacementCcOverride: freezed == manualEngineDisplacementCcOverride ? _self.manualEngineDisplacementCcOverride : manualEngineDisplacementCcOverride // ignore: cast_nullable_to_non_nullable
as double?,manualVolumetricEfficiencyOverride: freezed == manualVolumetricEfficiencyOverride ? _self.manualVolumetricEfficiencyOverride : manualVolumetricEfficiencyOverride // ignore: cast_nullable_to_non_nullable
as double?,manualAfrOverride: freezed == manualAfrOverride ? _self.manualAfrOverride : manualAfrOverride // ignore: cast_nullable_to_non_nullable
as double?,manualFuelDensityGPerLOverride: freezed == manualFuelDensityGPerLOverride ? _self.manualFuelDensityGPerLOverride : manualFuelDensityGPerLOverride // ignore: cast_nullable_to_non_nullable
as double?,curbWeightKg: freezed == curbWeightKg ? _self.curbWeightKg : curbWeightKg // ignore: cast_nullable_to_non_nullable
as int?,obd2AdapterMac: freezed == obd2AdapterMac ? _self.obd2AdapterMac : obd2AdapterMac // ignore: cast_nullable_to_non_nullable
as String?,obd2AdapterName: freezed == obd2AdapterName ? _self.obd2AdapterName : obd2AdapterName // ignore: cast_nullable_to_non_nullable
as String?,pairedAdapterUuidIos: freezed == pairedAdapterUuidIos ? _self.pairedAdapterUuidIos : pairedAdapterUuidIos // ignore: cast_nullable_to_non_nullable
as String?,vin: freezed == vin ? _self.vin : vin // ignore: cast_nullable_to_non_nullable
as String?,calibrationMode: null == calibrationMode ? _self.calibrationMode : calibrationMode // ignore: cast_nullable_to_non_nullable
as VehicleCalibrationMode,autoRecord: null == autoRecord ? _self.autoRecord : autoRecord // ignore: cast_nullable_to_non_nullable
as bool,movementStartThresholdKmh: null == movementStartThresholdKmh ? _self.movementStartThresholdKmh : movementStartThresholdKmh // ignore: cast_nullable_to_non_nullable
as double,disconnectSaveDelaySec: null == disconnectSaveDelaySec ? _self.disconnectSaveDelaySec : disconnectSaveDelaySec // ignore: cast_nullable_to_non_nullable
as int,backgroundLocationConsent: null == backgroundLocationConsent ? _self.backgroundLocationConsent : backgroundLocationConsent // ignore: cast_nullable_to_non_nullable
as bool,make: freezed == make ? _self.make : make // ignore: cast_nullable_to_non_nullable
as String?,model: freezed == model ? _self.model : model // ignore: cast_nullable_to_non_nullable
as String?,year: freezed == year ? _self.year : year // ignore: cast_nullable_to_non_nullable
as int?,referenceVehicleId: freezed == referenceVehicleId ? _self.referenceVehicleId : referenceVehicleId // ignore: cast_nullable_to_non_nullable
as String?,tripLengthAggregates: freezed == tripLengthAggregates ? _self.tripLengthAggregates : tripLengthAggregates // ignore: cast_nullable_to_non_nullable
as TripLengthBreakdown?,speedConsumptionAggregates: freezed == speedConsumptionAggregates ? _self.speedConsumptionAggregates : speedConsumptionAggregates // ignore: cast_nullable_to_non_nullable
as SpeedConsumptionHistogram?,aggregatesUpdatedAt: freezed == aggregatesUpdatedAt ? _self.aggregatesUpdatedAt : aggregatesUpdatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,aggregatesTripCount: freezed == aggregatesTripCount ? _self.aggregatesTripCount : aggregatesTripCount // ignore: cast_nullable_to_non_nullable
as int?,tireCircumferenceMeters: null == tireCircumferenceMeters ? _self.tireCircumferenceMeters : tireCircumferenceMeters // ignore: cast_nullable_to_non_nullable
as double,gearCentroids: freezed == gearCentroids ? _self.gearCentroids : gearCentroids // ignore: cast_nullable_to_non_nullable
as List<double>?,lastReadVin: freezed == lastReadVin ? _self.lastReadVin : lastReadVin // ignore: cast_nullable_to_non_nullable
as String?,lastVinReadAt: freezed == lastVinReadAt ? _self.lastVinReadAt : lastVinReadAt // ignore: cast_nullable_to_non_nullable
as DateTime?,detectedMake: freezed == detectedMake ? _self.detectedMake : detectedMake // ignore: cast_nullable_to_non_nullable
as String?,detectedModel: freezed == detectedModel ? _self.detectedModel : detectedModel // ignore: cast_nullable_to_non_nullable
as String?,detectedYear: freezed == detectedYear ? _self.detectedYear : detectedYear // ignore: cast_nullable_to_non_nullable
as int?,detectedEngineDisplacementCc: freezed == detectedEngineDisplacementCc ? _self.detectedEngineDisplacementCc : detectedEngineDisplacementCc // ignore: cast_nullable_to_non_nullable
as int?,detectedFuelType: freezed == detectedFuelType ? _self.detectedFuelType : detectedFuelType // ignore: cast_nullable_to_non_nullable
as String?,gpsCalibration: freezed == gpsCalibration ? _self.gpsCalibration : gpsCalibration // ignore: cast_nullable_to_non_nullable
as GpsCalibrationMatrix?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}
/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ChargingPreferencesCopyWith<$Res> get chargingPreferences {
  
  return $ChargingPreferencesCopyWith<$Res>(_self.chargingPreferences, (value) {
    return _then(_self.copyWith(chargingPreferences: value));
  });
}/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TripLengthBreakdownCopyWith<$Res>? get tripLengthAggregates {
    if (_self.tripLengthAggregates == null) {
    return null;
  }

  return $TripLengthBreakdownCopyWith<$Res>(_self.tripLengthAggregates!, (value) {
    return _then(_self.copyWith(tripLengthAggregates: value));
  });
}/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SpeedConsumptionHistogramCopyWith<$Res>? get speedConsumptionAggregates {
    if (_self.speedConsumptionAggregates == null) {
    return null;
  }

  return $SpeedConsumptionHistogramCopyWith<$Res>(_self.speedConsumptionAggregates!, (value) {
    return _then(_self.copyWith(speedConsumptionAggregates: value));
  });
}/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$GpsCalibrationMatrixCopyWith<$Res>? get gpsCalibration {
    if (_self.gpsCalibration == null) {
    return null;
  }

  return $GpsCalibrationMatrixCopyWith<$Res>(_self.gpsCalibration!, (value) {
    return _then(_self.copyWith(gpsCalibration: value));
  });
}
}


/// Adds pattern-matching-related methods to [VehicleProfile].
extension VehicleProfilePatterns on VehicleProfile {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _VehicleProfile value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _VehicleProfile() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _VehicleProfile value)  $default,){
final _that = this;
switch (_that) {
case _VehicleProfile():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _VehicleProfile value)?  $default,){
final _that = this;
switch (_that) {
case _VehicleProfile() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name, @VehicleTypeJsonConverter()  VehicleType type,  double? batteryKwh,  double? maxChargingKw, @ConnectorTypeSetConverter()  Set<ConnectorType> supportedConnectors, @ChargingPreferencesJsonConverter()  ChargingPreferences chargingPreferences,  double? tankCapacityL,  String? preferredFuelType,  bool multiFuelCapable,  List<String> approvedFuelGrades,  int? engineDisplacementCc,  int? engineCylinders,  int? enginePowerKw,  double volumetricEfficiency,  int volumetricEfficiencySamples,  double pumpGain,  int pumpGainSamples,  DateTime? pumpGainUpdatedAt,  Map<String, PumpGainEntry> pumpGainByFuel,  String? tankFuelKey,  Map<String, FuzzyTripRules> fuzzyTripRules,  DateTime? fuzzyTripRulesSince,  double? manualEngineDisplacementCcOverride,  double? manualVolumetricEfficiencyOverride,  double? manualAfrOverride,  double? manualFuelDensityGPerLOverride,  int? curbWeightKg,  String? obd2AdapterMac,  String? obd2AdapterName,  String? pairedAdapterUuidIos,  String? vin, @VehicleCalibrationModeJsonConverter()  VehicleCalibrationMode calibrationMode,  bool autoRecord,  double movementStartThresholdKmh,  int disconnectSaveDelaySec,  bool backgroundLocationConsent,  String? make,  String? model,  int? year,  String? referenceVehicleId,  TripLengthBreakdown? tripLengthAggregates,  SpeedConsumptionHistogram? speedConsumptionAggregates,  DateTime? aggregatesUpdatedAt,  int? aggregatesTripCount,  double tireCircumferenceMeters,  List<double>? gearCentroids,  String? lastReadVin,  DateTime? lastVinReadAt,  String? detectedMake,  String? detectedModel,  int? detectedYear,  int? detectedEngineDisplacementCc,  String? detectedFuelType,  GpsCalibrationMatrix? gpsCalibration,  DateTime? updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _VehicleProfile() when $default != null:
return $default(_that.id,_that.name,_that.type,_that.batteryKwh,_that.maxChargingKw,_that.supportedConnectors,_that.chargingPreferences,_that.tankCapacityL,_that.preferredFuelType,_that.multiFuelCapable,_that.approvedFuelGrades,_that.engineDisplacementCc,_that.engineCylinders,_that.enginePowerKw,_that.volumetricEfficiency,_that.volumetricEfficiencySamples,_that.pumpGain,_that.pumpGainSamples,_that.pumpGainUpdatedAt,_that.pumpGainByFuel,_that.tankFuelKey,_that.fuzzyTripRules,_that.fuzzyTripRulesSince,_that.manualEngineDisplacementCcOverride,_that.manualVolumetricEfficiencyOverride,_that.manualAfrOverride,_that.manualFuelDensityGPerLOverride,_that.curbWeightKg,_that.obd2AdapterMac,_that.obd2AdapterName,_that.pairedAdapterUuidIos,_that.vin,_that.calibrationMode,_that.autoRecord,_that.movementStartThresholdKmh,_that.disconnectSaveDelaySec,_that.backgroundLocationConsent,_that.make,_that.model,_that.year,_that.referenceVehicleId,_that.tripLengthAggregates,_that.speedConsumptionAggregates,_that.aggregatesUpdatedAt,_that.aggregatesTripCount,_that.tireCircumferenceMeters,_that.gearCentroids,_that.lastReadVin,_that.lastVinReadAt,_that.detectedMake,_that.detectedModel,_that.detectedYear,_that.detectedEngineDisplacementCc,_that.detectedFuelType,_that.gpsCalibration,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name, @VehicleTypeJsonConverter()  VehicleType type,  double? batteryKwh,  double? maxChargingKw, @ConnectorTypeSetConverter()  Set<ConnectorType> supportedConnectors, @ChargingPreferencesJsonConverter()  ChargingPreferences chargingPreferences,  double? tankCapacityL,  String? preferredFuelType,  bool multiFuelCapable,  List<String> approvedFuelGrades,  int? engineDisplacementCc,  int? engineCylinders,  int? enginePowerKw,  double volumetricEfficiency,  int volumetricEfficiencySamples,  double pumpGain,  int pumpGainSamples,  DateTime? pumpGainUpdatedAt,  Map<String, PumpGainEntry> pumpGainByFuel,  String? tankFuelKey,  Map<String, FuzzyTripRules> fuzzyTripRules,  DateTime? fuzzyTripRulesSince,  double? manualEngineDisplacementCcOverride,  double? manualVolumetricEfficiencyOverride,  double? manualAfrOverride,  double? manualFuelDensityGPerLOverride,  int? curbWeightKg,  String? obd2AdapterMac,  String? obd2AdapterName,  String? pairedAdapterUuidIos,  String? vin, @VehicleCalibrationModeJsonConverter()  VehicleCalibrationMode calibrationMode,  bool autoRecord,  double movementStartThresholdKmh,  int disconnectSaveDelaySec,  bool backgroundLocationConsent,  String? make,  String? model,  int? year,  String? referenceVehicleId,  TripLengthBreakdown? tripLengthAggregates,  SpeedConsumptionHistogram? speedConsumptionAggregates,  DateTime? aggregatesUpdatedAt,  int? aggregatesTripCount,  double tireCircumferenceMeters,  List<double>? gearCentroids,  String? lastReadVin,  DateTime? lastVinReadAt,  String? detectedMake,  String? detectedModel,  int? detectedYear,  int? detectedEngineDisplacementCc,  String? detectedFuelType,  GpsCalibrationMatrix? gpsCalibration,  DateTime? updatedAt)  $default,) {final _that = this;
switch (_that) {
case _VehicleProfile():
return $default(_that.id,_that.name,_that.type,_that.batteryKwh,_that.maxChargingKw,_that.supportedConnectors,_that.chargingPreferences,_that.tankCapacityL,_that.preferredFuelType,_that.multiFuelCapable,_that.approvedFuelGrades,_that.engineDisplacementCc,_that.engineCylinders,_that.enginePowerKw,_that.volumetricEfficiency,_that.volumetricEfficiencySamples,_that.pumpGain,_that.pumpGainSamples,_that.pumpGainUpdatedAt,_that.pumpGainByFuel,_that.tankFuelKey,_that.fuzzyTripRules,_that.fuzzyTripRulesSince,_that.manualEngineDisplacementCcOverride,_that.manualVolumetricEfficiencyOverride,_that.manualAfrOverride,_that.manualFuelDensityGPerLOverride,_that.curbWeightKg,_that.obd2AdapterMac,_that.obd2AdapterName,_that.pairedAdapterUuidIos,_that.vin,_that.calibrationMode,_that.autoRecord,_that.movementStartThresholdKmh,_that.disconnectSaveDelaySec,_that.backgroundLocationConsent,_that.make,_that.model,_that.year,_that.referenceVehicleId,_that.tripLengthAggregates,_that.speedConsumptionAggregates,_that.aggregatesUpdatedAt,_that.aggregatesTripCount,_that.tireCircumferenceMeters,_that.gearCentroids,_that.lastReadVin,_that.lastVinReadAt,_that.detectedMake,_that.detectedModel,_that.detectedYear,_that.detectedEngineDisplacementCc,_that.detectedFuelType,_that.gpsCalibration,_that.updatedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name, @VehicleTypeJsonConverter()  VehicleType type,  double? batteryKwh,  double? maxChargingKw, @ConnectorTypeSetConverter()  Set<ConnectorType> supportedConnectors, @ChargingPreferencesJsonConverter()  ChargingPreferences chargingPreferences,  double? tankCapacityL,  String? preferredFuelType,  bool multiFuelCapable,  List<String> approvedFuelGrades,  int? engineDisplacementCc,  int? engineCylinders,  int? enginePowerKw,  double volumetricEfficiency,  int volumetricEfficiencySamples,  double pumpGain,  int pumpGainSamples,  DateTime? pumpGainUpdatedAt,  Map<String, PumpGainEntry> pumpGainByFuel,  String? tankFuelKey,  Map<String, FuzzyTripRules> fuzzyTripRules,  DateTime? fuzzyTripRulesSince,  double? manualEngineDisplacementCcOverride,  double? manualVolumetricEfficiencyOverride,  double? manualAfrOverride,  double? manualFuelDensityGPerLOverride,  int? curbWeightKg,  String? obd2AdapterMac,  String? obd2AdapterName,  String? pairedAdapterUuidIos,  String? vin, @VehicleCalibrationModeJsonConverter()  VehicleCalibrationMode calibrationMode,  bool autoRecord,  double movementStartThresholdKmh,  int disconnectSaveDelaySec,  bool backgroundLocationConsent,  String? make,  String? model,  int? year,  String? referenceVehicleId,  TripLengthBreakdown? tripLengthAggregates,  SpeedConsumptionHistogram? speedConsumptionAggregates,  DateTime? aggregatesUpdatedAt,  int? aggregatesTripCount,  double tireCircumferenceMeters,  List<double>? gearCentroids,  String? lastReadVin,  DateTime? lastVinReadAt,  String? detectedMake,  String? detectedModel,  int? detectedYear,  int? detectedEngineDisplacementCc,  String? detectedFuelType,  GpsCalibrationMatrix? gpsCalibration,  DateTime? updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _VehicleProfile() when $default != null:
return $default(_that.id,_that.name,_that.type,_that.batteryKwh,_that.maxChargingKw,_that.supportedConnectors,_that.chargingPreferences,_that.tankCapacityL,_that.preferredFuelType,_that.multiFuelCapable,_that.approvedFuelGrades,_that.engineDisplacementCc,_that.engineCylinders,_that.enginePowerKw,_that.volumetricEfficiency,_that.volumetricEfficiencySamples,_that.pumpGain,_that.pumpGainSamples,_that.pumpGainUpdatedAt,_that.pumpGainByFuel,_that.tankFuelKey,_that.fuzzyTripRules,_that.fuzzyTripRulesSince,_that.manualEngineDisplacementCcOverride,_that.manualVolumetricEfficiencyOverride,_that.manualAfrOverride,_that.manualFuelDensityGPerLOverride,_that.curbWeightKg,_that.obd2AdapterMac,_that.obd2AdapterName,_that.pairedAdapterUuidIos,_that.vin,_that.calibrationMode,_that.autoRecord,_that.movementStartThresholdKmh,_that.disconnectSaveDelaySec,_that.backgroundLocationConsent,_that.make,_that.model,_that.year,_that.referenceVehicleId,_that.tripLengthAggregates,_that.speedConsumptionAggregates,_that.aggregatesUpdatedAt,_that.aggregatesTripCount,_that.tireCircumferenceMeters,_that.gearCentroids,_that.lastReadVin,_that.lastVinReadAt,_that.detectedMake,_that.detectedModel,_that.detectedYear,_that.detectedEngineDisplacementCc,_that.detectedFuelType,_that.gpsCalibration,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _VehicleProfile extends VehicleProfile {
  const _VehicleProfile({required this.id, required this.name, @VehicleTypeJsonConverter() this.type = VehicleType.combustion, this.batteryKwh, this.maxChargingKw, @ConnectorTypeSetConverter() final  Set<ConnectorType> supportedConnectors = const <ConnectorType>{}, @ChargingPreferencesJsonConverter() this.chargingPreferences = const ChargingPreferences(), this.tankCapacityL, this.preferredFuelType, this.multiFuelCapable = false, final  List<String> approvedFuelGrades = const <String>[], this.engineDisplacementCc, this.engineCylinders, this.enginePowerKw, this.volumetricEfficiency = 0.85, this.volumetricEfficiencySamples = 0, this.pumpGain = 1.0, this.pumpGainSamples = 0, this.pumpGainUpdatedAt, final  Map<String, PumpGainEntry> pumpGainByFuel = const <String, PumpGainEntry>{}, this.tankFuelKey, final  Map<String, FuzzyTripRules> fuzzyTripRules = const <String, FuzzyTripRules>{}, this.fuzzyTripRulesSince, this.manualEngineDisplacementCcOverride, this.manualVolumetricEfficiencyOverride, this.manualAfrOverride, this.manualFuelDensityGPerLOverride, this.curbWeightKg, this.obd2AdapterMac, this.obd2AdapterName, this.pairedAdapterUuidIos, this.vin, @VehicleCalibrationModeJsonConverter() this.calibrationMode = VehicleCalibrationMode.rule, this.autoRecord = false, this.movementStartThresholdKmh = 5.0, this.disconnectSaveDelaySec = 60, this.backgroundLocationConsent = false, this.make, this.model, this.year, this.referenceVehicleId, this.tripLengthAggregates, this.speedConsumptionAggregates, this.aggregatesUpdatedAt, this.aggregatesTripCount, this.tireCircumferenceMeters = 1.95, final  List<double>? gearCentroids, this.lastReadVin, this.lastVinReadAt, this.detectedMake, this.detectedModel, this.detectedYear, this.detectedEngineDisplacementCc, this.detectedFuelType, this.gpsCalibration, this.updatedAt}): _supportedConnectors = supportedConnectors,_approvedFuelGrades = approvedFuelGrades,_pumpGainByFuel = pumpGainByFuel,_fuzzyTripRules = fuzzyTripRules,_gearCentroids = gearCentroids,super._();
  factory _VehicleProfile.fromJson(Map<String, dynamic> json) => _$VehicleProfileFromJson(json);

@override final  String id;
@override final  String name;
@override@JsonKey()@VehicleTypeJsonConverter() final  VehicleType type;
// EV fields
@override final  double? batteryKwh;
@override final  double? maxChargingKw;
 final  Set<ConnectorType> _supportedConnectors;
@override@JsonKey()@ConnectorTypeSetConverter() Set<ConnectorType> get supportedConnectors {
  if (_supportedConnectors is EqualUnmodifiableSetView) return _supportedConnectors;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_supportedConnectors);
}

@override@JsonKey()@ChargingPreferencesJsonConverter() final  ChargingPreferences chargingPreferences;
// Combustion fields
@override final  double? tankCapacityL;
@override final  String? preferredFuelType;
// Multi-fuel capability (#2885 / Epic #2881). When `true` the user
// has declared this vehicle may be filled with more than one fuel
// type — the canonical case is a flex-fuel petrol car alternating
// E85 / E10 / E5 depending on availability. Drives:
//   * the per-fill fuel prompt on the Add-Fill-up form (#2886): the
//     fuel picker is seeded from the LAST-USED fuel rather than the
//     vehicle default, so the user logs the fuel they actually
//     pumped this tank.
//   * the per-fuel €/km comparison card on the consumption stats
//     page (#2887): the card self-hides unless the active vehicle is
//     `multiFuelCapable`.
// The vehicle form only OFFERS the toggle for E10 / E85 petrol-family
// vehicles (#2885) — the comparison is meaningless for a single-fuel
// diesel / LPG / CNG / EV. Defaults `false` so legacy profiles
// deserialize cleanly via freezed's `@Default`.
@override@JsonKey() final  bool multiFuelCapable;
// #4324 — grades the user declared manufacturer-approved (FuelGrade
// keys, e.g. a flex-fuel car filled with E10). Empty = derive from the
// fuel + multi-fuel flag, as before. JSONB field-add, sync-transparent.
 final  List<String> _approvedFuelGrades;
// #4324 — grades the user declared manufacturer-approved (FuelGrade
// keys, e.g. a flex-fuel car filled with E10). Empty = derive from the
// fuel + multi-fuel flag, as before. JSONB field-add, sync-transparent.
@override@JsonKey() List<String> get approvedFuelGrades {
  if (_approvedFuelGrades is EqualUnmodifiableListView) return _approvedFuelGrades;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_approvedFuelGrades);
}

// Engine parameters for the speed-density fuel-rate fallback
// (#812). Only populated when the VIN decoder or the user's
// manual onboarding entry provides them. The live fuel-rate derivation
// on a vehicle without these falls back to its generic 1.0 L /
// η_v 0.85 defaults — still better than the NO DATA blanks the
// Peugeot 107 class was producing before #810.
//
//   engineDisplacementCc: total swept volume in cubic
//     centimetres (e.g. 998 for a 1.0 L 1KR-FE). Null when
//     unknown — the math falls back to 1000 cc.
//   engineCylinders: used by future features (firing-event-
//     based fuel estimation, engine-stress indicators). No
//     default — null is honest.
//   volumetricEfficiency: 0.60–0.95 range. Default 0.85 is
//     reasonable for a typical NA petrol engine at cruise.
//     Adaptive calibration (#815) narrows this per vehicle
//     from tankful reconciliation — see [VeLearner].
//   volumetricEfficiencySamples: EWMA sample counter for η_v
//     (#815). 0 at first fill-up; bumps by 1 every time the
//     reconciliation pipeline accepts a pumped/integrated pair.
//     Used for debugging and UX — e.g. "calibrated from 3
//     tankfuls" — and as a future ramp for the EWMA alpha if
//     the fixed 0.3 blend ever needs to soften during early
//     samples.
@override final  int? engineDisplacementCc;
@override final  int? engineCylinders;
// Rated engine power in kilowatts (kW) (Epic #3015). Pre-filled from
// the matched [ReferenceVehicle.powerKw] when the user picks a
// catalog row, but fully user-overridable from the edit-vehicle
// form's Combustion section. Canonical unit is kW; PS is derived for
// display via [powerKwToPs], never stored. Null when unknown — the
// power-aware features that consume it (Epic #3015 follow-up) fall
// back to a power-agnostic path. JSONB-stored field-add, so it is
// sync-transparent (no Supabase schema change).
@override final  int? enginePowerKw;
@override@JsonKey() final  double volumetricEfficiency;
@override@JsonKey() final  int volumetricEfficiencySamples;
// #3887 (Epic #3886) — pump-anchored fuel gain: the multiplier every
// ESTIMATED fuel-rate branch (speed-density, MAF) carries so the
// recordings land on the pump's litres (`PumpGainLearner`). JSONB.
@override@JsonKey() final  double pumpGain;
@override@JsonKey() final  int pumpGainSamples;
@override final  DateTime? pumpGainUpdatedAt;
// #3918 — per-fuel gains for a multi-fuel vehicle, keyed by the
// fill's `FuelType.apiValue`; the scalar above stays the fallback.
// `tankFuelKey`: the tank's dominant grade, stamped on every fill.
 final  Map<String, PumpGainEntry> _pumpGainByFuel;
// #3918 — per-fuel gains for a multi-fuel vehicle, keyed by the
// fill's `FuelType.apiValue`; the scalar above stays the fallback.
// `tankFuelKey`: the tank's dominant grade, stamped on every fill.
@override@JsonKey() Map<String, PumpGainEntry> get pumpGainByFuel {
  if (_pumpGainByFuel is EqualUnmodifiableMapView) return _pumpGainByFuel;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_pumpGainByFuel);
}

@override final  String? tankFuelKey;
// ADR 0029 — learned fuzzy rules per fuel; `Since` marks their reset.
 final  Map<String, FuzzyTripRules> _fuzzyTripRules;
// ADR 0029 — learned fuzzy rules per fuel; `Since` marks their reset.
@override@JsonKey() Map<String, FuzzyTripRules> get fuzzyTripRules {
  if (_fuzzyTripRules is EqualUnmodifiableMapView) return _fuzzyTripRules;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_fuzzyTripRules);
}

@override final  DateTime? fuzzyTripRulesSince;
// User-editable calibration overrides (#1397). Each is null until
// the user types a value into the "Advanced calibration" section
// of the edit-vehicle screen; non-null values take precedence over
// every other source in the resolution chain
//   manualOverride → vehicle.<field> → referenceVehicle.<field> → kDefault
// wired through `lib/features/obd2/data/obd2_service.dart`
// and `trip_recording_controller.dart`. The "Reset to detected"
// button in the calibration card simply nulls the matching field.
//
//   manualEngineDisplacementCcOverride: cubic centimetres, free-text
//     input. Stored as `double?` (not `int?`) so the user can enter
//     fractional values that the form parser turns into a clean
//     double; the OBD2 callers `.round().toInt()` it before
//     forwarding to the int-typed estimator.
//   manualVolumetricEfficiencyOverride: 0.50–1.00 — same physical
//     range the [VeLearner] enforces.
//   manualAfrOverride: stoichiometric AFR in kg/kg. ~14.7 for petrol,
//     ~14.5 for diesel; users with LPG conversions / E85 can override.
//   manualFuelDensityGPerLOverride: density in g/L at ~15 °C. Petrol
//     ~740, diesel ~832; for unusual blends the user can override.
@override final  double? manualEngineDisplacementCcOverride;
@override final  double? manualVolumetricEfficiencyOverride;
@override final  double? manualAfrOverride;
@override final  double? manualFuelDensityGPerLOverride;
// Curb weight in kilograms (#812). Populated by the VIN decoder
// phase 2 onboarding flow (GVWR-minus-payload on the NHTSA side,
// or manufacturer spec sheets via a future secondary lookup).
// Null means "unknown" — consumers like the rolling-resistance
// estimator fall back to a 1500 kg reference, so the field being
// null is not fatal.
@override final  int? curbWeightKg;
// OBD2 adapter pairing (#784). Persisted so the app can
// transparently reconnect on launch without prompting the user
// again. Both fields are nullable — unpaired vehicles carry
// null. The MAC is the stable key; the name is the label shown
// to the user ("vLinker FS").
@override final  String? obd2AdapterMac;
@override final  String? obd2AdapterName;
// iOS CoreBluetooth peripheral UUID for the paired adapter (#2282
// concern 3). iOS does not expose a stable BLE MAC — every app sees
// a per-app CBPeripheral UUID instead, and CoreBluetooth state
// restoration (the iOS analogue of the Android foreground service)
// keys reconnection on that UUID, NOT on a MAC. We capture it at
// pairing time (it is the same `deviceId` flutter_blue_plus reports
// as `remoteId.str`, which on iOS IS the CBPeripheral UUID) so the
// later iOS auto-record path has the restoration key it needs. Null
// on Android profiles + on every profile paired before this field
// shipped — those deserialize cleanly via `@Default(null)`.
@override final  String? pairedAdapterUuidIos;
// Vehicle Identification Number (#812 phase 2). Optional — the
// VIN decoder may pre-fill engine fields when present, and the
// value is persisted so a subsequent edit still shows what the
// user entered. No format validation at the model level — the
// UI rejects clearly-invalid input via the decoder, but users
// should be free to save a stub profile with a partial VIN.
@override final  String? vin;
// Baseline calibration mode (#894). `rule` keeps the original
// winner-take-all classifier from #779; `fuzzy` re-weights each
// sample across all situations via [FuzzyClassifier]. Default
// stays on `rule` so existing profiles deserialize without a
// migration — users opt in from the vehicle edit screen.
@override@JsonKey()@VehicleCalibrationModeJsonConverter() final  VehicleCalibrationMode calibrationMode;
// Hands-free auto-record configuration (#1004 phase 1). All
// fields default to "off" or to safe values so pre-#1004 Hive
// profiles deserialize cleanly via freezed's `@Default`. Phases
// 2-6 layer the background service, movement-detection,
// disconnect-save, badge counter and UI on top of these fields
// — phase 1 ships the data layer only.
//
//   autoRecord: master toggle. Off by default — every user must
//     opt in explicitly from the vehicle edit screen.
//   movementStartThresholdKmh: speed (OBD2 PID 0x0D OR phone
//     GPS, whichever fires first) above which auto-record fires
//     `startTrip()`. Default 5 km/h — low enough to catch
//     pulling out of a parking spot, high enough to ignore the
//     adapter waking up while the car is stationary.
//   disconnectSaveDelaySec: debounce window in seconds before a
//     BT disconnect triggers `stopAndSave`. Default 60 s — long
//     enough to absorb a tunnel or a parking-garage lift, short
//     enough that the user sees a saved trip when they walk
//     into the kitchen.
//   backgroundLocationConsent: separate from runtime location
//     permission — this is the user's stored answer to "may we
//     record GPS while the screen is off?" Without it, the
//     auto-flow runs BT-only and skips GPS-based trip metadata.
@override@JsonKey() final  bool autoRecord;
@override@JsonKey() final  double movementStartThresholdKmh;
@override@JsonKey() final  int disconnectSaveDelaySec;
@override@JsonKey() final  bool backgroundLocationConsent;
// Reference catalog identification (#950 phase 4). Optional fields
// populated during onboarding (VIN decoder pre-fill or manual user
// entry) so the migrator and the OBD-II layer can resolve the
// vehicle to a [ReferenceVehicle]. All three default to null so
// pre-#950 profiles deserialize without losing data — the migrator
// fills them in on first launch.
//
//   make: marketing brand name, e.g. "Peugeot", "Renault".
//   model: model name as marketed in Europe, e.g. "208", "Clio".
//   year: model year (4-digit), used to disambiguate generations.
//   referenceVehicleId: slug of the matching catalog entry, e.g.
//     "peugeot-208-ii-2019-". Format is `<make>-<model>-<generation>`
//     lowercased with non-alphanumerics collapsed to dashes. The
//     consumer side (obd2_service) resolves the slug back to a
//     [ReferenceVehicle] via the catalog provider.
@override final  String? make;
@override final  String? model;
@override final  int? year;
@override final  String? referenceVehicleId;
// Rolling per-vehicle driving aggregates (#1193 phase 1). All four
// fields are nullable; they remain null until the first trip
// aggregator pass writes them, and a null bucket entry inside the
// populated [TripLengthBreakdown] / [SpeedConsumptionHistogram]
// means the vehicle has trips overall but not yet enough in that
// specific bucket to clear the per-bucket min-sample threshold.
//
// The phase-1 PR ships these storage fields and the value-object
// schemas only — the aggregator service that fills them lives in
// `lib/features/vehicle/data/vehicle_aggregate_updater.dart`
// (#1193 phase 2), and the vehicle-profile UI section that reads
// them lives in the edit/view screens (#1193 phase 3).
//
//   tripLengthAggregates:    short / medium / long bucket stats.
//   speedConsumptionAggregates: per-speed-band L/100 km histogram.
//   aggregatesUpdatedAt:     wall-clock time of the last refresh.
//   aggregatesTripCount:     # trips folded into the current pass
//                            (used by the UI to gate the section
//                            below a min-trips threshold).
@override final  TripLengthBreakdown? tripLengthAggregates;
@override final  SpeedConsumptionHistogram? speedConsumptionAggregates;
@override final  DateTime? aggregatesUpdatedAt;
@override final  int? aggregatesTripCount;
// Gear-inference per-vehicle calibration (#1263 phase 2). The
// pure-logic clusterer in [gear_inference.dart] needs the driven-
// wheel circumference to derive the engine-RPM / wheel-RPM ratio
// it clusters on; persisted centroids let the next trip seed
// k-means with the previous trip's converged values instead of
// cold-starting from this trip's percentiles.
//
//   tireCircumferenceMeters: circumference in metres of the driven
//     wheel — used by gear-inference (#1263). 1.95 m is the default
//     for a typical 195/65R15, the most common factory size on the
//     European compact-car class this app targets. Users can
//     override from the vehicle edit screen (phase 3) if their car
//     runs a different tyre.
//   gearCentroids: persisted cluster centroids from the most
//     recent trip (sorted ascending). Null when no trip has run
//     yet — the clusterer cold-starts in that case. Phase 3 wires
//     the centroid-write side of this field; this phase ships the
//     storage so the read path is ready when it lands.
@override@JsonKey() final  double tireCircumferenceMeters;
 final  List<double>? _gearCentroids;
@override List<double>? get gearCentroids {
  final value = _gearCentroids;
  if (value == null) return null;
  if (_gearCentroids is EqualUnmodifiableListView) return _gearCentroids;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

// VIN-driven auto-population fields (#1399). Stored separately from
// the user-entered fields above so the UI can:
//   1. Render a "(detected)" badge next to any user field whose
//      value matches the corresponding `detectedX` field.
//   2. Decide whether to auto-fill empty user fields on adapter
//      pair (yes when user field is null and detected is non-null).
//   3. Surface a "differs from detected — apply?" snackbar when
//      the user has manually entered a value that contradicts the
//      decoded one (no silent overwrite).
//
// `lastReadVin` / `lastVinReadAt` capture the timestamp of the
// most recent Mode 09 PID 02 read; the rest are the decoded fields
// from the offline WMI table + (optional) NHTSA vPIC response.
@override final  String? lastReadVin;
@override final  DateTime? lastVinReadAt;
@override final  String? detectedMake;
@override final  String? detectedModel;
@override final  int? detectedYear;
@override final  int? detectedEngineDisplacementCc;
@override final  String? detectedFuelType;
/// Per-vehicle GPS driving-style calibration matrix (#2079 / Epic
/// #2055). Null on legacy profiles + on profiles created before
/// the first GPS-only trajet; the trip-recorder seeds it lazily
/// via [GpsCalibrationMatrix.coldStart] on first use. The
/// reconciler (#2081) refines it after every fill-up. The
/// estimator (#2080) reads it to impute `fuelLitersConsumed` +
/// `avgLPer100Km` on `gpsOnly` and `hybrid` trips.
///
/// Independent of the existing OBD2 calibration
/// ([volumetricEfficiency] et al.) — OBD2 trips with full
/// coverage continue to use the OBD2 path; the GPS matrix is
/// only consulted when the trajet's `obd2CoverageRatio < 0.95`.
@override final  GpsCalibrationMatrix? gpsCalibration;
/// When this profile was last created/edited on a device, in UTC
/// (#3122). The last-write-wins sync merge compares it against the
/// server row's `updated_at` to decide which side's copy of a
/// both-sides id wins. Stamped by the `VehicleProfileList` mutation
/// paths (and the calibration writers); `null` for profiles last
/// written before LWW shipped — the merge then skips the record (no
/// propagation, no clobbering) until its next edit stamps it.
/// Travels inside the JSONB `data` blob: a sync-transparent
/// field-add, no Supabase schema change.
@override final  DateTime? updatedAt;

/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$VehicleProfileCopyWith<_VehicleProfile> get copyWith => __$VehicleProfileCopyWithImpl<_VehicleProfile>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$VehicleProfileToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _VehicleProfile&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.type, type) || other.type == type)&&(identical(other.batteryKwh, batteryKwh) || other.batteryKwh == batteryKwh)&&(identical(other.maxChargingKw, maxChargingKw) || other.maxChargingKw == maxChargingKw)&&const DeepCollectionEquality().equals(other._supportedConnectors, _supportedConnectors)&&(identical(other.chargingPreferences, chargingPreferences) || other.chargingPreferences == chargingPreferences)&&(identical(other.tankCapacityL, tankCapacityL) || other.tankCapacityL == tankCapacityL)&&(identical(other.preferredFuelType, preferredFuelType) || other.preferredFuelType == preferredFuelType)&&(identical(other.multiFuelCapable, multiFuelCapable) || other.multiFuelCapable == multiFuelCapable)&&const DeepCollectionEquality().equals(other._approvedFuelGrades, _approvedFuelGrades)&&(identical(other.engineDisplacementCc, engineDisplacementCc) || other.engineDisplacementCc == engineDisplacementCc)&&(identical(other.engineCylinders, engineCylinders) || other.engineCylinders == engineCylinders)&&(identical(other.enginePowerKw, enginePowerKw) || other.enginePowerKw == enginePowerKw)&&(identical(other.volumetricEfficiency, volumetricEfficiency) || other.volumetricEfficiency == volumetricEfficiency)&&(identical(other.volumetricEfficiencySamples, volumetricEfficiencySamples) || other.volumetricEfficiencySamples == volumetricEfficiencySamples)&&(identical(other.pumpGain, pumpGain) || other.pumpGain == pumpGain)&&(identical(other.pumpGainSamples, pumpGainSamples) || other.pumpGainSamples == pumpGainSamples)&&(identical(other.pumpGainUpdatedAt, pumpGainUpdatedAt) || other.pumpGainUpdatedAt == pumpGainUpdatedAt)&&const DeepCollectionEquality().equals(other._pumpGainByFuel, _pumpGainByFuel)&&(identical(other.tankFuelKey, tankFuelKey) || other.tankFuelKey == tankFuelKey)&&const DeepCollectionEquality().equals(other._fuzzyTripRules, _fuzzyTripRules)&&(identical(other.fuzzyTripRulesSince, fuzzyTripRulesSince) || other.fuzzyTripRulesSince == fuzzyTripRulesSince)&&(identical(other.manualEngineDisplacementCcOverride, manualEngineDisplacementCcOverride) || other.manualEngineDisplacementCcOverride == manualEngineDisplacementCcOverride)&&(identical(other.manualVolumetricEfficiencyOverride, manualVolumetricEfficiencyOverride) || other.manualVolumetricEfficiencyOverride == manualVolumetricEfficiencyOverride)&&(identical(other.manualAfrOverride, manualAfrOverride) || other.manualAfrOverride == manualAfrOverride)&&(identical(other.manualFuelDensityGPerLOverride, manualFuelDensityGPerLOverride) || other.manualFuelDensityGPerLOverride == manualFuelDensityGPerLOverride)&&(identical(other.curbWeightKg, curbWeightKg) || other.curbWeightKg == curbWeightKg)&&(identical(other.obd2AdapterMac, obd2AdapterMac) || other.obd2AdapterMac == obd2AdapterMac)&&(identical(other.obd2AdapterName, obd2AdapterName) || other.obd2AdapterName == obd2AdapterName)&&(identical(other.pairedAdapterUuidIos, pairedAdapterUuidIos) || other.pairedAdapterUuidIos == pairedAdapterUuidIos)&&(identical(other.vin, vin) || other.vin == vin)&&(identical(other.calibrationMode, calibrationMode) || other.calibrationMode == calibrationMode)&&(identical(other.autoRecord, autoRecord) || other.autoRecord == autoRecord)&&(identical(other.movementStartThresholdKmh, movementStartThresholdKmh) || other.movementStartThresholdKmh == movementStartThresholdKmh)&&(identical(other.disconnectSaveDelaySec, disconnectSaveDelaySec) || other.disconnectSaveDelaySec == disconnectSaveDelaySec)&&(identical(other.backgroundLocationConsent, backgroundLocationConsent) || other.backgroundLocationConsent == backgroundLocationConsent)&&(identical(other.make, make) || other.make == make)&&(identical(other.model, model) || other.model == model)&&(identical(other.year, year) || other.year == year)&&(identical(other.referenceVehicleId, referenceVehicleId) || other.referenceVehicleId == referenceVehicleId)&&(identical(other.tripLengthAggregates, tripLengthAggregates) || other.tripLengthAggregates == tripLengthAggregates)&&(identical(other.speedConsumptionAggregates, speedConsumptionAggregates) || other.speedConsumptionAggregates == speedConsumptionAggregates)&&(identical(other.aggregatesUpdatedAt, aggregatesUpdatedAt) || other.aggregatesUpdatedAt == aggregatesUpdatedAt)&&(identical(other.aggregatesTripCount, aggregatesTripCount) || other.aggregatesTripCount == aggregatesTripCount)&&(identical(other.tireCircumferenceMeters, tireCircumferenceMeters) || other.tireCircumferenceMeters == tireCircumferenceMeters)&&const DeepCollectionEquality().equals(other._gearCentroids, _gearCentroids)&&(identical(other.lastReadVin, lastReadVin) || other.lastReadVin == lastReadVin)&&(identical(other.lastVinReadAt, lastVinReadAt) || other.lastVinReadAt == lastVinReadAt)&&(identical(other.detectedMake, detectedMake) || other.detectedMake == detectedMake)&&(identical(other.detectedModel, detectedModel) || other.detectedModel == detectedModel)&&(identical(other.detectedYear, detectedYear) || other.detectedYear == detectedYear)&&(identical(other.detectedEngineDisplacementCc, detectedEngineDisplacementCc) || other.detectedEngineDisplacementCc == detectedEngineDisplacementCc)&&(identical(other.detectedFuelType, detectedFuelType) || other.detectedFuelType == detectedFuelType)&&(identical(other.gpsCalibration, gpsCalibration) || other.gpsCalibration == gpsCalibration)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,name,type,batteryKwh,maxChargingKw,const DeepCollectionEquality().hash(_supportedConnectors),chargingPreferences,tankCapacityL,preferredFuelType,multiFuelCapable,const DeepCollectionEquality().hash(_approvedFuelGrades),engineDisplacementCc,engineCylinders,enginePowerKw,volumetricEfficiency,volumetricEfficiencySamples,pumpGain,pumpGainSamples,pumpGainUpdatedAt,const DeepCollectionEquality().hash(_pumpGainByFuel),tankFuelKey,const DeepCollectionEquality().hash(_fuzzyTripRules),fuzzyTripRulesSince,manualEngineDisplacementCcOverride,manualVolumetricEfficiencyOverride,manualAfrOverride,manualFuelDensityGPerLOverride,curbWeightKg,obd2AdapterMac,obd2AdapterName,pairedAdapterUuidIos,vin,calibrationMode,autoRecord,movementStartThresholdKmh,disconnectSaveDelaySec,backgroundLocationConsent,make,model,year,referenceVehicleId,tripLengthAggregates,speedConsumptionAggregates,aggregatesUpdatedAt,aggregatesTripCount,tireCircumferenceMeters,const DeepCollectionEquality().hash(_gearCentroids),lastReadVin,lastVinReadAt,detectedMake,detectedModel,detectedYear,detectedEngineDisplacementCc,detectedFuelType,gpsCalibration,updatedAt]);

@override
String toString() {
  return 'VehicleProfile(id: $id, name: $name, type: $type, batteryKwh: $batteryKwh, maxChargingKw: $maxChargingKw, supportedConnectors: $supportedConnectors, chargingPreferences: $chargingPreferences, tankCapacityL: $tankCapacityL, preferredFuelType: $preferredFuelType, multiFuelCapable: $multiFuelCapable, approvedFuelGrades: $approvedFuelGrades, engineDisplacementCc: $engineDisplacementCc, engineCylinders: $engineCylinders, enginePowerKw: $enginePowerKw, volumetricEfficiency: $volumetricEfficiency, volumetricEfficiencySamples: $volumetricEfficiencySamples, pumpGain: $pumpGain, pumpGainSamples: $pumpGainSamples, pumpGainUpdatedAt: $pumpGainUpdatedAt, pumpGainByFuel: $pumpGainByFuel, tankFuelKey: $tankFuelKey, fuzzyTripRules: $fuzzyTripRules, fuzzyTripRulesSince: $fuzzyTripRulesSince, manualEngineDisplacementCcOverride: $manualEngineDisplacementCcOverride, manualVolumetricEfficiencyOverride: $manualVolumetricEfficiencyOverride, manualAfrOverride: $manualAfrOverride, manualFuelDensityGPerLOverride: $manualFuelDensityGPerLOverride, curbWeightKg: $curbWeightKg, obd2AdapterMac: $obd2AdapterMac, obd2AdapterName: $obd2AdapterName, pairedAdapterUuidIos: $pairedAdapterUuidIos, vin: $vin, calibrationMode: $calibrationMode, autoRecord: $autoRecord, movementStartThresholdKmh: $movementStartThresholdKmh, disconnectSaveDelaySec: $disconnectSaveDelaySec, backgroundLocationConsent: $backgroundLocationConsent, make: $make, model: $model, year: $year, referenceVehicleId: $referenceVehicleId, tripLengthAggregates: $tripLengthAggregates, speedConsumptionAggregates: $speedConsumptionAggregates, aggregatesUpdatedAt: $aggregatesUpdatedAt, aggregatesTripCount: $aggregatesTripCount, tireCircumferenceMeters: $tireCircumferenceMeters, gearCentroids: $gearCentroids, lastReadVin: $lastReadVin, lastVinReadAt: $lastVinReadAt, detectedMake: $detectedMake, detectedModel: $detectedModel, detectedYear: $detectedYear, detectedEngineDisplacementCc: $detectedEngineDisplacementCc, detectedFuelType: $detectedFuelType, gpsCalibration: $gpsCalibration, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$VehicleProfileCopyWith<$Res> implements $VehicleProfileCopyWith<$Res> {
  factory _$VehicleProfileCopyWith(_VehicleProfile value, $Res Function(_VehicleProfile) _then) = __$VehicleProfileCopyWithImpl;
@override @useResult
$Res call({
 String id, String name,@VehicleTypeJsonConverter() VehicleType type, double? batteryKwh, double? maxChargingKw,@ConnectorTypeSetConverter() Set<ConnectorType> supportedConnectors,@ChargingPreferencesJsonConverter() ChargingPreferences chargingPreferences, double? tankCapacityL, String? preferredFuelType, bool multiFuelCapable, List<String> approvedFuelGrades, int? engineDisplacementCc, int? engineCylinders, int? enginePowerKw, double volumetricEfficiency, int volumetricEfficiencySamples, double pumpGain, int pumpGainSamples, DateTime? pumpGainUpdatedAt, Map<String, PumpGainEntry> pumpGainByFuel, String? tankFuelKey, Map<String, FuzzyTripRules> fuzzyTripRules, DateTime? fuzzyTripRulesSince, double? manualEngineDisplacementCcOverride, double? manualVolumetricEfficiencyOverride, double? manualAfrOverride, double? manualFuelDensityGPerLOverride, int? curbWeightKg, String? obd2AdapterMac, String? obd2AdapterName, String? pairedAdapterUuidIos, String? vin,@VehicleCalibrationModeJsonConverter() VehicleCalibrationMode calibrationMode, bool autoRecord, double movementStartThresholdKmh, int disconnectSaveDelaySec, bool backgroundLocationConsent, String? make, String? model, int? year, String? referenceVehicleId, TripLengthBreakdown? tripLengthAggregates, SpeedConsumptionHistogram? speedConsumptionAggregates, DateTime? aggregatesUpdatedAt, int? aggregatesTripCount, double tireCircumferenceMeters, List<double>? gearCentroids, String? lastReadVin, DateTime? lastVinReadAt, String? detectedMake, String? detectedModel, int? detectedYear, int? detectedEngineDisplacementCc, String? detectedFuelType, GpsCalibrationMatrix? gpsCalibration, DateTime? updatedAt
});


@override $ChargingPreferencesCopyWith<$Res> get chargingPreferences;@override $TripLengthBreakdownCopyWith<$Res>? get tripLengthAggregates;@override $SpeedConsumptionHistogramCopyWith<$Res>? get speedConsumptionAggregates;@override $GpsCalibrationMatrixCopyWith<$Res>? get gpsCalibration;

}
/// @nodoc
class __$VehicleProfileCopyWithImpl<$Res>
    implements _$VehicleProfileCopyWith<$Res> {
  __$VehicleProfileCopyWithImpl(this._self, this._then);

  final _VehicleProfile _self;
  final $Res Function(_VehicleProfile) _then;

/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? type = null,Object? batteryKwh = freezed,Object? maxChargingKw = freezed,Object? supportedConnectors = null,Object? chargingPreferences = null,Object? tankCapacityL = freezed,Object? preferredFuelType = freezed,Object? multiFuelCapable = null,Object? approvedFuelGrades = null,Object? engineDisplacementCc = freezed,Object? engineCylinders = freezed,Object? enginePowerKw = freezed,Object? volumetricEfficiency = null,Object? volumetricEfficiencySamples = null,Object? pumpGain = null,Object? pumpGainSamples = null,Object? pumpGainUpdatedAt = freezed,Object? pumpGainByFuel = null,Object? tankFuelKey = freezed,Object? fuzzyTripRules = null,Object? fuzzyTripRulesSince = freezed,Object? manualEngineDisplacementCcOverride = freezed,Object? manualVolumetricEfficiencyOverride = freezed,Object? manualAfrOverride = freezed,Object? manualFuelDensityGPerLOverride = freezed,Object? curbWeightKg = freezed,Object? obd2AdapterMac = freezed,Object? obd2AdapterName = freezed,Object? pairedAdapterUuidIos = freezed,Object? vin = freezed,Object? calibrationMode = null,Object? autoRecord = null,Object? movementStartThresholdKmh = null,Object? disconnectSaveDelaySec = null,Object? backgroundLocationConsent = null,Object? make = freezed,Object? model = freezed,Object? year = freezed,Object? referenceVehicleId = freezed,Object? tripLengthAggregates = freezed,Object? speedConsumptionAggregates = freezed,Object? aggregatesUpdatedAt = freezed,Object? aggregatesTripCount = freezed,Object? tireCircumferenceMeters = null,Object? gearCentroids = freezed,Object? lastReadVin = freezed,Object? lastVinReadAt = freezed,Object? detectedMake = freezed,Object? detectedModel = freezed,Object? detectedYear = freezed,Object? detectedEngineDisplacementCc = freezed,Object? detectedFuelType = freezed,Object? gpsCalibration = freezed,Object? updatedAt = freezed,}) {
  return _then(_VehicleProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as VehicleType,batteryKwh: freezed == batteryKwh ? _self.batteryKwh : batteryKwh // ignore: cast_nullable_to_non_nullable
as double?,maxChargingKw: freezed == maxChargingKw ? _self.maxChargingKw : maxChargingKw // ignore: cast_nullable_to_non_nullable
as double?,supportedConnectors: null == supportedConnectors ? _self._supportedConnectors : supportedConnectors // ignore: cast_nullable_to_non_nullable
as Set<ConnectorType>,chargingPreferences: null == chargingPreferences ? _self.chargingPreferences : chargingPreferences // ignore: cast_nullable_to_non_nullable
as ChargingPreferences,tankCapacityL: freezed == tankCapacityL ? _self.tankCapacityL : tankCapacityL // ignore: cast_nullable_to_non_nullable
as double?,preferredFuelType: freezed == preferredFuelType ? _self.preferredFuelType : preferredFuelType // ignore: cast_nullable_to_non_nullable
as String?,multiFuelCapable: null == multiFuelCapable ? _self.multiFuelCapable : multiFuelCapable // ignore: cast_nullable_to_non_nullable
as bool,approvedFuelGrades: null == approvedFuelGrades ? _self._approvedFuelGrades : approvedFuelGrades // ignore: cast_nullable_to_non_nullable
as List<String>,engineDisplacementCc: freezed == engineDisplacementCc ? _self.engineDisplacementCc : engineDisplacementCc // ignore: cast_nullable_to_non_nullable
as int?,engineCylinders: freezed == engineCylinders ? _self.engineCylinders : engineCylinders // ignore: cast_nullable_to_non_nullable
as int?,enginePowerKw: freezed == enginePowerKw ? _self.enginePowerKw : enginePowerKw // ignore: cast_nullable_to_non_nullable
as int?,volumetricEfficiency: null == volumetricEfficiency ? _self.volumetricEfficiency : volumetricEfficiency // ignore: cast_nullable_to_non_nullable
as double,volumetricEfficiencySamples: null == volumetricEfficiencySamples ? _self.volumetricEfficiencySamples : volumetricEfficiencySamples // ignore: cast_nullable_to_non_nullable
as int,pumpGain: null == pumpGain ? _self.pumpGain : pumpGain // ignore: cast_nullable_to_non_nullable
as double,pumpGainSamples: null == pumpGainSamples ? _self.pumpGainSamples : pumpGainSamples // ignore: cast_nullable_to_non_nullable
as int,pumpGainUpdatedAt: freezed == pumpGainUpdatedAt ? _self.pumpGainUpdatedAt : pumpGainUpdatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,pumpGainByFuel: null == pumpGainByFuel ? _self._pumpGainByFuel : pumpGainByFuel // ignore: cast_nullable_to_non_nullable
as Map<String, PumpGainEntry>,tankFuelKey: freezed == tankFuelKey ? _self.tankFuelKey : tankFuelKey // ignore: cast_nullable_to_non_nullable
as String?,fuzzyTripRules: null == fuzzyTripRules ? _self._fuzzyTripRules : fuzzyTripRules // ignore: cast_nullable_to_non_nullable
as Map<String, FuzzyTripRules>,fuzzyTripRulesSince: freezed == fuzzyTripRulesSince ? _self.fuzzyTripRulesSince : fuzzyTripRulesSince // ignore: cast_nullable_to_non_nullable
as DateTime?,manualEngineDisplacementCcOverride: freezed == manualEngineDisplacementCcOverride ? _self.manualEngineDisplacementCcOverride : manualEngineDisplacementCcOverride // ignore: cast_nullable_to_non_nullable
as double?,manualVolumetricEfficiencyOverride: freezed == manualVolumetricEfficiencyOverride ? _self.manualVolumetricEfficiencyOverride : manualVolumetricEfficiencyOverride // ignore: cast_nullable_to_non_nullable
as double?,manualAfrOverride: freezed == manualAfrOverride ? _self.manualAfrOverride : manualAfrOverride // ignore: cast_nullable_to_non_nullable
as double?,manualFuelDensityGPerLOverride: freezed == manualFuelDensityGPerLOverride ? _self.manualFuelDensityGPerLOverride : manualFuelDensityGPerLOverride // ignore: cast_nullable_to_non_nullable
as double?,curbWeightKg: freezed == curbWeightKg ? _self.curbWeightKg : curbWeightKg // ignore: cast_nullable_to_non_nullable
as int?,obd2AdapterMac: freezed == obd2AdapterMac ? _self.obd2AdapterMac : obd2AdapterMac // ignore: cast_nullable_to_non_nullable
as String?,obd2AdapterName: freezed == obd2AdapterName ? _self.obd2AdapterName : obd2AdapterName // ignore: cast_nullable_to_non_nullable
as String?,pairedAdapterUuidIos: freezed == pairedAdapterUuidIos ? _self.pairedAdapterUuidIos : pairedAdapterUuidIos // ignore: cast_nullable_to_non_nullable
as String?,vin: freezed == vin ? _self.vin : vin // ignore: cast_nullable_to_non_nullable
as String?,calibrationMode: null == calibrationMode ? _self.calibrationMode : calibrationMode // ignore: cast_nullable_to_non_nullable
as VehicleCalibrationMode,autoRecord: null == autoRecord ? _self.autoRecord : autoRecord // ignore: cast_nullable_to_non_nullable
as bool,movementStartThresholdKmh: null == movementStartThresholdKmh ? _self.movementStartThresholdKmh : movementStartThresholdKmh // ignore: cast_nullable_to_non_nullable
as double,disconnectSaveDelaySec: null == disconnectSaveDelaySec ? _self.disconnectSaveDelaySec : disconnectSaveDelaySec // ignore: cast_nullable_to_non_nullable
as int,backgroundLocationConsent: null == backgroundLocationConsent ? _self.backgroundLocationConsent : backgroundLocationConsent // ignore: cast_nullable_to_non_nullable
as bool,make: freezed == make ? _self.make : make // ignore: cast_nullable_to_non_nullable
as String?,model: freezed == model ? _self.model : model // ignore: cast_nullable_to_non_nullable
as String?,year: freezed == year ? _self.year : year // ignore: cast_nullable_to_non_nullable
as int?,referenceVehicleId: freezed == referenceVehicleId ? _self.referenceVehicleId : referenceVehicleId // ignore: cast_nullable_to_non_nullable
as String?,tripLengthAggregates: freezed == tripLengthAggregates ? _self.tripLengthAggregates : tripLengthAggregates // ignore: cast_nullable_to_non_nullable
as TripLengthBreakdown?,speedConsumptionAggregates: freezed == speedConsumptionAggregates ? _self.speedConsumptionAggregates : speedConsumptionAggregates // ignore: cast_nullable_to_non_nullable
as SpeedConsumptionHistogram?,aggregatesUpdatedAt: freezed == aggregatesUpdatedAt ? _self.aggregatesUpdatedAt : aggregatesUpdatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,aggregatesTripCount: freezed == aggregatesTripCount ? _self.aggregatesTripCount : aggregatesTripCount // ignore: cast_nullable_to_non_nullable
as int?,tireCircumferenceMeters: null == tireCircumferenceMeters ? _self.tireCircumferenceMeters : tireCircumferenceMeters // ignore: cast_nullable_to_non_nullable
as double,gearCentroids: freezed == gearCentroids ? _self._gearCentroids : gearCentroids // ignore: cast_nullable_to_non_nullable
as List<double>?,lastReadVin: freezed == lastReadVin ? _self.lastReadVin : lastReadVin // ignore: cast_nullable_to_non_nullable
as String?,lastVinReadAt: freezed == lastVinReadAt ? _self.lastVinReadAt : lastVinReadAt // ignore: cast_nullable_to_non_nullable
as DateTime?,detectedMake: freezed == detectedMake ? _self.detectedMake : detectedMake // ignore: cast_nullable_to_non_nullable
as String?,detectedModel: freezed == detectedModel ? _self.detectedModel : detectedModel // ignore: cast_nullable_to_non_nullable
as String?,detectedYear: freezed == detectedYear ? _self.detectedYear : detectedYear // ignore: cast_nullable_to_non_nullable
as int?,detectedEngineDisplacementCc: freezed == detectedEngineDisplacementCc ? _self.detectedEngineDisplacementCc : detectedEngineDisplacementCc // ignore: cast_nullable_to_non_nullable
as int?,detectedFuelType: freezed == detectedFuelType ? _self.detectedFuelType : detectedFuelType // ignore: cast_nullable_to_non_nullable
as String?,gpsCalibration: freezed == gpsCalibration ? _self.gpsCalibration : gpsCalibration // ignore: cast_nullable_to_non_nullable
as GpsCalibrationMatrix?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ChargingPreferencesCopyWith<$Res> get chargingPreferences {
  
  return $ChargingPreferencesCopyWith<$Res>(_self.chargingPreferences, (value) {
    return _then(_self.copyWith(chargingPreferences: value));
  });
}/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TripLengthBreakdownCopyWith<$Res>? get tripLengthAggregates {
    if (_self.tripLengthAggregates == null) {
    return null;
  }

  return $TripLengthBreakdownCopyWith<$Res>(_self.tripLengthAggregates!, (value) {
    return _then(_self.copyWith(tripLengthAggregates: value));
  });
}/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SpeedConsumptionHistogramCopyWith<$Res>? get speedConsumptionAggregates {
    if (_self.speedConsumptionAggregates == null) {
    return null;
  }

  return $SpeedConsumptionHistogramCopyWith<$Res>(_self.speedConsumptionAggregates!, (value) {
    return _then(_self.copyWith(speedConsumptionAggregates: value));
  });
}/// Create a copy of VehicleProfile
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$GpsCalibrationMatrixCopyWith<$Res>? get gpsCalibration {
    if (_self.gpsCalibration == null) {
    return null;
  }

  return $GpsCalibrationMatrixCopyWith<$Res>(_self.gpsCalibration!, (value) {
    return _then(_self.copyWith(gpsCalibration: value));
  });
}
}

// dart format on
