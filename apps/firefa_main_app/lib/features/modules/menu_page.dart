import 'addon_store.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/auth/role_permissions.dart';
import '../../core/outlet/active_outlet_store.dart';
import 'menu_store.dart';

class MenuPage extends StatefulWidget {
  const MenuPage({super.key});

  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  static const primary = Color(0xFF008F83);
  static const ink = Color(0xFF172B4D);
  static const muted = Color(0xFF64748B);
  static const border = Color(0xFFE2E8F0);

  final outlet = FirefaActiveOutletStore.instance;
  final store = FirefaMenuStore.instance;
  late final Future<void> ready;
  String menuSearch = '';
  String menuStatus = 'all';
  String menuCategory = 'all';

  @override
  void initState() {
    super.initState();
    ready = store.initialize();
    outlet.addListener(_refresh);
    store.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    outlet.removeListener(_refresh);
    store.removeListener(_refresh);
    super.dispose();
  }

  bool get allowed =>
      FirefaAccess.can(outlet.role, FirefaPermission.menuManage) &&
      outlet.canAccessOutlet(outlet.selectedOutletId);

  String rupiah(int amount) => 'Rp ${amount.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';

  String _csvCell(String value) {
    final escaped = value.replaceAll('"', '""');
    final safe = escaped.isNotEmpty && '=+-@'.contains(escaped[0])
        ? "'$escaped" : escaped;
    return '"$safe"';
  }

