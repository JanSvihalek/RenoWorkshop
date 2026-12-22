import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/platform/platform_info.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../../../core/utils/date_formats.dart';
import '../../../orders/domain/entities/service_order.dart';
import '../../../orders/presentation/widgets/detail_cards.dart';
import '../../../orders/presentation/widgets/order_card.dart';
import '../../../prijem/domain/entities/dezen.dart';
import '../../../prijem/presentation/widgets/dezen_pneu.dart';
import '../../../ulozenky/presentation/ulozenky_karta.dart';
import '../../domain/entities/vozidlo.dart';
import '../controllers/vozidla_providers.dart';
import '../widgets/identifikace_vozidla_karta.dart';

/// Výsledek hledání vozidla přes celou obrazovku: karta vozu se všemi
/// údaji jako identifikace v příjmu a pod ní všechny zakázky.
///
/// Zakázky jsou rozdělané i ukončené, od nejnovější - tatáž karta jako
/// v seznamu dílny, takže stav z Heliosu a dílenský stav jsou vidět hned.
class KartaVozidlaScreen extends ConsumerWidget {
  const KartaVozidlaScreen({
    super.key,
    required this.vozidloId,
    required this.onBack,
    required this.onOpenOrder,
  });

  final int vozidloId;
  final VoidCallback onBack;

  /// Otevře detail zakázky a počká na návrat - karta se pak načte znovu,
  /// ať je vidět stav, který mezitím někdo přidal.
  final Future<void> Function(ServiceOrder order) onOpenOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final karta = ref.watch(kartaVozidlaProvider(vozidloId));

