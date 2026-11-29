import 'package:flutter/foundation.dart';

import '../../core/formatting.dart';
import '../../core/location_service.dart';
import '../../core/offline_store.dart';
import '../../core/online_api.dart';
import '../../core/photo_service.dart';
import '../../core/outbox.dart';
import '../../core/safe_notifier.dart';
import '../auth/auth_state.dart';
import 'order_draft.dart';

enum CallStatus { ongoing, completed }

enum OrderStatus { none, submitted, queued, failed }

/// Call activities that are sent on their own (each through the Outbox).
enum CallActivity { payment, empties, salesReturn }

/// One sales order sent (or queued) in a call. A call can have several when
/// ORDER_MULTIPLE_PER_CALL is on, as in the old app; each goes to order/submit with its own
/// mobile_order_id and the server numbers them (batch "... - 1", "... - 2").
class SalesOrder {
  SalesOrder({
    required this.id,
    required this.draft,
    required this.status,
    required this.sentAt,
    this.message,
    this.batch,
    this.sapNumber,
  });

  /// The mobile_order_id sent with it.
  final String id;
  final OrderDraft draft;
  OrderStatus status;

  /// 'yyyy-MM-dd HH:mm:ss'
  final String sentAt;
  String? message;
  String? batch;

  /// The SAP sales document number, once SAP has the order. The outlet asks the salesperson for
  /// it, so it has to be visible on the phone. It arrives either in the submit response or, when
  /// SAP was unreachable at the time and the office pushed the order later, from
  /// [CallState.refreshSapNumbers].
  String? sapNumber;

  bool get isInSap => (sapNumber ?? '').isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'draft': draft.toJson(),
        'status': status.name,
        'sent_at': sentAt,
        'message': message,
        'batch': batch,
        'sap_number': sapNumber,
      };

  factory SalesOrder.fromJson(Map<String, dynamic> j) => SalesOrder(
        id: (j['id'] ?? '').toString(),
        draft: OrderDraft.fromJson(Map<String, dynamic>.from((j['draft'] ?? const {}) as Map)),
        status: OrderStatus.values.firstWhere((s) => s.name == j['status'], orElse: () => OrderStatus.queued),
        sentAt: (j['sent_at'] ?? '').toString(),
        message: j['message']?.toString(),
        batch: j['batch']?.toString(),
        sapNumber: (j['sap_number']?.toString().isEmpty ?? true) ? null : j['sap_number'].toString(),
      );
}

/// One customer's call today: the RN app's startAndEndRouteCall.customerStartCall entry plus that
/// call's outlet inventory and orders.
class CallRecord {
  CallRecord({
    required this.customerNumber,
    required this.status,
    required this.startTime,
    this.startLat = 0,
    this.startLng = 0,
    this.startAccuracyM,
    this.isInsideGeo,
    this.deviationM,
    this.photoId,
    this.photoPath,
    this.feedbackCode,
    this.feedbackDesc,
    this.endTime,
    this.outletInventoryDay,
    this.outletCounts,
    this.draft,
    this.draftError,
    List<SalesOrder>? orders,
    this.displayCheckId,
    this.displayScore,
    Set<String>? activities,
  })  : orders = orders ?? [],
        activities = activities ?? <String>{};

  final String customerNumber;
  CallStatus status;

  /// 'yyyy-MM-dd HH:mm:ss'
  final String startTime;
  final num startLat;
  final num startLng;

  /// Accuracy of the Start call fix in metres (null: started without a fix).
  final double? startAccuracyM;

  /// Geofence result at Start call: inside the radius, and metres from the customer's saved
  /// location (both null when either point was unknown).
  final bool? isInsideGeo;
  final double? deviationM;

  /// The Start call photo: its upload id and where the camera saved it (null: no photo).
  final String? photoId;
  final String? photoPath;

  /// The no-order reason given at End call (Feedback screen).
  String? feedbackCode;
  String? feedbackDesc;
  String? endTime;