  Future<void> _copyCsv(List<FirefaMenuItem> rows) async {
    final selectedOutlet = outlet.selectedOutletId;
    if (!allowed || rows.any((item) => item.outletId != selectedOutlet)) {
      return;
    }
    final csv = <String>[
      'ID,Outlet ID,Nama Menu,Kategori,Harga,Status',
      for (final item in rows)
        [item.id, item.outletId, item.name, item.category,
         item.price.toString(), item.isActive ? 'Aktif' : 'Nonaktif']
            .map(_csvCell).join(','),
    ].join('\r\n');
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted || !allowed || outlet.selectedOutletId != selectedOutlet) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('CSV ${rows.length} menu disalin ke clipboard.'),
    ));
  }

  Future<String?> _pickMenuImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty || bytes.length > 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Foto kosong atau terlalu besar. Pilih foto maksimal 1 MB.'),
        ));
      }
      return null;
    }
    return base64Encode(bytes);
  }

  Widget _imageEditor(String? imageData, VoidCallback onPick, VoidCallback onRemove) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Align(alignment: Alignment.centerLeft, child: Text('Foto produk')),
        const SizedBox(height: 8),
        Container(
          height: 150,
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          clipBehavior: Clip.antiAlias,
          child: imageData == null || imageData.isEmpty
              ? const Center(child: Icon(Icons.image_outlined, size: 42, color: muted))
              : Image.memory(base64Decode(imageData), fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Center(
                    child: Icon(Icons.broken_image_outlined, size: 42, color: muted),
                  )),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.upload_outlined),
            label: Text(imageData == null || imageData.isEmpty ? 'Upload Foto' : 'Ganti Foto'),
          ),
          if (imageData != null && imageData.isNotEmpty)
            TextButton.icon(
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Hapus Foto'),
            ),
        ]),
      ],
    );
  }

  Future<void> addMenu() async {
    if (!allowed) return;
    final sourceOutlet = outlet.selectedOutletId;
    final nameController = TextEditingController();
    final priceController = TextEditingController();
    var category = FirefaMenuStore.categories.first;
    String? imageData;
    final input = await showDialog<({String name, String category, int price, String? imageData})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => AlertDialog(
          title: const Text('Tambah Menu'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _imageEditor(imageData, () async {
                    final picked = await _pickMenuImage();
                    if (picked != null) update(() => imageData = picked);
                  }, () => update(() => imageData = null)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Nama menu',
                      hintText: 'Contoh: Es Kopi Susu',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items: FirefaMenuStore.categories
                        .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) update(() => category = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: priceController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(9),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Harga (Rp)',
                      hintText: 'Contoh: 28000',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal')),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, (
                name: nameController.text,
                category: category,
                price: int.tryParse(priceController.text) ?? 0,
                imageData: imageData,
              )),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    priceController.dispose();
    if (!mounted || input == null) return;
    if (!allowed || sourceOutlet != outlet.selectedOutletId) return;
    if (!store.add(
      outletId: sourceOutlet,
      name: input.name,
      category: input.category,
      price: input.price,
      imageData: input.imageData,
    )) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Nama harus unik per outlet, kategori valid, dan harga lebih dari Rp 0.'),
      ));
    }
  }

  Future<void> editMenu(FirefaMenuItem item) async {
    if (!allowed || item.outletId != outlet.selectedOutletId) return;
    final sourceOutlet = item.outletId;
    final nameController = TextEditingController(text: item.name);
    final priceController = TextEditingController(text: item.price.toString());
    var category = item.category;
    String? imageData = item.imageData;
    var clearImage = false;
    final input = await showDialog<({String name, String category, int price, String? imageData, bool clearImage})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => AlertDialog(
          title: const Text('Edit Menu'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _imageEditor(imageData, () async {
                    final picked = await _pickMenuImage();
                    if (picked != null) update(() { imageData = picked; clearImage = false; });
                  }, () => update(() { imageData = null; clearImage = true; })),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Nama menu'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items: FirefaMenuStore.categories
                        .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) update(() => category = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: priceController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(9),
                    ],
                    decoration: const InputDecoration(labelText: 'Harga (Rp)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal')),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, (
                name: nameController.text,
                category: category,
                price: int.tryParse(priceController.text) ?? 0,
                imageData: imageData,
                clearImage: clearImage,
              )),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    priceController.dispose();
    if (!mounted || input == null) return;
    if (!allowed || outlet.selectedOutletId != sourceOutlet) return;
    if (!store.update(
      outletId: sourceOutlet,
      id: item.id,
      name: input.name,
      category: input.category,
      price: input.price,
      imageData: input.imageData,
      clearImage: input.clearImage,
    )) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Nama menu harus unik per outlet dan harga harus lebih dari Rp 0.'),
      ));
    }
  }

  Future<void> manageAddOns(FirefaMenuItem item) async {
    final addOnStore = FirefaAddOnStore.instance;
    await addOnStore.initialize();
    if (!mounted) return;
    final outletId = outlet.selectedOutletId;
    final working = <FirefaAddOn>[...?addOnStore.forItem(outletId, item.id)];
    final nameController = TextEditingController();
    final priceController = TextEditingController();
    String? error;

    final saved = await showDialog<List<FirefaAddOn>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text('Add-on: ${item.name}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (working.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text('Belum ada add-on khusus. Jika disimpan kosong, menu ini tidak punya add-on.'),
                    ),
                  for (var i = 0; i < working.length; i++)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(working[i].name),
                      subtitle: Text('+ Rp ${working[i].price}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => update(() => working.removeAt(i)),
                      ),
                    ),
                  const Divider(),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: 'Nama add-on (mis. Nasi, Sambal)'),
                  ),
                  TextField(
                    controller: priceController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: 'Harga tambahan (Rp)', errorText: error),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      final name = nameController.text.trim();
                      final price = int.tryParse(priceController.text.trim().replaceAll('.', ''));
                      if (name.isEmpty || price == null || price < 0) {
                        update(() => error = 'Isi nama dan harga (angka, boleh 0).');
                        return;
                      }
                      if (working.any((a) => a.name.toLowerCase() == name.toLowerCase())) {
                        update(() => error = 'Nama add-on sudah ada.');
                        return;
                      }
                      update(() {
                        working.add(FirefaAddOn(name: name, price: price));
                        nameController.clear();
                        priceController.clear();
                        error = null;
                      });
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Tambah'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, working), child: const Text('Simpan')),
          ],
        ),
      ),
    );
    nameController.dispose();
    priceController.dispose();
    if (saved == null || !mounted) return;
    await addOnStore.save(outletId, item.id, saved);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Add-on ${item.name} tersimpan.')),
    );
  }

  Future<void> deleteMenu(FirefaMenuItem item) async {
    if (!allowed || item.outletId != outlet.selectedOutletId) return;
    final sourceOutlet = item.outletId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Menu?'),
        content: Text('Menu "${item.name}" akan dihapus dari outlet ini. '
            'Tindakan ini tidak dapat dibatalkan. Pesanan dan keranjang POS tidak diubah.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus Menu'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (!allowed || outlet.selectedOutletId != sourceOutlet) return;
    if (!store.remove(sourceOutlet, item.id)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Menu tidak ditemukan atau tidak dapat dihapus.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: ready,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Gagal memuat katalog lokal. Data lama tidak diubah.');
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = store.forOutlet(outlet.selectedOutletId);
        final active = items.where((item) => item.isActive).length;
        final query = menuSearch.trim().toLowerCase();
        final visible = items.where((item) =>
            (menuCategory == 'all' || item.category == menuCategory) &&
            (menuStatus == 'all' ||
                (menuStatus == 'active' && item.isActive) ||
                (menuStatus == 'inactive' && !item.isActive)) &&
            (query.isEmpty || item.name.toLowerCase().contains(query))).toList()
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 520;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(Icons.restaurant_menu, color: primary),
                    const Text('Menu Management',
                        style: TextStyle(
                          color: ink, fontWeight: FontWeight.bold, fontSize: 21,
                        )),
                    FilledButton.icon(
                      onPressed: allowed ? addMenu : null,
                      icon: const Icon(Icons.add),
                      label: const Text('Tambah Menu'),
                      style: FilledButton.styleFrom(backgroundColor: primary),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('${outlet.selectedOutletName} • ${items.length} menu • $active aktif',
                    style: const TextStyle(color: muted)),
                const SizedBox(height: 8),
                const Text(
                  'Katalog lokal per outlet • Menu aktif tersedia di POS • Belum sinkron cloud',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  SizedBox(width: 240, child: TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Cari nama menu',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => menuSearch = value),
                  )),
                  DropdownButton<String>(
                    value: menuStatus,
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('Semua status')),
                      DropdownMenuItem(value: 'active', child: Text('Aktif')),
                      DropdownMenuItem(value: 'inactive', child: Text('Nonaktif')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => menuStatus = value);
                    },
                  ),
                  DropdownButton<String>(

                    value: menuCategory,

                    items: [

                      const DropdownMenuItem(value: 'all', child: Text('Semua kategori')),

                      for (final category in FirefaMenuStore.categories)

                        DropdownMenuItem(value: category, child: Text(category)),

                    ],

                    onChanged: (value) {

                      if (value != null) setState(() => menuCategory = value);

                    },

                  ),

                  OutlinedButton.icon(
                    onPressed: allowed ? () => _copyCsv(visible) : null,
                    icon: const Icon(Icons.copy_all_outlined),
                    label: Text('Salin CSV (${visible.length})'),
                  ),
                  Text('Menampilkan ${visible.length} dari ${items.length} menu'),
                ]),
                const SizedBox(height: 18),
                if (items.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: border),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Column(
                      children: [
                        Icon(Icons.restaurant_menu_outlined, size: 40, color: muted),
                        SizedBox(height: 12),
                        Text('Belum ada menu lokal',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 6),
                        Text('Tambahkan menu untuk outlet ini. Menu aktif akan tersedia di POS outlet ini.',
                            textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                if (items.isNotEmpty && visible.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Tidak ada menu yang sesuai filter.'),
                  ),
                if (visible.isNotEmpty)
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: visible.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: constraints.maxWidth >= 950
                          ? 4
                          : constraints.maxWidth >= 650
                              ? 3
                              : narrow
                                  ? 1
                                  : 2,
                      mainAxisExtent: 250,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemBuilder: (context, index) {
                      final item = visible[index];
                      return Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: border),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item.imageData != null && item.imageData!.isNotEmpty)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  base64Decode(item.imageData!),
                                  width: double.infinity,
                                  height: 72,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const SizedBox(
                                    height: 12,
                                    child: Icon(Icons.broken_image_outlined, size: 14, color: muted),
                                  ),
                                ),
                              ),
                            Text(item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16, color: ink, fontWeight: FontWeight.bold,
                                )),
                            const SizedBox(height: 5),
                            Text(item.category, style: const TextStyle(color: muted)),
                            const SizedBox(height: 5),
                            Text(rupiah(item.price),
                                style: const TextStyle(
                                  color: primary, fontWeight: FontWeight.w700,
                                )),
                            const Spacer(),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.isActive ? 'Aktif' : 'Nonaktif',
                                    style: TextStyle(
                                      color: item.isActive ? primary : muted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Switch(
                                  value: item.isActive,
                                  activeThumbColor: primary,
                                  onChanged: allowed
                                      ? (value) => store.setActive(
                                            outlet.selectedOutletId, item.id, value,
                                          )
                                      : null,
                                ),
                                PopupMenuButton<String>(
                                  tooltip: 'Kelola ${item.name}',
                                  enabled: allowed,
                                  onSelected: (action) {
                                    if (action == 'edit') {
                                      editMenu(item);
                                    } else if (action == 'addons') {
                                      manageAddOns(item);
                                    } else if (action == 'delete') {
                                      deleteMenu(item);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text('Edit Menu'),
                                    ),
                                    PopupMenuItem(
                                      value: 'addons',
                                      child: Text('Kelola Add-on'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Hapus Menu'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
