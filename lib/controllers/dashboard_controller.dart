import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/alert.dart';
import '../models/ml_metrics.dart';
import '../models/stats.dart';
import '../services/api_service.dart';
import '../services/ws_service.dart';
import 'auth_controller.dart';

class DashboardState {
  const DashboardState({
    this.stats,
    this.metrics,
    this.metricsMissing = false,
    this.markers = const [],
    this.recent = const [],
    this.status,
    this.wsConnected = false,
    this.loading = true,
    this.error,
    this.notice,
  });

  final Stats? stats;
  final MlMetrics? metrics;
  final bool metricsMissing;
  final List<Alert> markers; // geolocated alerts only (from backend)
  final List<Alert> recent;
  final EngineStatus? status;
  final bool wsConnected, loading;
  final String? error, notice;

  DashboardState copyWith({
    Stats? stats,
    MlMetrics? metrics,
    bool? metricsMissing,
    List<Alert>? markers,
    List<Alert>? recent,
    EngineStatus? status,
    bool? wsConnected,
    bool? loading,
    String? error,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
  }) =>
      DashboardState(
        stats: stats ?? this.stats,
        metrics: metrics ?? this.metrics,
        metricsMissing: metricsMissing ?? this.metricsMissing,
        markers: markers ?? this.markers,
        recent: recent ?? this.recent,
        status: status ?? this.status,
        wsConnected: wsConnected ?? this.wsConnected,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        notice: clearNotice ? null : (notice ?? this.notice),
      );
}

class DashboardController extends StateNotifier<DashboardState> {
  DashboardController(this._api, this._ws) : super(const DashboardState()) {
    _init();
  }

  final ApiService _api;
  final WsService _ws;
  Timer? _statsDebounce;
  Timer? _markersTimer;
  bool _markersDirty = false;

  Future<void> _init() async {
    _ws.onConnection = (bool c) {
      if (mounted) state = state.copyWith(wsConnected: c);
    };
    _ws.onEvent = _onEvent;
    final tokenProvider = _api.tokenProvider;
    if (tokenProvider != null) _ws.connect(tokenProvider);
    await refreshAll();
    // Markers are refreshed at most every few seconds when new geolocated alerts arrive.
    _markersTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_markersDirty) {
        _markersDirty = false;
        _loadMarkers();
      }
    });
  }

  Future<void> refreshAll() async {
    try {
      final results = await Future.wait([_api.stats(), _api.mlMetrics(), _api.mapMarkers(), _api.status(), _api.alerts(size: 30)]);
      if (!mounted) return;
      final metrics = results[1] as MlMetrics?;
      state = state.copyWith(
        stats: results[0] as Stats,
        metrics: metrics,
        metricsMissing: metrics == null,
        markers: results[2] as List<Alert>,
        status: results[3] as EngineStatus,
        recent: (results[4] as AlertPage).items,
        loading: false,
        clearError: true,
      );
    } catch (e) {
      if (mounted) state = state.copyWith(loading: false, error: ApiService.errorMessage(e));
    }
  }

  void _onEvent(Map<String, dynamic> e) {
    if (!mounted) return;
    switch (e['type']) {
      case 'alert':
        final a = Alert.fromJson(e['data'] as Map<String, dynamic>);
        final recent = [a, ...state.recent];
        state = state.copyWith(recent: recent.length > 30 ? recent.sublist(0, 30) : recent);
        if (a.hasLocation) _markersDirty = true;
        break;
      case 'stats_updated':
        _statsDebounce?.cancel();
        _statsDebounce = Timer(const Duration(milliseconds: 400), _loadStats);
        break;
      case 'status':
        state = state.copyWith(status: EngineStatus.fromJson(e['data'] as Map<String, dynamic>));
        break;
      case 'error':
        state = state.copyWith(error: e['data'].toString());
        break;
    }
  }

  Future<void> _loadStats() async {
    try {
      final s = await _api.stats();
      if (mounted) state = state.copyWith(stats: s, clearError: true);
    } catch (_) {}
  }

  Future<void> _loadMarkers() async {
    try {
      final m = await _api.mapMarkers();
      if (mounted) state = state.copyWith(markers: m);
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      state = state.copyWith(clearError: true);
    } catch (e) {
      state = state.copyWith(error: ApiService.errorMessage(e));
    }
  }

  Future<void> startReplay(double speed) => _run(() => _api.startReplay(speed));
  Future<void> stopReplay() => _run(_api.stopReplay);
  Future<void> startLive(String iface) => _run(() => _api.startLive(iface));
  Future<void> stopLive() => _run(_api.stopLive);
  void dismissError() => state = state.copyWith(clearError: true);

  @override
  void dispose() {
    _statsDebounce?.cancel();
    _markersTimer?.cancel();
    _ws.onEvent = null;
    _ws.onConnection = null;
    _ws.close();
    super.dispose();
  }
}

final dashboardControllerProvider =
    StateNotifierProvider.autoDispose<DashboardController, DashboardState>((ref) {
  return DashboardController(ref.read(apiServiceProvider), ref.read(wsServiceProvider));
});
