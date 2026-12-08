import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Branding restoran: nama, warna utama, logo, dan banner. Disimpan lokal di perangkat.
class FirefaBrandStore extends ChangeNotifier {
  FirefaBrandStore._();
  static final FirefaBrandStore instance = FirefaBrandStore._();

  static const _storageKey = 'firefa_brand_v1';
  static const defaultHex = '#008F83';
  static final _hexPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

  bool _initialized = false;
  String restaurantName = '';
  String primaryHex = defaultHex;
  String? logoData;
  String? bannerData;

  static bool isValidHex(String value) => _hexPattern.hasMatch(value.trim());

  Color get primaryColor =>
      Color(0xFF000000 | int.parse(primaryHex.substring(1), radix: 16));

  Future<void> initialize() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        restaurantName = (json['name'] as String?) ?? '';
        final hex = json['primary'] as String?;
        if (hex != null && isValidHex(hex)) primaryHex = hex.toUpperCase();
        logoData = json['logo'] as String?;
        bannerData = json['banner'] as String?;
      } catch (_) {
        // Data rusak: pakai bawaan, jangan crash.
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> save({
    required String name,
    required String hex,
    String? logo,
    String? banner,
  }) async {
    if (!isValidHex(hex)) throw ArgumentError('Warna harus berformat #RRGGBB.');
    restaurantName = name.trim();
    primaryHex = hex.trim().toUpperCase();
    logoData = (logo == null || logo.isEmpty) ? null : logo;
    bannerData = (banner == null || banner.isEmpty) ? null : banner;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode({
        'name': restaurantName,
        'primary': primaryHex,
        if (logoData != null) 'logo': logoData,
        if (bannerData != null) 'banner': bannerData,
      }),
    );
    notifyListeners();
  }
}