  /// 'yyyy-MM-dd' of the last outlet inventory save -- Add Order needs today's.
  String? outletInventoryDay;

  /// The counted outlet inventory, {'fulls': [...], 'empties': [...]} rows of
  /// {sap_number, description, case_config, unit_price, quantity}.
  Map<String, dynamic>? outletCounts;
  /// The order being taken now (null: none in progress).
  OrderDraft? draft;

  /// Why the server refused the last submit of [draft] (it stays here to be fixed and sent again).
  String? draftError;

  /// The orders sent (or queued) in this call, oldest first.
  final List<SalesOrder> orders;

  /// The product display check sent in this call (DISPLAY_CHECK_ENABLED): its upload id and the
  /// checklist score in percent (null: no checklist).
  String? displayCheckId;
  double? displayScore;

  bool get displayCheckDone => displayCheckId != null;

  /// Other activities sent in this call ([CallActivity] names) -- the check marks on the tiles.
  final Set<String> activities;

  bool get hasOrder => orders.isNotEmpty;

  /// The status shown for the call: a refused draft first, otherwise the last order's.
  OrderStatus get orderStatus => draftError != null
      ? OrderStatus.failed
      : orders.isEmpty
          ? OrderStatus.none
          : orders.last.status;

  String? get orderMessage => draftError ?? (orders.isEmpty ? null : orders.last.message);

  /// The server's batch of the last order (sent with end-call).
  String? get batch {
    for (final o in orders.reversed) {
      if (o.batch != null) return o.batch;
    }
    return null;
  }

  num get ordersTotal => orders.fold<num>(0, (t, o) => t + o.draft.totalEstimated);

  /// Ended without an order, with a no-order reason.
  bool get hasFeedback => (feedbackCode ?? '').isNotEmpty;

  Map<String, dynamic> toJson() => {
        'customer_number': customerNumber,
        'status': status.name,
        'start_time': startTime,
        'start_lat': startLat,
        'start_lng': startLng,
        'start_accuracy_m': startAccuracyM,
        'is_inside_geo': isInsideGeo,
        'deviation_m': deviationM,
        'photo_id': photoId,
        'photo_path': photoPath,
        'feedback_code': feedbackCode,
        'feedback_desc': feedbackDesc,
        'end_time': endTime,
        'outlet_inventory_day': outletInventoryDay,
        'outlet_counts': outletCounts,
        'draft': draft?.toJson(),
        'draft_error': draftError,
        'orders': [for (final o in orders) o.toJson()],
        'display_check_id': displayCheckId,
        'display_score': displayScore,
        'activities': activities.toList(),
      };

