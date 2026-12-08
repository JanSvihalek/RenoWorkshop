import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../domain/entities/qr_zakazky.dart';
import '../../domain/entities/service_order.dart';

/// Okno „QR pro kolegu“ (Jan 8. 12. 2026): kolega kód naskenuje
/// v aplikaci (Vyhledat) a otevře se mu rovnou tahle zakázka - nemusí
/// hledat ani opisovat číslo nebo SPZ. V menu ⋯ nového detailu, na webu
/// `OknoQrKolegovi`.
Future<void> zobrazQrKolegovi(BuildContext context, ServiceOrder order) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      final palette = context.palette;
      return AlertDialog(
        key: const Key('qr-kolegovi'),
        title: const Text('QR pro kolegu'),
        content: SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Bílý podklad i v tmavém režimu - tmavý QR se čte hůř.
              Container(
                padding: const EdgeInsets.all(Insets.md),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(Radii.card),
                ),
                child: QrImageView(
                  key: const Key('qr-kolegovi-kod'),
                  data: qrZakazky(order.id),
                  size: 220,
                  padding: EdgeInsets.zero,
                  backgroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: Insets.md),
              Text(
                [
                  if (order.licensePlate.isNotEmpty) order.licensePlate,
                  if (order.model.isNotEmpty) order.model,
                ].join(' · '),
                textAlign: TextAlign.center,
                style: AppTextStyles.cardBody.copyWith(
                  color: palette.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                order.id,
                textAlign: TextAlign.center,
                style: AppTextStyles.monoLabel.copyWith(color: palette.muted),
              ),
              const SizedBox(height: Insets.md),
              Text(
                'Kolega v aplikaci RenoWorkshop klepne na Vyhledat a kód '
                'naskenuje - otevře se mu tahle zakázka.',
                textAlign: TextAlign.center,
                style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Zavřít'),
          ),
        ],
      );
    },
  );
}
