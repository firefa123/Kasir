import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FirefaAddOn {
  const FirefaAddOn({required this.name, required this.price});

  final String name;
  final int price;

  Map<String, dynamic> toJson() => {'name': name, 'price': price};

  factory FirefaAddOn.fromJson(Map<String, dynamic> json) => FirefaAddOn(
        name: json['name'] as String,
        price: (json['price'] as num).toInt(),
      );
}

/// Add-on per menu dan per outlet. Menu tanpa pengaturan memakai add-on bawaan POS.
class FirefaAddOnStore extends ChangeNotifier {
  FirefaAddOnStore._();
  static final FirefaAddOnStore instance = FirefaAddOnStore._();

  static const _storageKey = 'firefa_menu_addons_v1';

  final Map<String, List<FirefaAddOn>> _items = {};
  bool _initialized = false;

  String _key(String outletId, String menuId) => '$outletId::$menuId';

  Future<void> initialize() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        decoded.forEach((key, value) {
          _items[key] = (value as List<dynamic>)
              .map((e) => FirefaAddOn.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        });
      } catch (error) {
        debugPrint('FIREFA add-on restore failed: $error');
      }
    }
    _initialized = true;
    notifyListeners();
  }

  /// null = belum diatur owner (pakai bawaan); list kosong = sengaja tanpa add-on.
  List<FirefaAddOn>? forItem(String outletId, String menuId) {
    final value = _items[_key(outletId, menuId)];
    return value == null ? null : List.unmodifiable(value);
  }

  Future<void> save(String outletId, String menuId, List<FirefaAddOn> addOns) async {
    if (!_initialized) await initialize();
    _items[_key(outletId, menuId)] = List.of(addOns);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_items.map((k, v) => MapEntry(k, v.map((a) => a.toJson()).toList()))),
    );
    notifyListeners();
  }
}
