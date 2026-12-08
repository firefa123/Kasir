import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/branding/brand_store.dart';

/// Kartu pengaturan branding (Owner): nama, warna, logo, banner.
class FirefaBrandingCard extends StatefulWidget {
  const FirefaBrandingCard({super.key});

  @override
  State<FirefaBrandingCard> createState() => _FirefaBrandingCardState();
}

class _FirefaBrandingCardState extends State<FirefaBrandingCard> {
  static const presets = <String>[
    '#008F83', '#2563EB', '#7C3AED', '#DB2777', '#EA580C', '#16A34A', '#B91C1C', '#0F172A',
  ];

  final brand = FirefaBrandStore.instance;
  final name = TextEditingController();
  final hex = TextEditingController();
  String? logo;
  String? banner;
  String? error;
  bool loaded = false;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    brand.initialize().then((_) {
      if (!mounted) return;
      setState(() {
        name.text = brand.restaurantName;
        hex.text = brand.primaryHex;
        logo = brand.logoData;
        banner = brand.bannerData;
        loaded = true;
      });
    });
  }

  @override
  void dispose() {
    name.dispose();
    hex.dispose();
    super.dispose();
  }

  Future<String?> _pick(double maxWidth) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: maxWidth,
      maxHeight: maxWidth,
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty || bytes.length > 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Gambar kosong atau lebih dari 1 MB.'),
        ));
      }
      return null;
    }
    return base64Encode(bytes);
  }

  Color _swatch(String value) =>
      Color(0xFF000000 | int.parse(value.substring(1), radix: 16));

  Future<void> _save() async {
    if (!FirefaBrandStore.isValidHex(hex.text)) {
      setState(() => error = 'Format warna harus #RRGGBB, mis. #008F83.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await brand.save(name: name.text, hex: hex.text, logo: logo, banner: banner);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Branding tersimpan dan langsung diterapkan.')),
      );
    } catch (e) {
      if (mounted) setState(() => error = 'Gagal menyimpan: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _imageRow(String label, String? data, double size, VoidCallback onPick, VoidCallback onClear) {
    return Row(
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE2E8F0)),
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          child: data == null
              ? const Icon(Icons.image_outlined)
              : Image.memory(base64Decode(data), fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(label)),
        TextButton(onPressed: onPick, child: Text(data == null ? 'Unggah' : 'Ganti')),
        if (data != null) TextButton(onPressed: onClear, child: const Text('Hapus')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Branding Restoran',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text(
            'Nama, warna utama, logo, dan banner tampil di dashboard dan tema aplikasi.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: name,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Nama restoran'),
          ),
          const SizedBox(height: 8),
          const Text('Warna utama', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in presets)
                InkWell(
                  onTap: () => setState(() {
                    hex.text = preset;
                    error = null;
                  }),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _swatch(preset),
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: hex.text.toUpperCase() == preset ? 3 : 1,
                        color: hex.text.toUpperCase() == preset
                            ? Colors.black87
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: hex,
            maxLength: 7,
            onChanged: (_) => setState(() => error = null),
            decoration: InputDecoration(
              labelText: 'Kode warna (#RRGGBB)',
              errorText: error,
            ),
          ),
          const SizedBox(height: 8),
          _imageRow('Logo', logo, 56, () async {
            final value = await _pick(512);
            if (value != null) setState(() => logo = value);
          }, () => setState(() => logo = null)),
          const SizedBox(height: 10),
          _imageRow('Banner dashboard', banner, 56, () async {
            final value = await _pick(1600);
            if (value != null) setState(() => banner = value);
          }, () => setState(() => banner = null)),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: saving ? null : _save,
            child: Text(saving ? 'Menyimpan...' : 'Simpan Branding'),
          ),
        ],
      ),
    );
  }
}
