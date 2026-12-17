import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class MarketplaceOrder {
  final String id, offerId, offerTitle;
  final int coinsCost;
  final String email, fullName, addressLine1;
  final String? addressLine2;
  final String city, state, country, postalCode;
  final String status;
  final String? trackingNumber;
  final DateTime createdAt;

  const MarketplaceOrder({
    required this.id,
    required this.offerId,
    required this.offerTitle,
    required this.coinsCost,
    required this.email,
    required this.fullName,
    required this.addressLine1,
    this.addressLine2,
    required this.city,
    required this.state,
    required this.country,
    required this.postalCode,
    this.status = 'pending',
    this.trackingNumber,
    required this.createdAt,
  });

  MarketplaceOrder copyWith({
    String? fullName,
    String? email,
    String? addressLine1,
    String? addressLine2,
    String? city,
    String? state,
    String? country,
    String? postalCode,
    String? trackingNumber,
    String? status,
  }) => MarketplaceOrder(
    id: id, offerId: offerId, offerTitle: offerTitle, coinsCost: coinsCost,
    createdAt: createdAt,
    fullName: fullName ?? this.fullName,
    email: email ?? this.email,
    addressLine1: addressLine1 ?? this.addressLine1,
    addressLine2: addressLine2 ?? this.addressLine2,
    city: city ?? this.city,
    state: state ?? this.state,
    country: country ?? this.country,
    postalCode: postalCode ?? this.postalCode,
    trackingNumber: trackingNumber ?? this.trackingNumber,
    status: status ?? this.status,
  );

  Map<String, dynamic> toJson() => {
        'id': id,
        'offerId': offerId,
        'offerTitle': offerTitle,
        'coinsCost': coinsCost,
        'email': email,
        'fullName': fullName,
        'addressLine1': addressLine1,
        'addressLine2': addressLine2,
        'city': city,
        'state': state,
        'country': country,
        'postalCode': postalCode,
        'status': status,
        'trackingNumber': trackingNumber,
        'createdAt': createdAt.toIso8601String(),
      };

  factory MarketplaceOrder.fromJson(Map<String, dynamic> j) => MarketplaceOrder(
        id: j['id'] as String,
        offerId: j['offerId'] as String,
        offerTitle: j['offerTitle'] as String,
        coinsCost: j['coinsCost'] as int,
        email: j['email'] as String,
        fullName: j['fullName'] as String? ?? '',
        addressLine1: j['addressLine1'] as String? ?? '',
        addressLine2: j['addressLine2'] as String?,
        city: j['city'] as String? ?? '',
        state: j['state'] as String? ?? '',
        country: j['country'] as String? ?? '',
        postalCode: j['postalCode'] as String? ?? '',
        status: j['status'] as String? ?? 'pending',
        trackingNumber: j['trackingNumber'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

class MarketplaceOrdersService {
  static final instance = MarketplaceOrdersService._();
  MarketplaceOrdersService._();

  static const _key = 'marketplace_orders_v1';

  static String newId() =>
      DateTime.now().millisecondsSinceEpoch.toRadixString(36);

  Future<List<MarketplaceOrder>> getOrders() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List;
    return [for (final m in list) MarketplaceOrder.fromJson(m as Map<String, dynamic>)];
  }

  Future<void> saveOrder(MarketplaceOrder order) async {
    final orders = await getOrders();
    orders.insert(0, order);
    final p = await SharedPreferences.getInstance();
    await p.setString(
        _key, jsonEncode([for (final o in orders) o.toJson()]));
  }

  Future<void> updateOrder(MarketplaceOrder updated) async {
    final orders = await getOrders();
    final idx = orders.indexWhere((o) => o.id == updated.id);
    if (idx < 0) return;
    orders[idx] = updated;
    final p = await SharedPreferences.getInstance();
    await p.setString(
        _key, jsonEncode([for (final o in orders) o.toJson()]));
  }
}
