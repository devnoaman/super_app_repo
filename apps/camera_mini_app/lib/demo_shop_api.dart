import 'dart:convert';

import 'package:http/http.dart' as http;

/// Who receives the money; see `packages/super_app_payments/README.md`.
enum Settlement { direct, platform }

/// This mini app's own backend for the payment demo, played by
/// `tool/test_backends/payments_server` (`src/demo-shop.js`). It sets the
/// price and holds the merchant key; the mini app only gets an order id.
class DemoShopApi {
  DemoShopApi({http.Client? client}) : _http = client ?? http.Client();

  static const baseUrl = String.fromEnvironment(
    'PAYMENTS_API',
    defaultValue: 'http://localhost:8083',
  );

  final http.Client _http;

  /// The user comes from the page here because this is a demo. A real
  /// backend takes it from its own signed-in session.
  Future<String> createOrder(Settlement settlement, String userId) async {
    final url = Uri.parse('$baseUrl/demo-shop/orders').replace(
      queryParameters: {'settlement': settlement.name, 'user': userId},
    );
    return _decode(await _http.post(url), 201)['paymentId'] as String;
  }

  Future<DemoOrder> order(String paymentId) async {
    final url = Uri.parse('$baseUrl/demo-shop/orders/$paymentId');
    final json = _decode(await _http.get(url), 200);
    return DemoOrder(
      status: json['status'] as String,
      platformOwesShop: json['platformOwesShop'] as int,
      shopOwesPlatform: json['shopOwesPlatform'] as int,
    );
  }

  static Map<String, dynamic> _decode(http.Response response, int expected) {
    if (response.statusCode != expected) {
      throw http.ClientException('answered ${response.statusCode}');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }
}

/// What the backend knows, which is what counts.
class DemoOrder {
  const DemoOrder({
    required this.status,
    required this.platformOwesShop,
    required this.shopOwesPlatform,
  });

  final String status;
  final int platformOwesShop;
  final int shopOwesPlatform;
}