  factory CallRecord.fromJson(Map<String, dynamic> j) {
    final draft = j['draft'] is Map ? OrderDraft.fromJson(Map<String, dynamic>.from(j['draft'] as Map)) : null;
    final orders = <SalesOrder>[
      if (j['orders'] is List)
        for (final o in (j['orders'] as List).whereType<Map>()) SalesOrder.fromJson(Map<String, dynamic>.from(o)),
    ];
    // Saved by an earlier version: one order per call, kept in draft + order_status.
    final legacy = j['order_status']?.toString();
    var keepDraft = draft;
    String? draftError = j['draft_error']?.toString();
    if (j['orders'] == null && draft != null && (legacy == 'submitted' || legacy == 'queued')) {
      orders.add(SalesOrder(
        id: '',
        draft: draft,
        status: legacy == 'submitted' ? OrderStatus.submitted : OrderStatus.queued,
        sentAt: (j['end_time'] ?? j['start_time'] ?? '').toString(),
        message: j['order_message']?.toString(),
        batch: j['batch']?.toString(),
      ));
      keepDraft = null;
    } else if (j['orders'] == null && legacy == 'failed') {
      draftError = j['order_message']?.toString() ?? 'Not accepted';
    }
    return CallRecord(
        customerNumber: (j['customer_number'] ?? '').toString(),
        status: j['status'] == CallStatus.completed.name ? CallStatus.completed : CallStatus.ongoing,
        startTime: (j['start_time'] ?? '').toString(),
        startLat: asNum(j['start_lat']) ?? 0,
        startLng: asNum(j['start_lng']) ?? 0,
        startAccuracyM: asNum(j['start_accuracy_m'])?.toDouble(),
        isInsideGeo: j['is_inside_geo'] is bool ? j['is_inside_geo'] as bool : null,
        deviationM: asNum(j['deviation_m'])?.toDouble(),
        photoId: j['photo_id']?.toString(),
        photoPath: j['photo_path']?.toString(),
        feedbackCode: j['feedback_code']?.toString(),
        feedbackDesc: j['feedback_desc']?.toString(),
        endTime: j['end_time']?.toString(),
        outletInventoryDay: j['outlet_inventory_day']?.toString(),
        outletCounts: j['outlet_counts'] is Map ? Map<String, dynamic>.from(j['outlet_counts'] as Map) : null,
        draft: keepDraft,
        draftError: draftError,
        orders: orders,
        displayCheckId: j['display_check_id']?.toString(),
        displayScore: asNum(j['display_score'])?.toDouble(),
        activities: {if (j['activities'] is List) ...(j['activities'] as List).map((e) => e.toString())},
      );
  }
}

/// Today's calls -- start, outlet inventory, the order, submit, end -- saved on the phone so the
/// day survives an app restart, and sent to the server through the [Outbox] (works offline).
class CallState extends ChangeNotifier with SafeNotifier {
  CallState({required AuthState auth, required Outbox outbox, OfflineStore? store, DateTime Function()? clock})
      : _auth = auth,
        _outbox = outbox,
        _store = store ?? FileOfflineStore.instance,
        _clock = clock ?? DateTime.now;

  final AuthState _auth;
  final Outbox _outbox;
  final OfflineStore _store;
  final DateTime Function() _clock;

  final Map<String, CallRecord> calls = {};

  String get _today => dayKey(_clock());

  Future<void> load() async {
    final doc = await _store.read(OfflineDocs.calls);
    calls.clear();
    if (doc != null && doc['employee_id'] == _auth.user?.employeeId && doc['day'] == _today && doc['calls'] is Map) {
      (doc['calls'] as Map).forEach((key, value) {
        if (value is Map) calls[key.toString()] = CallRecord.fromJson(Map<String, dynamic>.from(value));
      });
    }
    notifyListeners();
  }

  CallRecord? record(String customerNumber) => calls[customerNumber];

  /// The customer whose call is ongoing, if any (only one at a time).
  String? get ongoingCustomer {
    for (final c in calls.values) {
      if (c.status == CallStatus.ongoing) return c.customerNumber;
    }
    return null;
  }

  bool isOngoing(String customerNumber) => calls[customerNumber]?.status == CallStatus.ongoing;
  bool isCompleted(String customerNumber) => calls[customerNumber]?.status == CallStatus.completed;