    return Scaffold(
      backgroundColor: palette.background,
      body: Column(
        children: [
          _Hlavicka(onBack: onBack),
          Expanded(
            child: karta.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (chyba, _) => _Sdeleni('$chyba'),
              data: (vozidlo) {
                if (vozidlo == null) {
                  return const _Sdeleni('Vozidlo nebylo nalezeno.');
                }

                // Karta i zakázky stejně široké a uprostřed - na tabletu
                // by se jinak roztáhly přes celou šířku.
                Widget naStred(Widget dite) => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 580),
                    child: dite,
                  ),
                );

                return RefreshIndicator.adaptive(
                  onRefresh: () async =>
                      ref.invalidate(kartaVozidlaProvider(vozidloId)),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      Insets.xl,
                      Insets.xl,
                      Insets.xl,
                      Insets.giant,
                    ),
                    children: [
                      naStred(IdentifikaceVozidlaKarta(vozidlo: vozidlo)),
                      if (vozidlo.dezen case final dezen?) ...[
                        const SizedBox(height: Insets.lg),
                        naStred(
                          _DezenVozu(
                            dezen: dezen,
                            zmereno: vozidlo.dezenZmerenAt,
                          ),
                        ),
                      ],
                      // Uloženky pneu z Heliosu - jen když nějaké jsou.
                      if (vozidlo.ulozenky.isNotEmpty) ...[
                        const SizedBox(height: Insets.lg),
                        naStred(UlozenkyPneuKarta(ulozenky: vozidlo.ulozenky)),
                      ],
                      const SizedBox(height: Insets.huge),
                      if (vozidlo.pocetZakazek == 0)
                        naStred(
                          const _Prazdne(
                            'Vůz u nás zatím nemá žádnou zakázku.',
                          ),
                        ),
                      if (vozidlo.zakazky.isNotEmpty) ...[
                        naStred(
                          SectionLabel('ZAKÁZKY (${vozidlo.zakazky.length})'),
                        ),
                        const SizedBox(height: Insets.sm),
                        for (final zakazka in vozidlo.zakazky) ...[
                          naStred(
                            OrderCard(
                              order: zakazka,
                              onTap: () async {
                                await onOpenOrder(zakazka);
                                ref.invalidate(kartaVozidlaProvider(vozidloId));
                              },
                            ),
                          ),
                          const SizedBox(height: Insets.md),
                        ],
                        const SizedBox(height: Insets.md),
                      ],
                      if (vozidlo.zJinychPoradacu.isNotEmpty ||
                          vozidlo.skrytychOtevrenych > 0)
                        naStred(_ZJinychPoradacu(vozidlo: vozidlo)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Hlavicka extends StatelessWidget {
  const _Hlavicka({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final isIOS = context.isIOS;
    final palette = context.palette;

    return Container(
      width: double.infinity,
      decoration: dekoraceHlavicky(palette),
      padding: EdgeInsets.fromLTRB(
        Insets.base,
        MediaQuery.paddingOf(context).top + Insets.base,
        Insets.xxl,
        Insets.lg,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Zpět',
            onPressed: onBack,
            icon: Icon(
              isIOS
                  ? Icons.arrow_back_ios_new_rounded
                  : Icons.arrow_back_rounded,
              color: palette.naHlavicce,
            ),
          ),
          const SizedBox(width: Insets.xxs),
          Expanded(
            child: Text(
              'Vozidlo',
              style: AppTextStyles.appBarTitle(
                isIOS: isIOS,
              ).copyWith(color: palette.naHlavicce),
            ),
          ),
        ],
      ),
    );
  }
}

/// Zakázky z pořadačů, ke kterým uživatel nemá právo: ukončené jako
/// přehled bez otevření, o otevřených jen že nějaké jsou.
class _ZJinychPoradacu extends StatelessWidget {
  const _ZJinychPoradacu({required this.vozidlo});

  final KartaVozidla vozidlo;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final zakazky = vozidlo.zJinychPoradacu;
    final tlumene = AppTextStyles.metaSmall.copyWith(color: palette.muted);

    return Column(
      key: const Key('vozidlo-jine-poradace'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (zakazky.isNotEmpty) ...[
          SectionLabel('Z JINÝCH POŘADAČŮ (${zakazky.length})'),
          const SizedBox(height: Insets.sm),
          DetailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ukončené zakázky, jen přehled. K jejich pořadači nemáte '
                  'přístup, proto nejdou otevřít.',
                  style: tlumene,
                ),
                for (final z in zakazky) ...[
                  const SizedBox(height: Insets.base),
                  Divider(height: 1, color: palette.hairline),
                  const SizedBox(height: Insets.base),
                  _RadekJinde(zakazka: z),
                ],
              ],
            ),
          ),
        ],
        if (vozidlo.skrytychOtevrenych > 0) ...[
          if (zakazky.isNotEmpty) const SizedBox(height: Insets.md),
          DetailCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: palette.muted,
                ),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: Text(
                    _skryte(vozidlo.skrytychOtevrenych),
                    style: AppTextStyles.cardBody.copyWith(color: palette.text),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static String _skryte(int pocet) => switch (pocet) {
    1 =>
      'Vůz má otevřenou zakázku v pořadači, ke kterému nemáte '
          'přístup.',
    >= 2 && <= 4 =>
      'Vůz má $pocet otevřené zakázky v pořadačích, ke kterým '
          'nemáte přístup.',
    _ =>
      'Vůz má $pocet otevřených zakázek v pořadačích, ke kterým '
          'nemáte přístup.',
  };
}

class _RadekJinde extends StatelessWidget {
  const _RadekJinde({required this.zakazka});

  final ZakazkaJinde zakazka;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final kde = [
      if (zakazka.prijato case final prijato?) AppDateFormat.date(prijato),
      zakazka.pobocka,
      zakazka.poradac,
    ].nonNulls.join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          zakazka.cislo,
          style: AppTextStyles.orderNumber.copyWith(color: palette.text),
        ),
        if (kde.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            kde,
            style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
          ),
        ],
      ],
    );
  }
}

class _Prazdne extends StatelessWidget {
  const _Prazdne(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return DetailCard(
      child: Text(
        text,
        style: AppTextStyles.cardBody.copyWith(color: context.palette.muted),
      ),
    );
  }
}

class _Sdeleni extends StatelessWidget {
  const _Sdeleni(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.giant),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 44, color: palette.muted),
            const SizedBox(height: Insets.lg),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppTextStyles.cardBody.copyWith(color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Poslední dezén pneu z příjmu - poradce vidí, jak pneu ubývají, a může
/// nabídnout nové dřív, než přijde zima.
class _DezenVozu extends StatelessWidget {
  const _DezenVozu({required this.dezen, required this.zmereno});

  final Dezen dezen;
  final DateTime? zmereno;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DetailCard(
      key: const Key('vozidlo-dezen'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: SectionLabel('DEZÉN PNEU')),
              StitekDezenu(dezen: dezen),
            ],
          ),
          if (zmereno != null) ...[
            const SizedBox(height: Insets.xxs),
            Text(
              'Změřeno při příjmu ${AppDateFormat.date(zmereno!)}',
              style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
            ),
          ],
          const SizedBox(height: Insets.md),
          SchemaDezenu(dezen: dezen),
        ],
      ),
    );
  }
}
