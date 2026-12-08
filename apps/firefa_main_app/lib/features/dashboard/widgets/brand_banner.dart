import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/branding/brand_store.dart';

/// Banner + logo + nama restoran di dashboard. Tersembunyi bila branding belum diisi.
class FirefaBrandBanner extends StatelessWidget {
  const FirefaBrandBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final brand = FirefaBrandStore.instance;
    return ListenableBuilder(
      listenable: brand,
      builder: (context, _) {
        final hasAny = brand.bannerData != null ||
            brand.logoData != null ||
            brand.restaurantName.isNotEmpty;
        if (!hasAny) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          height: 120,
          margin: const EdgeInsets.only(bottom: 16),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: brand.primaryColor,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (brand.bannerData != null)
                Image.memory(base64Decode(brand.bannerData!), fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink()),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Colors.black.withValues(alpha: 0.55), Colors.transparent],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    if (brand.logoData != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(base64Decode(brand.logoData!),
                            width: 64, height: 64, fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink()),
                      ),
                    if (brand.logoData != null) const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        brand.restaurantName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
