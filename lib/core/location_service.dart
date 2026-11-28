import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// One location reading.
class GeoFix {
  const GeoFix({required this.lat, required this.lng, this.accuracyM = 0, required this.time});

  final double lat;
  final double lng;

  /// Radius of uncertainty in metres (0 when unknown).
  final double accuracyM;
  final DateTime time;
}

enum LocationProblem { serviceOff, denied, deniedForever, timeout, failed }

/// A fix, or why there is none.
class LocationResult {
  const LocationResult.fix(GeoFix this.fix) : problem = null;
  const LocationResult.problem(LocationProblem this.problem) : fix = null;

  final GeoFix? fix;
  final LocationProblem? problem;

  String get message => switch (problem) {
        LocationProblem.serviceOff => 'Location is turned off on this phone. Turn it on and try again.',
        LocationProblem.denied => 'The app is not allowed to use your location. Allow it and try again.',
        LocationProblem.deniedForever =>
          'Location permission was refused. Allow "Location" for SFA in the phone settings.',
        LocationProblem.timeout => 'Could not get your location in time. Move to an open area and try again.',
        LocationProblem.failed => 'Could not get your location.',
        null => '',
      };

  /// True when opening the phone's settings is the way out.
  bool get needsSettings => problem == LocationProblem.serviceOff || problem == LocationProblem.deniedForever;
}

/// The phone's location. [instance] is replaced in tests.
abstract class LocationService {
  static LocationService instance = GeolocatorLocationService();

  /// The last fix this app got (null before the first).
  GeoFix? get lastFix;

  /// A fix no older than [maxAge] (reused) or a new one within [timeout]. Asks for the location
  /// permission when it hasn't been decided yet.
  Future<LocationResult> current({Duration timeout = const Duration(seconds: 20), Duration maxAge = Duration.zero});

  /// Opens the phone's location settings (service off) or the app's settings (permission refused).
  Future<void> openSettings(LocationProblem problem);

  /// Whether location can be used right now: null when it can, otherwise why not. With
  /// [request], asks for the permission when it hasn't been decided yet.
  Future<LocationProblem?> availability({bool request = true});

  /// Fires when location is turned on or off on the phone.
  Stream<void> get changes;
}

class GeolocatorLocationService implements LocationService {
  GeoFix? _last;

  @override
  GeoFix? get lastFix => _last;

  @override
  Future<LocationResult> current({Duration timeout = const Duration(seconds: 20), Duration maxAge = Duration.zero}) async {
    final last = _last;
    if (last != null && maxAge > Duration.zero && DateTime.now().difference(last.time) <= maxAge) {
      return LocationResult.fix(last);
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return const LocationResult.problem(LocationProblem.serviceOff);
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.deniedForever) {
        return const LocationResult.problem(LocationProblem.deniedForever);
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.unableToDetermine) {
        return const LocationResult.problem(LocationProblem.denied);
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(accuracy: LocationAccuracy.high, timeLimit: timeout),
      );
      return LocationResult.fix(_last = _toFix(p));
    } on TimeoutException {
      return const LocationResult.problem(LocationProblem.timeout);
    } on LocationServiceDisabledException {
      return const LocationResult.problem(LocationProblem.serviceOff);
    } on PermissionDeniedException {
      return const LocationResult.problem(LocationProblem.denied);
    } catch (_) {
      return const LocationResult.problem(LocationProblem.failed);
    }
  }

  static GeoFix _toFix(Position p) =>
      GeoFix(lat: p.latitude, lng: p.longitude, accuracyM: p.accuracy, time: p.timestamp);

  @override
  Future<LocationProblem?> availability({bool request = true}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return LocationProblem.serviceOff;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && request) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.deniedForever) return LocationProblem.deniedForever;
      if (permission == LocationPermission.denied || permission == LocationPermission.unableToDetermine) {
        return LocationProblem.denied;
      }
      return null;
    } catch (_) {
      return LocationProblem.failed;
    }
  }

  @override
  Stream<void> get changes {
    try {
      return Geolocator.getServiceStatusStream().map((_) {});
    } catch (_) {
      return const Stream.empty();
    }
  }

  @override
  Future<void> openSettings(LocationProblem problem) async {
    if (problem == LocationProblem.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }
}