  /// Start Call -- refused while another customer's call is ongoing (the RN button is disabled).
  /// Nothing is sent to the server at the start; the time, place ([fix]) and geofence result go
  /// with the order. The screen gets the fix and checks the geofence first (see call_rules.dart).
  ///
  /// With a [photo] (START_CALL_PHOTO_REQUIRED), the photo is uploaded in the background
  /// (route/start-call-photo, queued when offline); [routeCall] gives its control/item/call date.
  Future<bool> startCall(String customerNumber,
      {GeoFix? fix, bool? isInsideGeo, double? deviationM, CapturedPhoto? photo, Map<String, dynamic>? routeCall}) async {
    final other = ongoingCustomer;
    if (other != null && other != customerNumber) return false;
    final now = _clock();
    final photoId = photo == null
        ? null
        : '${_auth.user?.employeeId ?? ''}_${customerNumber}_${now.microsecondsSinceEpoch.toRadixString(36)}';
    calls[customerNumber] = CallRecord(
      customerNumber: customerNumber,
      status: CallStatus.ongoing,
      startTime: endRouteDate(_clock()),
      startLat: fix?.lat ?? 0,
      startLng: fix?.lng ?? 0,
      startAccuracyM: fix?.accuracyM,
      isInsideGeo: isInsideGeo,
      deviationM: deviationM,
      photoId: photoId,
      photoPath: photo?.path,
    );
    await _save();
    if (photo != null) {
      final call = routeCall ?? const {};
      lastPhotoUpload = _outbox.send('Start call photo', '/api/v1/route/start-call-photo', {
        'mobile_photo_id': photoId,
        'employee_id': _auth.user?.employeeId,
        'customer_number': customerNumber,
        'control_number': call['control_number'],
        'item_number': call['item_number'],
        'call_date': call['call_date'],
        'taken_at': endRouteDate(photo.takenAt),
        'lat': fix?.lat,
        'lng': fix?.lng,
        'photo': photo.dataUrl,
      });
    }
    return true;
  }

  /// The background upload of the last Start call photo (for tests and the call screen).
  Future<OutboxResult>? lastPhotoUpload;

  /// End call without an order: sends the no-order reason (route/feedback, queued when offline)
  /// as the RN app's Feedback screen does, and ends the call. No end-call is sent.
  Future<OutboxResult?> submitFeedback({
    required Map<String, dynamic> routeCall,
    required String reasonCode,
    required String reasonDesc,
    GeoFix? endFix,
  }) async {
    final customerNumber = (routeCall['customer_number'] ?? '').toString();
    final r = calls[customerNumber];
    if (r == null) return null;
    final now = _clock();
    final result = await _outbox.send('Feedback', '/api/v1/route/feedback', {
      'employee_id': _auth.user?.employeeId,
      'control_number': routeCall['control_number'],
      'customer_number': customerNumber,
      'item_number': routeCall['item_number'],
      'call_date': routeCall['call_date'] ?? endRouteDate(now, withTime: false),
      'reason_code': reasonCode,
      'reason_desc': reasonDesc,
      'time_stamp': endRouteDate(now),
      'shipping_address': routeCall['address'],
      'starttime': r.startTime,
      'start_lat': r.startLat,
      'start_lng': r.startLng,
      'endtime': endRouteDate(now),
      'end_lat': endFix?.lat ?? 0,
      'end_lng': endFix?.lng ?? 0,
      'is_inside_geo': r.isInsideGeo,
      'deviation_in_meters': r.deviationM,
      'mobile_order_id': '${now.toUtc().toIso8601String()}_${now.microsecondsSinceEpoch.toRadixString(36)}',
    });
    r.feedbackCode = reasonCode;
    r.feedbackDesc = reasonDesc;
    r.status = CallStatus.completed;
    r.endTime = endRouteDate(now);
    await _save();
    return result;
  }

