import 'api_client.dart';

/// Read-only requests that need the server right now (Order Status, Route Productivity, Sales
/// Inquiries, ...). Writes go through the Outbox instead, so they survive having no connection.
/// [instance] is replaced in tests.
class OnlineApi {
  OnlineApi({ApiClient? client}) : _client = client;
  final ApiClient? _client;

  static OnlineApi instance = OnlineApi();

  Future<ApiEnvelope> get(String path, [Map<String, dynamic> query = const {}]) =>
      getEnvelope(_client ?? ApiClient.instance, path, query: query);

  Future<ApiEnvelope> post(String path, Map<String, dynamic> body) => postEnvelope(_client ?? ApiClient.instance, path, body);
}
