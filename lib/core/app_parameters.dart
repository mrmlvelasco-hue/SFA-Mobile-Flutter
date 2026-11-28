/// The backend's system parameters for the app (group SALES_AGENT, GET /api/v1/system-parameters),
/// with the same defaults as the backend, so the app behaves sensibly before the first fetch and
/// offline. Edited in the backend (admin portal / `manage.py params set`).
class AppParameters {
  const AppParameters([this.values = const {}]);

  final Map<String, dynamic> values;

  static const AppParameters defaults = AppParameters();

  bool _bool(String code, bool fallback) {
    final v = values[code];
    if (v is bool) return v;
    if (v is String) return v.toLowerCase() == 'true';
    return fallback;
  }

  int _int(String code, int fallback) {
    final v = values[code];
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  String _string(String code, String fallback) {
    final v = values[code];
    return v is String ? v : fallback;
  }

  /// TILES (only provider the app draws for now).
  String get mapProvider => _string('LOCATION_MAP_PROVIDER', 'TILES');

  /// Tile URL with {z}/{x}/{y}; empty = no background map (pins only).
  String get mapTileUrl => _string('LOCATION_MAP_TILE_URL', '').trim();

  /// 256 or 512.
  int get mapTileSize => _int('LOCATION_MAP_TILE_SIZE', 512) == 256 ? 256 : 512;

  String get mapAttribution => _string('LOCATION_MAP_ATTRIBUTION', '© MapTiler © OpenStreetMap contributors');

  double get mapDefaultZoom => _int('LOCATION_MAP_DEFAULT_ZOOM', 16).clamp(3, 19).toDouble();

  bool get geofenceEnabled => _bool('LOCATION_GEOFENCE_ENABLED', false);

  int get geofenceRadiusM => _int('LOCATION_GEOFENCE_RADIUS_M', 100);

  bool get geofenceAllowNoCustomerGeo => _bool('LOCATION_GEOFENCE_ALLOW_NO_CUSTOMER_GEO', true);

  int get maxAccuracyM => _int('LOCATION_MAX_ACCURACY_M', 100);

  Duration get fixTimeout => Duration(seconds: _int('LOCATION_FIX_TIMEOUT_SECONDS', 20).clamp(5, 120).toInt());

  Duration get fixMaxAge => Duration(seconds: _int('LOCATION_FIX_MAX_AGE_SECONDS', 120).clamp(0, 3600).toInt());

  /// The app needs location on and allowed the whole time it runs (blocking screen otherwise).
  bool get gpsRequired => _bool('LOCATION_GPS_REQUIRED', true);

  /// ORDER_CREDIT_CHECK_ENABLED: credit customers are checked against credit balance / Allowed OCL.
  bool get creditCheckEnabled => _bool('ORDER_CREDIT_CHECK_ENABLED', true);

  /// ORDER_MULTIPLE_PER_CALL: more than one sales order can be created in one call (old app: yes).
  bool get multipleOrdersPerCall => _bool('ORDER_MULTIPLE_PER_CALL', true);

  /// ORDER_MAX_PER_CALL: the most orders in one call (0 = no limit).
  int get maxOrdersPerCall => _int('ORDER_MAX_PER_CALL', 0).clamp(0, 99).toInt();

  /// DISPLAY_CHECK_ENABLED: the Product display activity (photos of the shelf vs the standard).
  bool get displayCheckEnabled => _bool('DISPLAY_CHECK_ENABLED', false);

  /// DISPLAY_CHECK_REQUIRED: End call needs the product display check done first.
  bool get displayCheckRequired => _bool('DISPLAY_CHECK_REQUIRED', false);

  int get displayCheckMinPhotos => _int('DISPLAY_CHECK_MIN_PHOTOS', 1).clamp(1, 10).toInt();

  int get displayCheckMaxPhotos => _int('DISPLAY_CHECK_MAX_PHOTOS', 3).clamp(1, 10).toInt();

  /// Start call asks for a photo of the outlet first.
  bool get startCallPhotoRequired => _bool('START_CALL_PHOTO_REQUIRED', true);

  int get startCallPhotoMaxSizePx => _int('START_CALL_PHOTO_MAX_SIZE_PX', 1280).clamp(480, 2560).toInt();

  int get startCallPhotoQuality => _int('START_CALL_PHOTO_QUALITY', 70).clamp(30, 100).toInt();
}
