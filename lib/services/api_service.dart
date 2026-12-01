import 'package:dio/dio.dart';

import '../models/alert.dart';
import '../models/ml_metrics.dart';
import '../models/stats.dart';

/// All HTTP access to the FastAPI backend. No UI code, no secrets.
class ApiService {
  ApiService(this.baseUrl)
      : _dio = Dio(BaseOptions(
          baseUrl: '$baseUrl/api/v1',
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 25),
        )) {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (o, h) async {
        final t = await tokenProvider?.call();
        if (t != null) o.headers['Authorization'] = 'Bearer $t';
        h.next(o);
      },
      onError: (e, h) {
        if (e.response?.statusCode == 401) {
          onUnauthorized?.call();
        }
        h.next(e);
      },
    ));
  }

  final String baseUrl;
  final Dio _dio;
  /// Returns a fresh Firebase ID token (or null when signed out).
  Future<String?> Function()? tokenProvider;
  void Function()? onUnauthorized;

  static String errorMessage(Object e) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['detail'] != null) {
        final detail = d['detail'];
        return detail is String ? detail : detail.toString();
      }
      if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) {
        return 'Cannot reach the backend. Is it running?';
      }
      return e.message ?? 'Request failed';
    }
    return e.toString();
  }

  Future<Map<String, dynamic>> health() async => (await _dio.get('/health')).data as Map<String, dynamic>;

  Future<Stats> stats() async => Stats.fromJson((await _dio.get('/stats')).data as Map<String, dynamic>);

  Future<EngineStatus> status() async =>
      EngineStatus.fromJson((await _dio.get('/status')).data as Map<String, dynamic>);

  Future<MlMetrics?> mlMetrics() async {
    try {
      return MlMetrics((await _dio.get('/ml-metrics')).data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null; // not trained yet
      rethrow;
    }
  }

  Future<List<Alert>> mapMarkers() async {
    final r = await _dio.get('/map-markers');
    return (r.data['markers'] as List).map((e) => Alert.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<AlertPage> alerts({
    String? q,
    String? category,
    String? severity,
    String sortBy = 'timestamp',
    String order = 'desc',
    int page = 1,
    int size = 25,
  }) async {
    final r = await _dio.get('/alerts', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
      if (category != null) 'attack_cat': category,
      if (severity != null) 'severity': severity,
      'sort_by': sortBy,
      'order': order,
      'page': page,
      'size': size,
    });
    return AlertPage(
      (r.data['items'] as List).map((e) => Alert.fromJson(e as Map<String, dynamic>)).toList(),
      (r.data['total'] as num).toInt(),
    );
  }

  Future<void> startReplay(double speed, {bool loop = false}) =>
      _dio.post('/control/replay/start', data: {'speed': speed, 'loop': loop});
  Future<void> stopReplay() => _dio.post('/control/replay/stop');
  Future<void> startLive(String interface) => _dio.post('/control/live/start', data: {'interface': interface});
  Future<void> stopLive() => _dio.post('/control/live/stop');
}
