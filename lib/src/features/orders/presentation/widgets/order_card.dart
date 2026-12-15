import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/barvy_zmen.dart';
import '../../../../core/theme/dimens.dart';
import '../../../../core/utils/date_formats.dart';
import '../../../plan/presentation/plan_karta.dart' show obdobiPlanu;
import '../novy_detail/animace_osy.dart' show PulzBodu;
import '../../domain/entities/service_order.dart';
import 'nova_zmena.dart';
import 'plate_chip.dart';
import 'stitek_stavu.dart';

/// „🔑 024" v rohu karty - obálka, ve které je klíč od vozu.
class _ObalkaZnak extends StatelessWidget {
  const _ObalkaZnak({
    required this.cislo,
    required this.kod,
    this.maly = false,
  });

  final String cislo;
  final String kod;

  /// V kompaktní kartě (telefon na šířku) menší.
  final bool maly;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Tooltip(
      message: 'Klíč v obálce $kod',
      child: Container(
        key: const Key('karta-obalka'),
        padding: const EdgeInsets.fromLTRB(Insets.sm, 2, Insets.md, 2),
        decoration: BoxDecoration(
          color: palette.plate,
          borderRadius: BorderRadius.circular(Radii.chip),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.key_rounded,
              size: maly ? 13 : 15,
              color: palette.muted2,
            ),
            const SizedBox(width: Insets.xxs),
            Text(
              cislo,
              style: AppTextStyles.sectionTitle.copyWith(
                fontSize: maly ? 13 : 17,
                fontWeight: FontWeight.w700,
                height: 1.2,
                color: palette.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Karta zakázky v seznamu. Jeden tap = detail.
class OrderCard extends StatelessWidget {
  const OrderCard({
    super.key,
    required this.order,
    required this.onTap,
    this.jeVybrana = false,
    this.kompaktni = false,
  });

  final ServiceOrder order;
  final VoidCallback onTap;

  /// V rozděleném zobrazení na tabletu: tahle zakázka je otevřená vedle.
  final bool jeVybrana;

  /// Telefon na šířku: čtyři řádky ([_KompaktniObsah]), dvě karty vedle
  /// sebe a aspoň čtyři zakázky na obrazovce.
  final bool kompaktni;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final zmena = order.novaZmena;

    final barvyZmen = context.barvyZmen;

    // Kdo má vůz v rukou (skupina a člověk) - dole v patičce.
    final kdo = [
      order.skupina?.nazev,
      order.zpracovatel?.jmeno,
    ].nonNulls.join(' · ');
    // Kdo zodpovídá a útvar - podle útvaru se filtruje, musí být vidět.
    final zodpovida = [
      order.mechanicName,
      order.departmentLabel,
    ].nonNulls.where((t) => t.isNotEmpty).join(' · ');
    final tlumene = AppTextStyles.meta.copyWith(color: palette.muted);

    final obsah = kompaktni
        ? _KompaktniObsah(order: order)
        : Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 15,
              vertical: Insets.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Změna od kolegy - tečka s tooltipem, co se změnilo.
                    if (zmena != null) ...[
                      TeckaZmenyZakazky(order: order),
                      const SizedBox(width: Insets.xs),
                    ],
                    Expanded(
                      child: Text(
                        order.id,
                        style: AppTextStyles.orderNumber.copyWith(
                          color: palette.text,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    // Číslo obálky s klíčem - podle něj se klíč vezme ze stolu,
                    // bez otevírání detailu.
                    if (order.obalka case final obalka?)
                      _ObalkaZnak(cislo: obalka.cislo, kod: obalka.kod),
                  ],
                ),
                const SizedBox(height: 7),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 9,
                  runSpacing: 6,
                  children: [
                    if (order.licensePlate.isEmpty)
                      const PlateChip(licensePlate: 'Bez SPZ')
                    else
                      SpzRamecek(licensePlate: order.licensePlate, maly: true),
                    Text(
                      order.model,
                      style: AppTextStyles.cardModel.copyWith(
                        color: palette.text,
                      ),
                    ),
                  ],
                ),
                // Typ zakázky má vlastní řádek. Ve Wrapu vedle modelu skákal
                // podle délky názvu - u krátkého se vešel vedle, u dlouhého
                // spadl pod něj - a karty pak nevypadaly stejně.
                if (order.typZakazky != null) ...[
                  const SizedBox(height: 6),
                  _TypChip(nazev: order.typZakazky!.nazev),
                ],
                const SizedBox(height: 5),
                Text(
                  order.customerName,
                  style: AppTextStyles.cardBody.copyWith(color: palette.muted2),
                ),
                if (zodpovida.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  _RadekSIkonou(
                    key: const Key('karta-zodpovida'),
                    ikona: Icons.person_outline_rounded,
                    text: zodpovida,
                    styl: tlumene,
                  ),
                ],
                // Pojistná událost - na klempírně rozhoduje o tom, kdo platí
                // a na čí schválení se čeká.
                if (order.pojisteniPopisek case final pojisteni?) ...[
                  const SizedBox(height: 3),
                  _RadekSIkonou(
                    ikona: Icons.shield_outlined,
                    text: pojisteni,
                    styl: tlumene,
                  ),
                ],
                // Co se opravuje - na klempírně podle toho člověk zakázku pozná
                // dřív než podle SPZ. Na kartě jen dva řádky, celé je v detailu.
                if (order.predmetOpravy case final predmet?) ...[
                  const SizedBox(height: 3),
                  _RadekSIkonou(
                    ikona: Icons.build_outlined,
                    text: predmet,
                    maxRadku: 2,
                    styl: AppTextStyles.cardBody.copyWith(color: palette.text),
                  ),
                ],
                const SizedBox(height: 9),
                // Dílenský stav v rámečku: kdy a kdo ho zahájil, vpravo plánované
                // dokončení z plánu klempírny (Jan 8. 12. 2026, stejně na webu).
                _RamecekStavu(order: order),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (order.heliosStatus case final helios?)
                      Flexible(child: _HeliosStitek(stav: helios)),
                    const Spacer(),
                    if (order.dueAt case final termin?)
                      Text(
                        '${order.isOverdue() ? 'po termínu' : 'do'} '
                        '${AppDateFormat.date(termin)}',
                        key: const Key('karta-termin'),
                        style: AppTextStyles.meta.copyWith(
                          color: order.isOverdue()
                              ? AppColors.danger
                              : palette.muted,
                          fontWeight: order.isOverdue()
                              ? FontWeight.w600
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Divider(height: 1, thickness: 1, color: palette.hairline),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        kdo,
                        key: kdo.isEmpty
                            ? null
                            : const Key('karta-zpracovatel'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tlumene,
                      ),
                    ),
                    const SizedBox(width: Insets.sm),
                    // Datum přijetí - podle něj se seznam řadí.
                    Text(
                      order.receivedAt == null
                          ? ''
                          : 'přij. ${AppDateFormat.dayMonthSmart(order.receivedAt!)}',
                      style: tlumene,
                    ),
                  ],
                ),
              ],
            ),
          );

    return _PressableCard(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // Změna od kolegy - teplé pozadí a proužek vlevo (přes obsah,
          // nic neposune).
          color: zmena != null ? barvyZmen.pozadiRadku : palette.card,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(
            color: jeVybrana ? AppColors.accent : palette.hairline,
            width: jeVybrana ? 2 : 1,
          ),
          boxShadow: palette.cardShadow,
        ),
        child: zmena == null
            ? obsah
            : Stack(
                children: [
                  obsah,
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    child: Container(
                      key: const Key('karta-zmena-prouzek'),
                      width: 3,
                      color: barvyZmen.akcent,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Tap feedback z návrhu: krátké scale(.994) místo Material ripplu -
/// stejné chování na iOS i Androidu.
class _PressableCard extends StatefulWidget {
  const _PressableCard({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  State<_PressableCard> createState() => _PressableCardState();
}

class _PressableCardState extends State<_PressableCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.994 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Typ zakázky - běžná, interní, klempířská. Nenápadný, protože u většiny
/// zakázek je běžný a pozornost patří stavu a termínu.
class _TypChip extends StatelessWidget {
  const _TypChip({required this.nazev});

  final String nazev;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Insets.sm, vertical: 2),
      // Názvy řad z Heliosu bývají dlouhé („Klempířsko-lakýrnické práce").
      // Na kartě se čte hlavně SPZ, model a termín, takže typ ustoupí do
      // zkráceného tvaru; celý je vidět v detailu zakázky.
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.42,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.badge),
        border: Border.all(color: palette.hairline2),
      ),
      child: Text(
        nazev,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
      ),
    );
  }
}

/// Řádek s malou ikonou vlevo - zodpovídá, pojišťovna, předmět opravy.
class _RadekSIkonou extends StatelessWidget {
  const _RadekSIkonou({
    super.key,
    required this.ikona,
    required this.text,
    required this.styl,
    this.maxRadku = 1,
  });

  final IconData ikona;
  final String text;
  final TextStyle styl;
  final int maxRadku;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(ikona, size: 13, color: context.palette.muted),
        ),
        const SizedBox(width: Insets.xs),
        Expanded(
          child: Text(
            text,
            maxLines: maxRadku,
            overflow: TextOverflow.ellipsis,
            style: styl,
          ),
        ),
      ],
    );
  }
}

