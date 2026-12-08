import 'dart:async';

import 'package:flutter/material.dart';

import 'core/branding/brand_store.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/login_page.dart';
import 'features/modules/order_store.dart';
import 'features/modules/offline_sync_queue.dart';
import 'features/modules/conflict_store.dart';
import 'features/modules/conflict_resolution_store.dart';
import 'features/modules/persistent_cart_store.dart';
import 'features/modules/table_store.dart';
import 'features/modules/fnb_operations_store.dart';
import 'features/modules/firefa_sync_worker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await FirefaBrandStore.instance.initialize();

  // Pulihkan antrean dan conflict inbox sebelum UI atau sync bridge digunakan.
  await FirefaOfflineSyncQueue.instance.initialize();
  await FirefaConflictStore.instance.initialize();
  await ConflictResolutionStore.instance.initialize();

  // Tahap 7H-A: Memuat pesanan yang tersimpan.
  await FirefaOrderStore.instance.initialize();
  await FirefaTableStore.instance.initialize();
  await FirefaFnbOperationsStore.instance.initialize();
  await FirefaOrderStore.instance.synchronizeTableOccupancy();

  // Tahap 7H-B: Memuat keranjang per outlet.
  await FirefaPersistentCartStore.instance.initialize();

  // Sync pending events automatically when configured; failures never block POS.
  unawaited(FirefaSyncWorker.instance.start());
  runApp(const FirefaApp());
}

class FirefaApp extends StatelessWidget {
  const FirefaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: FirefaBrandStore.instance,
      builder: (context, _) => MaterialApp(
        title: 'FIREFA',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightFor(FirefaBrandStore.instance.primaryColor),
        home: const FirefaHomePage(),
      ),
    );
  }
}

class FirefaHomePage extends StatelessWidget {
  const FirefaHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),

            child: Column(
              mainAxisSize: MainAxisSize.min,

              children: [
                const Icon(
                  Icons.restaurant_menu_rounded,
                  size: 72,
                  color: AppTheme.primary,
                ),

                const SizedBox(height: 24),

                const Text(
                  'FIREFA',
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 3,
                  ),
                ),

                const SizedBox(height: 8),

                const Text(
                  'Restaurant Operating System',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: AppTheme.textSecondary),
                ),

                const SizedBox(height: 32),

                SizedBox(
                  width: double.infinity,

                  child: FilledButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginPage()),
                      );
                    },

                    child: const Text('Mulai Sekarang'),
                  ),
                ),

                const SizedBox(height: 20),

                const Text(
                  'FIREFA-9580220',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
