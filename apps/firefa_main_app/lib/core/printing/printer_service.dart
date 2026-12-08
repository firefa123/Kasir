import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

class FirefaBluetoothDevice {
  const FirefaBluetoothDevice({required this.name, required this.address});

  final String name;
  final String address;
}

class FirefaPrinterException implements Exception {
  const FirefaPrinterException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Mengirim teks struk ke printer thermal Bluetooth (ESC/POS, kertas 58 mm).
/// Printer harus sudah dipasangkan (paired) di pengaturan Bluetooth Android.
class FirefaPrinterService {
  FirefaPrinterService._();
  static final FirefaPrinterService instance = FirefaPrinterService._();

  static const targetPrefix = 'bt:';
  static const lineWidth = 32;
  static final _macPattern = RegExp(r'^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$');

  String? _connectedAddress;

  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static String targetFor(String address) => '$targetPrefix$address';

  /// Mengembalikan alamat MAC dari target, atau null bila bukan Bluetooth.
  static String? addressFromTarget(String target) {
    final value = target.trim();
    final raw = value.startsWith(targetPrefix)
        ? value.substring(targetPrefix.length)
        : value;
    return _macPattern.hasMatch(raw) ? raw.toUpperCase() : null;
  }

  Future<void> _ensureReady() async {
    if (!supported) {
      throw const FirefaPrinterException(
        'Printer Bluetooth hanya didukung di aplikasi Android.',
      );
    }
    final statuses = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
    ].request();
    final denied = statuses.values.any((status) => !status.isGranted);
    if (denied) {
      throw const FirefaPrinterException(
        'Izin Bluetooth ditolak. Aktifkan izin "Perangkat di sekitar" '
        'untuk FIREFA di pengaturan Android.',
      );
    }
    final enabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (!enabled) {
      throw const FirefaPrinterException(
        'Bluetooth perangkat mati. Nyalakan Bluetooth lalu coba lagi.',
      );
    }
  }

  Future<List<FirefaBluetoothDevice>> pairedDevices() async {
    await _ensureReady();
    final devices = await PrintBluetoothThermal.pairedBluetooths;
    return devices
        .map((d) => FirefaBluetoothDevice(name: d.name, address: d.macAdress))
        .toList(growable: false);
  }

  Future<void> _connect(String address) async {
    final connected = await PrintBluetoothThermal.connectionStatus;
    if (connected && _connectedAddress == address) return;
    if (connected) {
      await PrintBluetoothThermal.disconnect;
      _connectedAddress = null;
    }
    final ok = await PrintBluetoothThermal.connect(
      macPrinterAddress: address,
    ).timeout(const Duration(seconds: 12), onTimeout: () => false);
    if (!ok) {
      throw const FirefaPrinterException(
        'Gagal terhubung ke printer. Pastikan printer menyala, berada di '
        'dekat perangkat, dan sudah dipasangkan di pengaturan Bluetooth.',
      );
    }
    _connectedAddress = address;
  }

  /// Teks ASCII per baris (maks [lineWidth] karakter) agar aman di printer 58 mm.
  static List<int> encode(String text) {
    String clean(String s) => s
        .replaceAll('•', '-')
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll(RegExp(r'[^\x20-\x7E]'), '?');
    final out = <int>[0x1B, 0x40]; // ESC @ : reset printer
    for (final rawLine in text.split('\n')) {
      final line = clean(rawLine.trimRight());
      if (line.isEmpty) {
        out.add(0x0A);
        continue;
      }
      for (var i = 0; i < line.length; i += lineWidth) {
        final end = i + lineWidth > line.length ? line.length : i + lineWidth;
        out
          ..addAll(line.substring(i, end).codeUnits)
          ..add(0x0A);
      }
    }
    out
      ..addAll([0x0A, 0x0A, 0x0A])
      ..addAll([0x1D, 0x56, 0x42, 0x00]); // potong kertas (diabaikan bila tak ada cutter)
    return out;
  }

  Future<void> printText(String target, String text) async {
    final address = addressFromTarget(target);
    if (address == null) {
      throw const FirefaPrinterException(
        'Target printer bukan alamat Bluetooth. Pilih printer lewat tombol '
        '"Pilih printer Bluetooth".',
      );
    }
    await _ensureReady();
    await _connect(address);
    final bytes = encode(text);
    const chunk = 512;
    for (var i = 0; i < bytes.length; i += chunk) {
      final end = i + chunk > bytes.length ? bytes.length : i + chunk;
      final ok = await PrintBluetoothThermal.writeBytes(bytes.sublist(i, end));
      if (!ok) {
        _connectedAddress = null;
        throw const FirefaPrinterException(
          'Data gagal dikirim ke printer. Koneksi mungkin terputus, coba lagi.',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }
}