/// Rámeček s dílenským stavem: tečka a název, pod ním malým písmem kdy
/// a kdo stav zahájil; vpravo plánované dokončení z plánu klempírny.
class _RamecekStavu extends StatelessWidget {
  const _RamecekStavu({required this.order});

  final ServiceOrder order;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final stav = order.stav;
    final zahajeni = order.historieStavu.firstOrNull;
    final plan = order.planKlempirny;
    final barvaNazvu = stav == null ? palette.muted : palette.text;
    // Probíhající stav (bez Dokončit) má modrou pulzující tečku jako
    // probíhající krok v detailu; dokončený (další nezahájen) zelenou
    // fajfku jako ve štítku stavu, bez stavu šedou tečku.
    final probiha = stav != null && zahajeni?.dokonceno == null;
    final dokonceno = stav != null && !probiha;
    final tecka = dokonceno
        ? const Icon(
            key: Key('karta-stav-dokonceno'),
            Icons.check_rounded,
            size: 14,
            color: AppColors.readyGreen,
          )
        : Container(
            key: Key(probiha ? 'karta-stav-probiha' : 'karta-stav-tecka'),
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: probiha ? AppColors.accent : palette.muted,
              shape: BoxShape.circle,
            ),
          );
    // Dokončený stav: kdy a kdo ho dokončil, jinak kdy a kdo zahájil.
    final kdy = dokonceno ? zahajeni?.dokonceno : zahajeni?.zadano;
    final kdyAKdo = [
      if (kdy != null)
        '${dokonceno ? 'dokončeno' : 'zahájeno'} '
            '${AppDateFormat.dayMonthSmart(kdy)} ${AppDateFormat.time(kdy)}',
      ?(dokonceno ? zahajeni?.dokoncil : zahajeni?.autor),
    ].join(' · ');

    return Container(
      key: const Key('karta-stav'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (probiha)
                      PulzBodu(barva: AppColors.accent, child: tecka)
                    else
                      tecka,
                    const SizedBox(width: Insets.sm),
                    // Změna stavu od kolegy - kroužek kolem a tooltip.
                    Flexible(
                      child: StavSeZmenou(
                        order: order,
                        child: Text(
                          stav?.nazev ?? 'Bez stavu',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.cardBody.copyWith(
                            color: barvaNazvu,
                            fontWeight: stav == null
                                ? FontWeight.w600
                                : FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (stav != null && kdyAKdo.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 15),
                    child: Text(
                      kdyAKdo,
                      key: const Key('karta-stav-kdo'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.metaSmall.copyWith(
                        color: palette.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (plan != null) ...[
            const SizedBox(width: Insets.sm),
            Tooltip(
              message:
                  'Klempírna ${obdobiPlanu(plan.od, plan.do_)}'
                  '${plan.hotovo ? ' · hotovo' : ''}',
              child: Container(
                key: const Key('karta-plan'),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color:
                        (plan.hotovo ? AppColors.readyGreen : AppColors.accent)
                            .withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      plan.hotovo
                          ? Icons.event_available_outlined
                          : Icons.event_outlined,
                      size: 13,
                      color: plan.hotovo
                          ? AppColors.readyGreen
                          : AppColors.accent,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      AppDateFormat.dayMonth(plan.do_),
                      style: AppTextStyles.metaSmall.copyWith(
                        color: plan.hotovo
                            ? AppColors.readyGreen
                            : AppColors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Karta zakázky na telefonu na šířku (návrh 15. 12. 2026): číslo
/// a přijetí, SPZ s modelem, zákazník · pojišťovna · zodpovídá, štítky
/// stavu dílny a Heliosu s termínem. Kolem 130 px - typ, předmět opravy,
/// plán klempírny a kdo / kdy u stavu jsou v detailu.
class _KompaktniObsah extends StatelessWidget {
  const _KompaktniObsah({required this.order});

  final ServiceOrder order;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tlumene = AppTextStyles.metaSmall.copyWith(color: palette.muted);
    final kdo = [
      order.customerName,
      order.pojisteniPopisek,
      order.mechanicName,
    ].nonNulls.where((t) => t.trim().isNotEmpty).join(' · ');
    final termin = order.dueAt;
    final poTerminu = order.isOverdue();
    const radek = SizedBox(height: 7);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (order.novaZmena != null) ...[
                TeckaZmenyZakazky(order: order),
                const SizedBox(width: Insets.xs),
              ],
              Expanded(
                child: Text(
                  order.id,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.orderNumber.copyWith(
                    fontSize: 12,
                    color: palette.muted2,
                  ),
                ),
              ),
              if (order.obalka case final obalka?) ...[
                _ObalkaZnak(cislo: obalka.cislo, kod: obalka.kod, maly: true),
                const SizedBox(width: Insets.sm),
              ],
              if (order.receivedAt case final prijato?)
                Text(
                  'přijato ${AppDateFormat.dayMonth(prijato)}',
                  style: tlumene.copyWith(fontSize: 11),
                ),
            ],
          ),
          radek,
          Row(
            children: [
              if (order.licensePlate.isEmpty)
                const PlateChip(licensePlate: 'Bez SPZ')
              else
                SpzRamecek(licensePlate: order.licensePlate, maly: true),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  order.model,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.cardModel.copyWith(
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
            ],
          ),
          radek,
          Text(
            kdo,
            key: const Key('karta-kdo'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tlumene,
          ),
          radek,
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: StavSeZmenou(
                        order: order,
                        child: StitekStavu(
                          key: const Key('karta-stav'),
                          zakazka: order,
                          fontSize: 12,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                        ),
                      ),
                    ),
                    if (order.heliosStatus case final helios?) ...[
                      const SizedBox(width: Insets.xs),
                      Flexible(
                        child: _HeliosStitek(stav: helios, kompaktni: true),
                      ),
                    ],
                  ],
                ),
              ),
              if (termin != null) ...[
                const SizedBox(width: Insets.sm),
                if (poTerminu)
                  Container(
                    key: const Key('karta-termin'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.isDarkMode
                          ? AppColors.danger.withValues(alpha: 0.2)
                          : const Color(0xFFFDE8E8),
                      borderRadius: BorderRadius.circular(Radii.badge),
                    ),
                    child: Text(
                      'po termínu ${AppDateFormat.dayMonth(termin)}',
                      style: AppTextStyles.badge.copyWith(
                        fontSize: 12,
                        color: context.isDarkMode
                            ? const Color(0xFFFFB4AB)
                            : const Color(0xFFB42318),
                      ),
                    ),
                  )
                else
                  Text(
                    'do ${AppDateFormat.dayMonth(termin)}',
                    key: const Key('karta-termin'),
                    style: tlumene,
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Stav zakázky v Heliosu - světle zelený štítek, ať je poznat, co je z ERP.
/// V kompaktní kartě vyšší (jako štítek stavu) a „Přijmuto“ modře.
class _HeliosStitek extends StatelessWidget {
  const _HeliosStitek({required this.stav, this.kompaktni = false});

  final String stav;
  final bool kompaktni;

  @override
  Widget build(BuildContext context) {
    final tmava = context.isDarkMode;
    if (kompaktni) {
      final prijmuto = stav.trim().toLowerCase() == 'přijmuto';
      final (pozadi, text) = switch ((prijmuto, tmava)) {
        (true, false) => (const Color(0xFFE4EEFB), const Color(0xFF174F96)),
        (true, true) => (
          AppColors.accent.withValues(alpha: 0.18),
          const Color(0xFFB5D3F7),
        ),
        (false, false) => (const Color(0xFFDDF3E5), const Color(0xFF1E6B3C)),
        (false, true) => (
          AppColors.heliosGreenOnDark.withValues(alpha: 0.14),
          AppColors.heliosGreenOnDark,
        ),
      };
      return Tooltip(
        message: 'Stav v Heliosu',
        child: Container(
          key: const Key('karta-helios'),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: pozadi,
            borderRadius: BorderRadius.circular(Radii.badge),
          ),
          child: Text(
            stav,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.badge.copyWith(fontSize: 12, color: text),
          ),
        ),
      );
    }
    // Tmavá zelená by na tmavém pozadí zanikla.
    final zelena = tmava ? AppColors.heliosGreenOnDark : AppColors.heliosGreen;
    return Tooltip(
      message: 'Stav v Heliosu',
      child: Container(
        key: const Key('karta-helios'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: zelena.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(Radii.badge),
        ),
        child: Text(
          stav,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.badge.copyWith(fontSize: 11, color: zelena),
        ),
      ),
    );
  }
}