  /// Sends the product display check (route/display-check, queued when offline): the shelf
  /// photos, the ticked checklist and remarks, against [standardId] (null: no standard).
  Future<OutboxResult?> submitDisplayCheck({
    required Map<String, dynamic> routeCall,
    required List<CapturedPhoto> photos,
    required Map<String, bool> answers,
    int? standardId,
    String? standardName,
    String remarks = '',
    GeoFix? fix,
  }) async {
    final customerNumber = (routeCall['customer_number'] ?? '').toString();
    final r = calls[customerNumber];
    if (r == null) return null;
    final now = _clock();
    final id = '${_auth.user?.employeeId ?? ''}_${customerNumber}_d${now.microsecondsSinceEpoch.toRadixString(36)}';
    final ticked = answers.values.where((v) => v).length;
    final result = await _outbox.send('Product display', '/api/v1/route/display-check', {
      'mobile_check_id': id,
      'standard_id': standardId,
      'standard_name': standardName,
      'employee_id': _auth.user?.employeeId,
      'customer_number': customerNumber,
      'control_number': routeCall['control_number'],
      'item_number': routeCall['item_number'],
      'call_date': routeCall['call_date'],
      'checked_at': endRouteDate(now),
      'lat': fix?.lat,
      'lng': fix?.lng,
      'answers': [for (final e in answers.entries) {'item': e.key, 'ok': e.value}],
      'remarks': remarks,
      'photos': [for (final p in photos) p.dataUrl],
    });
    if (result.queued || result.envelope.isSuccess) {
      r.displayCheckId = id;
      r.displayScore = answers.isEmpty ? null : 100 * ticked / answers.length;
      await _save();
    }
    return result;
  }

  /// Sends one of the other call activities (payment collection, empties pullout, sales return)
  /// through the Outbox and marks it done in this call when it was sent or queued.
  Future<OutboxResult?> sendActivity(String customerNumber, CallActivity activity, String kind, String path,
      Map<String, dynamic> body) async {
    final r = calls[customerNumber];
    if (r == null) return null;
    final result = await _outbox.send(kind, path, body);
    if (result.queued || result.envelope.isSuccess) {
      r.activities.add(activity.name);
      await _save();
    }
    return result;
  }

  bool activityDone(String customerNumber, CallActivity activity) =>
      calls[customerNumber]?.activities.contains(activity.name) ?? false;

  /// Cancel Call is allowed until the order is signed or today's outlet inventory is saved.
  bool canCancel(String customerNumber) {
    final r = calls[customerNumber];
    if (r == null || r.status != CallStatus.ongoing) return false;
    return !r.hasOrder &&
        r.draftError == null &&
        r.outletInventoryDay != _today &&
        !r.displayCheckDone &&
        r.activities.isEmpty;
  }

  Future<void> cancelCall(String customerNumber) async {
    if (!canCancel(customerNumber)) return;
    calls.remove(customerNumber);
    await _save();
  }

  bool outletInventoryDoneToday(String customerNumber) => calls[customerNumber]?.outletInventoryDay == _today;

  /// Saves the outlet inventory count; changed/added SKUs go to the server
  /// (outlet-inventory/sku/addNew), queued when offline. Returns null when nothing changed.
  Future<OutboxResult?> saveOutletInventory({
    required Map<String, dynamic> routeCall,
    required Map<String, dynamic> counts,
    required List<Map<String, dynamic>> productData,
    required List<Map<String, dynamic>> productDeleted,
  }) async {
    final customerNumber = (routeCall['customer_number'] ?? '').toString();
    final r = calls[customerNumber];
    if (r == null) return null;
    r.outletInventoryDay = _today;
    r.outletCounts = counts;
    await _save();
    if (productData.isEmpty && productDeleted.isEmpty) return null;
    return _outbox.send('Outlet inventory', '/api/v1/outlet-inventory/sku/addNew', {
      'customer_data': [
        {
          'customer_number': customerNumber,
          'employee_id': _auth.user?.employeeId,
          'sales_route': routeCall['sales_route'],
          'sales_office': routeCall['sales_office'],
          'control_number': routeCall['control_number'],
          'item_number': routeCall['item_number'],
          'call_date': routeCall['call_date'],
          'inventory_date_time': endRouteDate(_clock()),
          'product_data': productData,
          'product_deleted': productDeleted,
        }
      ],
    });
  }

