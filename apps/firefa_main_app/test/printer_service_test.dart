import 'package:firefa_main_app/core/printing/printer_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('addressFromTarget menerima prefix bt: dan MAC polos', () {
    expect(FirefaPrinterService.addressFromTarget('bt:aa:bb:cc:dd:ee:ff'), 'AA:BB:CC:DD:EE:FF');
    expect(FirefaPrinterService.addressFromTarget('AA:BB:CC:DD:EE:FF'), 'AA:BB:CC:DD:EE:FF');
    expect(FirefaPrinterService.addressFromTarget('192.168.1.5'), isNull);
    expect(FirefaPrinterService.addressFromTarget(''), isNull);
  });

  test('encode: reset, ASCII aman, wrap 32 kolom, potong kertas', () {
    final bytes = FirefaPrinterService.encode('Ayam Goreng • Rp15.000\n${'x' * 40}');
    expect(bytes.take(2), [0x1B, 0x40]);
    expect(bytes.skip(bytes.length - 4), [0x1D, 0x56, 0x42, 0x00]);
    final text = String.fromCharCodes(bytes.where((b) => b >= 0x20 && b < 0x7F || b == 0x0A));
    expect(text.contains('•'), isFalse);
    expect(text.split('\n').every((line) => line.length <= FirefaPrinterService.lineWidth), isTrue);
  });
}
