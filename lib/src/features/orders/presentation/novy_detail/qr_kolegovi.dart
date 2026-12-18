import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../domain/entities/qr_zakazky.dart';
import '../../domain/entities/service_order.dart';

/// Zpráva pro kolegu s odkazem na zakázku - předmět e-mailu a text.
/// Předmět začíná „RenoWorkshop“, ať je v poště hned vidět, že jde
/// o odkaz do aplikace (Jan 18. 12. 2026).
({String predmet, String text}) zpravaProKolegu(ServiceOrder order) {
  final popis = [
    'Zakázka ${order.id}',
    if (order.licensePlate.isNotEmpty) order.licensePlate,
    if (order.model.isNotEmpty) order.model,
  ].join(' · ');
  return (
    predmet: 'RenoWorkshop · $popis',
    text: '$popis\n${odkazZakazky(order.id)}',
  );
}

/// Systémové sdílení (e-mail, WhatsApp, Teams, Kopírovat…). V testech se
/// přepisuje - plugin tam není.
final sdiletProvider = Provider<Future<void> Function(ShareParams)>(
  (ref) =>
      (parametry) => SharePlus.instance.share(parametry),
);

/// Okno „Odkaz pro kolegu“ (Jan 8. 12. 2026, odkaz 18. 12.): QR kód a tlačítko
/// Sdílet odkaz. Odkaz i QR vedou na `https://renoworkshop.web.app/z/…` -
/// telefon s aplikací otevře rovnou zakázku, skener v aplikaci (Vyhledat)
/// taky. V menu ⋯ nového detailu, na webu `OknoQrKolegovi`.
Future<void> zobrazQrKolegovi(BuildContext context, ServiceOrder order) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      final palette = context.palette;
      return AlertDialog(
        key: const Key('qr-kolegovi'),
        title: const Text('Odkaz pro kolegu'),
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
                'Kolega kód naskenuje telefonem nebo v aplikaci (Vyhledat), '
                'případně mu pošli odkaz - otevře se mu tahle zakázka.',
                textAlign: TextAlign.center,
                style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
              ),
            ],
          ),
        ),
        actions: [
          Consumer(
            builder: (context, ref, _) => TextButton.icon(
              key: const Key('qr-kolegovi-sdilet'),
              icon: const Icon(Icons.share_rounded, size: 18),
              label: const Text('Sdílet odkaz'),
              onPressed: () {
                final zprava = zpravaProKolegu(order);
                // iPad ukazuje nabídku sdílení u tlačítka.
                final box = context.findRenderObject() as RenderBox?;
                ref.read(sdiletProvider)(
                  ShareParams(
                    text: zprava.text,
                    subject: zprava.predmet,
                    sharePositionOrigin: box == null
                        ? null
                        : box.localToGlobal(Offset.zero) & box.size,
                  ),
                );
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Zavřít'),
          ),
        ],
      );
    },
  );
}