  /// Whether another sales order can be started in this call: the first always can; more only
  /// with ORDER_MULTIPLE_PER_CALL on, up to ORDER_MAX_PER_CALL (0 = no limit). Returns why not.
  String? newOrderBlockedReason(String customerNumber, {required bool multipleAllowed, required int maxPerCall}) {
    final r = calls[customerNumber];
    if (r == null || r.draft != null || r.orders.isEmpty) return null;
    if (!multipleAllowed) return 'An order was already sent for this call. Only one sales order per call is allowed.';
    if (maxPerCall > 0 && r.orders.length >= maxPerCall) {
      return 'This call already has ${r.orders.length} sales orders, the most allowed per call.';
    }
    return null;
  }

  /// Drops the order being taken (not sent yet).
  Future<void> discardDraft(String customerNumber) async {
    final r = calls[customerNumber];
    if (r == null) return;
    r.draft = null;
    r.draftError = null;
    await _save();
  }

  /// The order being taken for this call, created with the RN defaults on first use: the first
  /// ship-to, the sales office matching the customer's delivering plant, delivery in 2-3 days.
  /// After an order is sent the next one starts fresh.
  OrderDraft draftFor(String customerNumber, {required Map<String, dynamic> routeCall, required List<ShipTo> shipTos,
      required List<Map<String, dynamic>> salesOffices}) {
    final r = calls[customerNumber]!;
    if (r.draft != null) return r.draft!;
    final plant = (routeCall['delivering_plant'] ?? '').toString();
    String? office;
    for (final o in salesOffices) {
      if ((o['sap_officeId'] ?? '').toString() == plant) office = plant;
    }
    r.draft = OrderDraft(
      shipToAddress: shipTos.isNotEmpty ? shipTos.first.address : null,
      shipToPartner: shipTos.isNotEmpty ? shipTos.first.partnerNumber : null,
      distributionCenter: office,
      deliveringPlant: office,
      deliveryDate: OrderDraft.defaultDeliveryDate(_clock()),
    );
    return r.draft!;
  }

  /// Saves the draft after the screens change it.
  Future<void> draftChanged() async {
    await _save();
  }

  /// Sends the signed order (order/submit), queued when offline. Once sent (or queued) it moves
  /// to [CallRecord.orders] and the next order starts from a new draft. A server rejection keeps
  /// the draft with [CallRecord.draftError] so it can be fixed and submitted again.
  Future<OutboxResult> submitOrder({
    required Map<String, dynamic> routeCall,
    required String creditTerm,
    required String signature,
    required String remarks,
    GeoFix? endFix,
  }) async {
    final customerNumber = (routeCall['customer_number'] ?? '').toString();
    final r = calls[customerNumber]!;
    final now = _clock();
    final draft = r.draft!;
    final mobileOrderId =
        '${now.toUtc().toIso8601String()}_${now.microsecondsSinceEpoch.toRadixString(36)}_${r.orders.length + 1}';
    final payload = draft.submitPayload(
      employeeId: _auth.user?.employeeId ?? '',
      routeCall: routeCall,
      creditTerm: creditTerm,
      startTime: r.startTime,
      startLat: r.startLat,
      startLng: r.startLng,
      endTime: endRouteDate(now),
      endLat: endFix?.lat ?? 0,
      endLng: endFix?.lng ?? 0,
      signature: signature,
      remarks: remarks,
      mobileOrderId: mobileOrderId,
      isInsideGeo: r.isInsideGeo,
      deviationInMeters: r.deviationM,
    );
    final result = await _outbox.send('Order', '/api/v1/order/submit', payload);
    if (result.queued || result.envelope.isSuccess) {
      final order = SalesOrder(
        id: mobileOrderId,
        draft: draft,
        status: result.queued ? OrderStatus.queued : OrderStatus.submitted,
        sentAt: endRouteDate(now),
      );
      if (result.queued) {
        order.message = 'No connection -- the order is saved on the phone and will be sent automatically.';
      } else {
        final request = result.envelope.data is Map ? (result.envelope.data as Map)['request'] : null;
        final sap = request is Map ? request['sap_response'] : null;
        final sapOk = request is! Map || request['sap_success'] != false;
        order.batch = request is Map ? request['batch']?.toString() : null;
        final sapText = sap?.toString() ?? '';
        if (sapOk && sapText.isNotEmpty) {
          // On success the backend returns the SAP document number itself.
          order.sapNumber = sapText;
          order.message = 'Order submitted. SAP order $sapText.';
        } else if (sapOk) {
          order.message = 'Order submitted.';
        } else {
          // Saved either way -- the office can push it to SAP from the portal.
          order.message = 'Order submitted. Not in SAP yet: $sapText';
        }
      }
      r.orders.add(order);
      r.draft = null;
      r.draftError = null;
    } else {
      r.draftError = result.envelope.message.isEmpty ? 'The server did not accept the order.' : result.envelope.message;
    }
    await _save();
    return result;
  }

