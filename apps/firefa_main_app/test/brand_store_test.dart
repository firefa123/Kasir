import 'package:firefa_main_app/core/branding/brand_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('validasi kode warna hex', () {
    expect(FirefaBrandStore.isValidHex('#008F83'), isTrue);
    expect(FirefaBrandStore.isValidHex('008F83'), isFalse);
    expect(FirefaBrandStore.isValidHex('#GGGGGG'), isFalse);
  });

  test('save menyimpan dan menerapkan warna brand', () async {
    SharedPreferences.setMockInitialValues({});
    final brand = FirefaBrandStore.instance;
    await brand.initialize();
    await brand.save(name: 'Warung Uji', hex: '#2563eb');
    expect(brand.primaryHex, '#2563EB');
    expect(brand.primaryColor.toARGB32(), 0xFF2563EB);
    expect(brand.restaurantName, 'Warung Uji');
    await expectLater(() => brand.save(name: 'x', hex: 'biru'), throwsArgumentError);
  });
}
