enum FirefaRole { owner, manager, cashier, kitchen }

enum FirefaPermission {
  dashboardView,
  posAccess,
  ordersView,
  ordersManage,
  tablesManage,
  menuManage,
  inventoryManage,
  reportsView,
  conflictManage,
  settingsManage,
  printerManage,
  cashierShiftManage,
  staffManage,
  outletsManage,
  documentSettingsManage,
  auditLogView,
}

extension FirefaRoleDetails on FirefaRole {
  String get label {
    switch (this) {
      case FirefaRole.owner:
        return 'Owner';
      case FirefaRole.manager:
        return 'Manager';
      case FirefaRole.cashier:
        return 'Kasir';
      case FirefaRole.kitchen:
        return 'Kitchen/Bar';
    }
  }

  /// Owner dan Manager boleh mengelola katalog dan inventori (sejalan dengan API).
  bool get canManageCatalog =>
      this == FirefaRole.owner || this == FirefaRole.manager;
}

class FirefaAccess {
  const FirefaAccess._();

  static Set<FirefaPermission> permissionsFor(FirefaRole role) {
    switch (role) {
      case FirefaRole.owner:
        return Set.unmodifiable(FirefaPermission.values);
      case FirefaRole.manager:
        return {
          FirefaPermission.dashboardView,
          FirefaPermission.posAccess,
          FirefaPermission.ordersView,
          FirefaPermission.ordersManage,
          FirefaPermission.tablesManage,
          FirefaPermission.menuManage,
          FirefaPermission.inventoryManage,
          FirefaPermission.reportsView,
          FirefaPermission.conflictManage,
          FirefaPermission.printerManage,
          FirefaPermission.cashierShiftManage,
          FirefaPermission.auditLogView,
        };
      case FirefaRole.kitchen:
        return {
          FirefaPermission.dashboardView,
          FirefaPermission.ordersView,
          FirefaPermission.ordersManage,
        };
      case FirefaRole.cashier:
        return {
          FirefaPermission.dashboardView,
          FirefaPermission.posAccess,
          FirefaPermission.ordersView,
          FirefaPermission.ordersManage,
          FirefaPermission.tablesManage,
          FirefaPermission.printerManage,
          FirefaPermission.cashierShiftManage,
        };
    }
  }

  static bool can(FirefaRole role, FirefaPermission permission) =>
      permissionsFor(role).contains(permission);
}