  /// Asks the server for the SAP document number of the orders on this phone that don't have one
  /// yet, and keeps whatever has arrived since.
  ///
  /// An order submitted while SAP was unreachable is saved without a number; the office pushes it
  /// from the portal later. Without this the salesperson would never see the number for those
  /// orders, and the outlet asks for it. Safe to call whenever a screen showing orders opens:
  /// orders that already have a number are not asked about, and no connection is not an error.
  Future<bool> refreshSapNumbers() async {
    final waiting = <String>[
      for (final call in calls.values)
        for (final order in call.orders)
          if (!order.isInSap && order.status == OrderStatus.submitted && order.id.isNotEmpty) order.id,
    ];
    if (waiting.isEmpty) return false;
    final envelope = await OnlineApi.instance.post('/api/v1/order/sap-status', {'mobile_order_ids': waiting});
    if (!envelope.isSuccess) return false;
    final data = envelope.data;
    final list = data is Map ? data['orders'] : null;
    if (list is! List) return false;

    final numbers = <String, String>{};
    for (final row in list) {
      if (row is! Map) continue;
      final id = (row['mobile_order_id'] ?? '').toString();
      final number = (row['sales_order_num'] ?? '').toString().trim();
      if (id.isNotEmpty && number.isNotEmpty) numbers[id] = number;
    }
    if (numbers.isEmpty) return false;

    var changed = false;
    for (final call in calls.values) {
      for (final order in call.orders) {
        final number = numbers[order.id];
        if (number != null && !order.isInSap) {
          order.sapNumber = number;
          order.message = 'Order submitted. SAP order $number.';
          changed = true;
        }
      }
    }
    if (changed) await _save();
    return changed;
  }

  /// End Call. With an order, sends route/end-call (queued when offline), as the RN app does. A
  /// call without an order goes through the Feedback screen instead (submitFeedback), which is
  /// what the RN app does: a no-order reason to route/feedback and no end-call.
  Future<OutboxResult?> endCall(Map<String, dynamic> routeCall, {GeoFix? endFix}) async {
    final customerNumber = (routeCall['customer_number'] ?? '').toString();
    final r = calls[customerNumber];
    if (r == null) return null;
    final now = _clock();
    OutboxResult? result;
    if (r.hasOrder) {
      result = await _outbox.send('End call', '/api/v1/route/end-call', {
        'employee_id': _auth.user?.employeeId,
        'call_date': endRouteDate(now),
        'control_number': routeCall['control_number'],
        'customer_number': customerNumber,
        'sequence_number': routeCall['item_number'],
        'endtime': endRouteDate(now),
        'end_lat': endFix?.lat ?? 0,
        'end_lng': endFix?.lng ?? 0,
        if (r.batch != null) 'batch': r.batch,
      });
    }
    r.status = CallStatus.completed;
    r.endTime = endRouteDate(now);
    await _save();
    return result;
  }

  Future<void> _save() async {
    await _store.write(OfflineDocs.calls, {
      'employee_id': _auth.user?.employeeId,
      'day': _today,
      'calls': {for (final e in calls.entries) e.key: e.value.toJson()},
    });
    notifyListeners();
  }
}
