import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'backend_client.dart';

enum FirefaConnectionState { online, offline, syncing }

/// Memeriksa ketersediaan backend (`/health/live`) secara berkala.
/// Offline berarti backend tidak terjangkau atau mode cloud tidak dikonfigurasi;
/// kasir tetap berjalan memakai data lokal.
class FirefaConnectionMonitor extends ChangeNotifier {
  FirefaConnectionMonitor._();
  static final FirefaConnectionMonitor instance = FirefaConnectionMonitor._();

  Timer? _timer;
  bool _online = false;
  bool _checking = false;
  DateTime? lastOnlineAt;
  DateTime? lastSyncAt;

  bool get online => _online;

  void start({Duration every = const Duration(seconds: 15)}) {
    if (_timer != null) return;
    unawaited(check());
    _timer = Timer.periodic(every, (_) => unawaited(check()));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void markSynced() {
    lastSyncAt = DateTime.now();
    notifyListeners();
  }

  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    var next = false;
    try {
      if (FirefaBackendConfig.isConfigured) {
        final base = FirefaBackendConfig.baseUrl.replaceAll(RegExp(r'/+$'), '');
        final response = await http
            .get(Uri.parse('$base/health/live'))
            .timeout(const Duration(seconds: 5));
        next = response.statusCode == 200;
      }
    } catch (_) {
      next = false;
    } finally {
      _checking = false;
    }
    if (next) lastOnlineAt = DateTime.now();
    if (next != _online || next) {
      _online = next;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
