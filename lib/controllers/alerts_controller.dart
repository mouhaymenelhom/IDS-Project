import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/alert.dart';
import '../services/api_service.dart';
import 'auth_controller.dart';

class AlertsState {
  const AlertsState({
    this.items = const [],
    this.total = 0,
    this.page = 1,
    this.query = '',
    this.category,
    this.severity,
    this.sortBy = 'timestamp',
    this.descending = true,
    this.loading = false,
    this.error,
    this.selected,
  });

  static const pageSize = 25;
  final List<Alert> items;
  final int total, page;
  final String query;
  final String? category, severity;
  final String sortBy;
  final bool descending, loading;
  final String? error;
  final Alert? selected;

  int get pages => total == 0 ? 1 : ((total + pageSize - 1) ~/ pageSize);
}

class AlertsController extends StateNotifier<AlertsState> {
  AlertsController(this._api) : super(const AlertsState()) {
    load();
  }

  final ApiService _api;
  int _seq = 0; // drops out-of-order responses

  AlertsState _with({
    List<Alert>? items,
    int? total,
    int? page,
    String? query,
    Object? category = _keep,
    Object? severity = _keep,
    String? sortBy,
    bool? descending,
    bool? loading,
    String? error,
    Object? selected = _keep,
  }) =>
      AlertsState(
        items: items ?? state.items,
        total: total ?? state.total,
        page: page ?? state.page,
        query: query ?? state.query,
        category: identical(category, _keep) ? state.category : category as String?,
        severity: identical(severity, _keep) ? state.severity : severity as String?,
        sortBy: sortBy ?? state.sortBy,
        descending: descending ?? state.descending,
        loading: loading ?? state.loading,
        error: error,
        selected: identical(selected, _keep) ? state.selected : selected as Alert?,
      );

  static const Object _keep = Object();

  Future<void> load() async {
    final seq = ++_seq;
    state = _with(loading: true);
    try {
      final r = await _api.alerts(
        q: state.query,
        category: state.category,
        severity: state.severity,
        sortBy: state.sortBy,
        order: state.descending ? 'desc' : 'asc',
        page: state.page,
        size: AlertsState.pageSize,
      );
      if (seq != _seq || !mounted) return;
      state = _with(items: r.items, total: r.total, loading: false);
    } catch (e) {
      if (seq != _seq || !mounted) return;
      state = _with(loading: false, error: ApiService.errorMessage(e));
    }
  }

  void setQuery(String q) {
    state = _with(query: q, page: 1);
    load();
  }

  void setCategory(String? c) {
    state = _with(category: c, page: 1);
    load();
  }

  void setSeverity(String? s) {
    state = _with(severity: s, page: 1);
    load();
  }

  void setSort(String sortBy) {
    state = _with(sortBy: sortBy, page: 1);
    load();
  }

  void toggleOrder() {
    state = _with(descending: !state.descending, page: 1);
    load();
  }

  void setPage(int p) {
    state = _with(page: p.clamp(1, state.pages));
    load();
  }

  void select(Alert? a) => state = _with(selected: a);
}

final alertsControllerProvider = StateNotifierProvider.autoDispose<AlertsController, AlertsState>(
  (ref) => AlertsController(ref.read(apiServiceProvider)),
);
