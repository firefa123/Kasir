import 'package:firefa_main_app/core/auth/role_permissions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Manager mengelola operasional tetapi bukan pengaturan/staf/outlet', () {
    expect(FirefaAccess.can(FirefaRole.manager, FirefaPermission.inventoryManage), isTrue);
    expect(FirefaAccess.can(FirefaRole.manager, FirefaPermission.reportsView), isTrue);
    expect(FirefaAccess.can(FirefaRole.manager, FirefaPermission.settingsManage), isFalse);
    expect(FirefaAccess.can(FirefaRole.manager, FirefaPermission.staffManage), isFalse);
    expect(FirefaAccess.can(FirefaRole.manager, FirefaPermission.outletsManage), isFalse);
    expect(FirefaRole.manager.canManageCatalog, isTrue);
  });

  test('Kitchen/Bar hanya melihat dan memproses pesanan', () {
    expect(FirefaAccess.permissionsFor(FirefaRole.kitchen), {
      FirefaPermission.dashboardView,
      FirefaPermission.ordersView,
      FirefaPermission.ordersManage,
    });
    expect(FirefaAccess.can(FirefaRole.kitchen, FirefaPermission.posAccess), isFalse);
    expect(FirefaRole.kitchen.canManageCatalog, isFalse);
    expect(FirefaRole.cashier.canManageCatalog, isFalse);
  });
}
