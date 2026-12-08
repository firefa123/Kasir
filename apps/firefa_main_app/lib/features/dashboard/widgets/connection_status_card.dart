import 'package:flutter/material.dart';

import '../../modules/connection_monitor.dart';
import '../../modules/offline_sync_queue.dart';

/// Indikator koneksi: hijau = online, merah = mode offline, kuning = sedang sinkron.
class ConnectionStatusCard extends StatefulWidget {
  const ConnectionStatusCard({super.key, required this.outletId});

  final String outletId;

  @override
  State<ConnectionStatusCard> createState() => _ConnectionStatusCardState();
}

class _ConnectionStatusCardState extends State<ConnectionStatusCard> {
  final monitor = FirefaConnectionMonitor.instance;
  final queue = FirefaOfflineSyncQueue.instance;
  int? _previousSynced;

  @override
  void initState() {
    super.initState();
    monitor.start();
    monitor.addListener(_refresh);
    queue.addListener(_onQueueChanged);
    _previousSynced = _syncedCount();
  }

  @override
  void dispose() {
    monitor.removeListener(_refresh);
    queue.removeListener(_onQueueChanged);
    super.dispose();
  }

  int _syncedCount() => queue
      .entriesForOutlet(widget.outletId)
      .where((e) => e.status == FirefaSyncStatus.synced)
      .length;

  void _onQueueChanged() {
    final synced = _syncedCount();
    final previous = _previousSynced;
    _previousSynced = synced;
    if (previous != null && synced > previous) {
      monitor.markSynced(); // memanggil notifyListeners -> _refresh
    } else {
      _refresh();
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  String _time(DateTime? value) {
    if (value == null) return 'belum ada';
    final t = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final entries = queue.entriesForOutlet(widget.outletId);
    final syncing = entries.any((e) => e.status == FirefaSyncStatus.syncing);
    final pending = entries
        .where((e) =>
            e.status == FirefaSyncStatus.pending ||
            e.status == FirefaSyncStatus.failed)
        .length;
    final conflicts =
        entries.where((e) => e.status == FirefaSyncStatus.conflict).length;

    final FirefaConnectionState state = syncing
        ? FirefaConnectionState.syncing
        : monitor.online
            ? FirefaConnectionState.online
            : FirefaConnectionState.offline;
    final (Color color, String label, String hint) = switch (state) {
      FirefaConnectionState.online => (
          const Color(0xFF16A34A),
          'Online',
          'Terhubung ke cloud.',
        ),
      FirefaConnectionState.syncing => (
          const Color(0xFFF59E0B),
          'Menyinkronkan…',
          'Mengirim transaksi ke cloud.',
        ),
      FirefaConnectionState.offline => (
          const Color(0xFFDC2626),
          'Mode Offline',
          'Kasir tetap berjalan; transaksi disimpan lokal dan dikirim saat online.',
        ),
    };

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(color: color, fontWeight: FontWeight.bold)),
                Text(hint, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                const SizedBox(height: 4),
                Text(
                  'Sinkron terakhir: ${_time(monitor.lastSyncAt)} • '
                  'Pending: $pending'
                  '${conflicts > 0 ? ' • Konflik: $conflicts' : ''}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Periksa koneksi',
            icon: const Icon(Icons.refresh),
            onPressed: monitor.check,
          ),
        ],
      ),
    );
  }
}
