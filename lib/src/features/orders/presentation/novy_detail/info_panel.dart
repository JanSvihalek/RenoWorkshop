import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formats.dart';
import '../../../../core/utils/kontakt_odkazy.dart';
import '../../../../core/utils/stari_vozu.dart';
import '../../../akce/presentation/akce_providers.dart';
import '../../../akce/presentation/stitek_kampane.dart';
import '../../../material/presentation/dily_v_hlavicce.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../domain/entities/plan_klempirny.dart';
import '../../domain/entities/service_order.dart';
import '../widgets/fotka_mista.dart';
import '../widgets/obalka_klice.dart';
import 'akce_detailu.dart';
import 'barvy_noveho_detailu.dart';
import 'menu_detailu.dart';

/// Údaje o zakázce v tmavém panelu (tablet) nebo hlavičce (telefon) nového
/// detailu: vůz, zákazník, pojišťovna, poradce, kde stojí, zpracovává,
/// obálka, středisko, dokončení a tlačítka Příjem / Převzít. Akce jsou stejné
/// jako v původním detailu ([AkceDetailu]). Na webu `InfoPanel.tsx`.
///
/// „Skrýt údaje“ (menu ⋯, stejná volba jako v původním detailu) schová
/// řádky pod vozem.
class InfoPanel extends ConsumerWidget {
  const InfoPanel({
    super.key,
    required this.order,
    required this.akce,
    this.telefon = false,
    this.onMaterial,
  });

  final ServiceOrder order;
  final AkceDetailu akce;

  /// Klepnutí na Náhradní díly - záložka Materiál.
  final VoidCallback? onMaterial;

  /// Hlavička telefonu: menu ⋯ v záhlaví, popisky vedle hodnot, VIN mezi
  /// řádky, bez Dokončení (je u průběhu).
  final bool telefon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final dnes = ref.watch(dnesProvider);
    final skryt = ref.watch(nastaveniProvider.select((n) => n.skrytUdaje));
    final tlumene = AppTextStyles.metaSmall.copyWith(color: b.panelTextTlumeny);
    final mono = TextStyle(
      fontFamily: AppFonts.mono,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: b.panelText,
    );
    // Údaje blíž k sobě (Jan 8. 12. 2026) - mezery jako na webu.
    Widget cara() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Divider(height: 1, thickness: 1, color: b.panelLinka),
    );

    // Klepnutí na SPZ nebo VIN hodnotu zkopíruje (Jan 8. 12. 2026) - bez
    // zvláštního tlačítka Kopírovat. Stejně na webu.
    Widget kopirovatelne(String hodnota, String hlaska, Widget dite) {
      if (hodnota.isEmpty) return dite;
      return Tooltip(
        message: 'Klepnutím zkopírujete',
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () {
            Clipboard.setData(ClipboardData(text: hodnota));
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(hlaska)));
          },
          child: dite,
        ),
      );
    }

    // --- Zakázka: číslo, odkaz pro zákazníka, štítky ------------------------
    final zakazka = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (akce.onBack case final zpet?) ...[
          SizedBox.square(
            dimension: RozmeryNovehoDetailu.dotyk,
            child: IconButton(
              key: const Key('novy-detail-zpet'),
              tooltip: 'Zpět',
              onPressed: zpet,
              style: IconButton.styleFrom(
                backgroundColor: b.panelTlacitko,
                foregroundColor: b.panelText,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    RozmeryNovehoDetailu.zaobleniTlacitka,
                  ),
                ),
              ),
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Zakázka', style: tlumene),
              Text(
                order.id,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono.copyWith(fontSize: 15),
              ),
              // Stav Helios pod číslem - na telefonu i tabletu, stejně
              // na webu (Jan 8. 12. 2026; dřív na tabletu v horní liště).
              if (order.heliosStatus != null)
                Padding(
                  key: const Key('nd-helios-hlavicka'),
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: b.zelena,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Helios: ${order.heliosStatus}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tlumene,
                        ),
                      ),
                    ],
                  ),
                ),
              // Odkaz pro zákazníka je v menu ⋯ (Jan 7. 12. 2026); odkaz
              // do Heliosu, který je na jeho místě na webu, v appce nemá
              // smysl.
              if (!order.jeAktivni || akce.jenCteni)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      if (!order.jeAktivni)
                        const _Stitek('Ukončená', key: Key('nd-ukoncena')),
                      if (akce.jenCteni)
                        const _Stitek('Jen čtení', key: Key('nd-jen-cteni')),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (telefon) MenuDetailu(order: order, akce: akce, barva: b.panelText),
      ],
    );

    // --- Vůz ------------------------------------------------------------
    final registrace = order.prvniRegistrace;
    final vuzRadky = <Widget>[
      if (registrace != null)
        Text(
          '1. reg. ${registraceSeStarim(registrace, dnes, AppDateFormat.date)}',
          key: const Key('nd-registrace'),
          style: tlumene,
        ),
      Text(
        'Barva ${popisBarvy(order) ?? '—'}',
        key: const Key('nd-barva'),
        style: tlumene,
      ),
      if (order.kampanePodleStari.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final kampan in order.kampanePodleStari)
                StitekKampane(
                  key: Key('nd-kampan-${kampan.id}'),
                  druh: DruhStitku.podleStari,
                  maly: true,
                  popisek: kampan.nazev,
                  nadpis: kampan.nazev,
                  podrobnosti: kampan.text.trim().isEmpty
                      ? 'Vůz do kampaně spadá podle stáří od první registrace.'
                      : kampan.text.trim(),
                ),
            ],
          ),
        ),
    ];
    final model = Text(
      order.model,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.cardBody.copyWith(
        color: b.panelText,
        fontWeight: FontWeight.w700,
        fontSize: 16,
      ),
    );
    final vin = Align(
      alignment: Alignment.centerLeft,
      child: kopirovatelne(
        order.vin,
        'VIN zkopírován',
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              order.vin.isEmpty ? '—' : order.vin,
              key: const Key('nd-vin'),
              style: mono,
            ),
          ),
        ),
      ),
    );
    final spz = order.licensePlate.trim();
    final vuz = telefon
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              kopirovatelne(
                spz,
                'SPZ zkopírována',
                SpzStitek(spz: order.licensePlate, velky: false),
              ),
              const SizedBox(width: 12),
              Expanded(
                // VIN hned pod modelem - všude stejně (Jan 8. 12. 2026).
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [model, vin, ...vuzRadky],
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              kopirovatelne(
                spz,
                'SPZ zkopírována',
                SpzStitek(spz: order.licensePlate),
              ),
              const SizedBox(height: 8),
              model,
              vin,
              ...vuzRadky,
            ],
          );

    // --- Zákazník -------------------------------------------------------
    final kontakt = order.prebirajici;
    final telefonKontaktu = odkazTelefon(kontakt?.telefon);
    final emailKontaktu = odkazEmail(kontakt?.email);
    final podZakaznikem = [
      if (telefon && order.ico != null) 'IČO ${order.ico}',
      if (kontakt != null && kontakt.jmeno.isNotEmpty) kontakt.jmeno,
    ].join(' · ');
    final zakaznik = Column(
      key: const Key('nd-zakaznik'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PopisekPanelu(ikona: Icons.business_outlined, text: 'Zákazník'),
        Text(
          order.customerName.isEmpty ? 'Neuvedeno' : order.customerName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.cardBody.copyWith(
            color: b.panelText,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (podZakaznikem.isNotEmpty) Text(podZakaznikem, style: tlumene),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _KontaktTlacitko(
                key: const Key('nd-volat'),
                text: 'Telefon',
                akce: 'Volat',
                zkopirovano: 'Telefon zkopírován',
                odkaz: telefonKontaktu,
                hodnota: kontakt?.telefon,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KontaktTlacitko(
                key: const Key('nd-email'),
                text: 'E-mail',
                akce: 'Napsat',
                zkopirovano: 'E-mail zkopírován',
                odkaz: emailKontaktu,
                hodnota: kontakt?.email,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TlacitkoPanelu(
                key: const Key('nd-karta-vozu'),
                text: telefon ? 'Karta vozu' : 'Karta',
                vysoke: true,
                onTap: akce.onKartaVozu,
              ),
            ),
          ],
        ),
      ],
    );

    // --- Řádky údajů ----------------------------------------------------
    final kdo = order.zpracovatel;
    final obalka = order.obalka;
    final mistoOd = [
      if (order.bayAt != null) 'od ${AppDateFormat.dateTime(order.bayAt!)}',
      ?order.bayBy,
    ].join(' · ');
    final zarazeni = [
      if (order.typZakazky case final typ?)
        'Řada ${typ.kod.split('/').first} ${typ.nazev}',
      if (order.department != null) 'Stř. ${order.departmentLabel}',
    ].join(' · ');
    final dokonceni = order.dueAt;
    final poTerminu = order.isOverdue();
    final radky = <Widget>[
      if (order.pojistovna != null || order.lzePlanovatKlempirnu)
        _Udaj(
          key: const Key('nd-pojistovna'),
          ikona: Icons.verified_user_outlined,
          popisek: 'Pojišťovna',
          hodnota: [
            order.pojistovna ?? 'Neuvedena',
            if (order.cisloPojistneUdalosti case final pu?) 'PU $pu',
          ].join(' · '),
          telefon: telefon,
        ),
      _Udaj(
        key: const Key('nd-poradce'),
        ikona: Icons.person_outline,
        // Všude „Zodpovídá“ jako v Heliosu (Jan 8. 12. 2026).
        popisek: ServiceOrder.rolePopisek,
        hodnota: order.mechanicName ?? 'Neuvedeno',
        telefon: telefon,
      ),
      _Udaj(
        key: const Key('nd-kde-stoji'),
        ikona: Icons.place_outlined,
        popisek: 'Kde stojí',
        hodnota: order.bay ?? 'Neuvedeno',
        uvod: order.bay == null
            ? null
            : FotkaMista(orderId: order.id, od: order.bayAt, mezera: 10),
        pod: mistoOd.isEmpty ? null : mistoOd,
        telefon: telefon,
        akce: [
          if (akce.onZadatMisto case final zadat?)
            TlacitkoPanelu(
              key: const Key('nd-kde-stoji-zmenit'),
              maly: telefon,
              vUdaji: true,
              text: order.bay == null ? 'Zadat' : 'Změnit',
              onTap: zadat,
            ),
        ],
      ),
      // Skupina a člověk jako dva údaje, každý se svým tlačítkem (Jan
      // 11. 12. 2026, dřív pod sebou v jednom údaji).
      _Udaj(
        key: const Key('nd-zpracovava'),
        ikona: Icons.build_outlined,
        popisek: 'Zpracovává',
        hodnota: order.skupina?.nazev ?? 'Bez skupiny',
        telefon: telefon,
        akce: [
          if (akce.onSkupina case final skupina?)
            TlacitkoPanelu(
              key: const Key('nd-skupina-zmenit'),
              maly: telefon,
              vUdaji: true,
              text: order.skupina == null ? 'Zadat' : 'Změnit',
              tooltip: 'Skupina (Příjem, Dílna)',
              onTap: skupina,
            ),
        ],
      ),
      _Udaj(
        key: const Key('nd-pracovnik'),
        ikona: Icons.person_outline,
        popisek: 'Pracovník',
        hodnota: kdo?.jmeno ?? 'nikdo',
        barvaHodnoty: kdo == null ? b.panelJantar : null,
        telefon: telefon,
        akce: [
          if (akce.onZpracovatel case final zpracovatel?)
            TlacitkoPanelu(
              key: const Key('nd-zpracovatel-zmenit'),
              maly: telefon,
              vUdaji: true,
              text: kdo == null ? 'Zadat' : 'Předat',
              tooltip: 'Kdo zakázku zpracovává',
              onTap: zpracovatel,
            ),
        ],
      ),
      _Udaj(
        key: const Key('nd-obalka'),
        ikona: Icons.vpn_key_outlined,
        popisek: 'Obálka s klíčem',
        hodnota: obalka == null ? 'Nepřiřazena' : '',
        hodnotaWidget: obalka == null
            ? null
            : CisloObalky(obalka: obalka, barva: b.panelText, velikost: 22),
        barvaHodnoty: obalka == null ? b.panelJantar : null,
        // Bez „klíč bez obálky“ - říká totéž co Nepřiřazena (Jan 11. 12.).
        telefon: telefon,
        akce: [
          if ((obalka, akce.onPriraditObalku, akce.onUvolnitObalku) case (
            null,
            final priradit?,
            _,
          ))
            TlacitkoPanelu(
              key: const Key('nd-obalka-priradit'),
              maly: telefon,
              vUdaji: true,
              text: 'Přiřadit',
              onTap: priradit,
            )
          else if ((obalka, akce.onUvolnitObalku) case (_?, final uvolnit?))
            TlacitkoPanelu(
              key: const Key('nd-obalka-uvolnit'),
              maly: telefon,
              vUdaji: true,
              text: 'Uvolnit',
              onTap: uvolnit,
            ),
        ],
      ),
      if (zarazeni.isNotEmpty)
        _Udaj(
          key: const Key('nd-stredisko'),
          ikona: Icons.warehouse_outlined,
          popisek: 'Středisko',
          hodnota: zarazeni,
          telefon: telefon,
        ),
      if (!telefon && dokonceni != null)
        _Udaj(
          key: const Key('nd-dokonceni'),
          ikona: Icons.event_outlined,
          popisek: 'Dokončení',
          hodnota: [
            AppDateFormat.date(dokonceni),
            if (poTerminu) 'po termínu' else zbyvaDo(dokonceni, dnes),
          ].where((t) => t.isNotEmpty).join(' · '),
          barvaHodnoty: poTerminu ? b.panelJantar : null,
          telefon: false,
        ),
    ];

    // --- Příjem a převzetí -----------------------------------------------
    final tlacitka = [
      if (akce.onPrijem case final prijem?)
        Expanded(
          child: TlacitkoPanelu(
            key: const Key('nd-prijem'),
            text: 'Příjem zakázky',
            vysoke: true,
            obrysove: true,
            onTap: prijem,
          ),
        ),
      if (akce.onPrevzit case final prevzit?)
        Expanded(
          child: TlacitkoPanelu(
            key: const Key('nd-prevzit'),
            text: 'Převzít zakázku',
            vysoke: true,
            obrysove: true,
            onTap: prevzit,
          ),
        ),
    ];
    final spodek = tlacitka.isEmpty
        ? null
        : Row(
            children: [
              for (final (i, t) in tlacitka.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                t,
              ],
            ],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        zakazka,
        SizedBox(height: telefon ? 10 : 12),
        vuz,
        // Náhradní díly hned pod vozem na každé šířce (Jan 11. 12. 2026),
        // zůstávají i při Skrýt údaje. Bez dílů nic.
        DilyVHlavicce(
          orderId: order.id,
          onTap: onMaterial,
          ted: dnes,
          odsazeni: const EdgeInsets.only(top: 10),
          kompaktni: telefon,
        ),
        // Skrýt / Zobrazit údaje - jako v původním detailu (volba na
        // účtu), schová řádky pod vozem.
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('nd-skryt-udaje'),
            onPressed: () =>
                ref.read(nastaveniProvider.notifier).zmenSkrytUdaje(!skryt),
            iconAlignment: IconAlignment.end,
            icon: Icon(
              skryt
                  ? Icons.keyboard_arrow_down_rounded
                  : Icons.keyboard_arrow_up_rounded,
              size: 18,
            ),
            label: Text(skryt ? 'Zobrazit údaje' : 'Skrýt údaje'),
            style: TextButton.styleFrom(
              foregroundColor: b.panelAkcent,
              minimumSize: const Size(0, 36),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: AppTextStyles.metaSmall.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        if (!skryt) ...[
          cara(),
          zakaznik,
          cara(),
          // Na telefonu mřížka o dvou sloupcích - kratší hlavička (Jan
          // 11. 12. 2026), na tabletu pod sebou.
          // Mezi řádky mřížky čára pod každým sloupcem zvlášť (Jan
          // 11. 12. 2026, jako v návrhu).
          if (telefon)
            for (var i = 0; i < radky.length; i += 2) ...[
              if (i > 0)
                Padding(
                  key: Key('nd-udaj-cara-$i'),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: b.panelLinka,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: b.panelLinka,
                        ),
                      ),
                    ],
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: radky[i]),
                  const SizedBox(width: 12),
                  Expanded(
                    child: i + 1 < radky.length
                        ? radky[i + 1]
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ]
          else
            // Mezi údaji čára (Jan 11. 12. 2026, jako v návrhu).
            for (final (i, r) in radky.indexed) ...[
              if (i > 0)
                Padding(
                  key: Key('nd-udaj-cara-$i'),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, thickness: 1, color: b.panelLinka),
                ),
              r,
            ],
        ],
        if (spodek != null) ...[const SizedBox(height: 18), spodek],
      ],
    );
  }
}

/// Jeden údaj v panelu: ikona s popiskem, pod ním hodnota (a řádek pod
/// ní), tlačítko vpravo vedle hodnoty. Na telefonu je údaj buňkou mřížky
/// o dvou sloupcích (Jan 11. 12. 2026) s menším tlačítkem.
class _Udaj extends StatelessWidget {
  const _Udaj({
    super.key,
    required this.ikona,
    required this.popisek,
    required this.hodnota,
    required this.telefon,
    this.hodnotaWidget,
    this.barvaHodnoty,
    this.pod,
    this.akce = const [],
    this.uvod,
  });

  /// Ikona před popiskem (Jan 11. 12. 2026).
  final IconData ikona;
  final String popisek;

  /// Před hodnotou - fotka místa.
  final Widget? uvod;
  final String hodnota;
  final Widget? hodnotaWidget;
  final Color? barvaHodnoty;
  final String? pod;
  final bool telefon;
  final List<Widget> akce;

  static TextStyle styl(BarvyNovehoDetailu b) => AppTextStyles.cardBody
      .copyWith(color: b.panelText, fontWeight: FontWeight.w600, fontSize: 14);

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    final tlumene = AppTextStyles.metaSmall.copyWith(color: b.panelTextTlumeny);
    final hodnotaText =
        hodnotaWidget ??
        Text(
          hodnota,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: styl(b).copyWith(color: barvaHodnoty),
        );
    final nadpis = PopisekPanelu(ikona: ikona, text: popisek);
    final hodnoty = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        hodnotaText,
        if (pod case final p?)
          Text(
            p,
            maxLines: telefon ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: tlumene,
          ),
      ],
    );
    // Bez rámečků (Jan 11. 12. 2026: rušivé), tlačítka všechna stejně
    // široká. Na tabletu tlačítko svisle uprostřed vedle popisku
    // i hodnoty, na telefonu popisek nahoře a pod ním hodnota s tlačítkem.
    if (!telefon) {
      return Row(
        children: [
          ?uvod,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [nadpis, const SizedBox(height: 2), hodnoty],
            ),
          ),
          for (final a in akce) ...[const SizedBox(width: 8), a],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        nadpis,
        const SizedBox(height: 2),
        Row(
          children: [
            ?uvod,
            Expanded(child: hodnoty),
            for (final a in akce) ...[const SizedBox(width: 6), a],
          ],
        ),
      ],
    );
  }
}

/// Popisek v panelu s ikonou před ním (Jan 11. 12. 2026) - údaje,
/// Zákazník, Náhradní díly. Na webu `.nd-popisek-ikona`.
class PopisekPanelu extends StatelessWidget {
  const PopisekPanelu({super.key, required this.ikona, required this.text});

  final IconData ikona;
  final String text;

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(ikona, size: 14, color: b.panelTextTlumeny),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.metaSmall.copyWith(color: b.panelTextTlumeny),
          ),
        ),
      ],
    );
  }
}

/// Štítek v panelu - Ukončená, Jen čtení.
class _Stitek extends StatelessWidget {
  const _Stitek(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: b.panelLinka),
      ),
      child: Text(
        text,
        style: AppTextStyles.metaSmall.copyWith(
          fontSize: 11,
          color: b.panelTextTlumeny,
        ),
      ),
    );
  }
}

/// Telefon / E-mail. Na telefonu klepnutí rovnou volá nebo píše, nabídku
/// s hodnotou otevře dlouhé podržení. Na tabletu (panel) otevře nabídku
/// hned klepnutí: celé číslo / e-mail, Volat / Napsat a Kopírovat. Bez
/// kontaktu zašedlé. Na webu `KontaktTlacitka` v InfoPanel.tsx.
class _KontaktTlacitko extends ConsumerWidget {
  const _KontaktTlacitko({
    super.key,
    required this.text,
    required this.akce,
    required this.zkopirovano,
    required this.odkaz,
    required this.hodnota,
  });

  final String text;

  /// Akce v nabídce - Volat / Napsat.
  final String akce;
  final String zkopirovano;
  final Uri? odkaz;
  final String? hodnota;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final odkaz = this.odkaz;
    final hodnota = this.hodnota;
    if (odkaz == null || hodnota == null) {
      return TlacitkoPanelu(text: text, vysoke: true, onTap: null);
    }
    void otevri() => otevriKontakt(context, ref, odkaz, hodnota);
    return Builder(
      builder: (tlacitko) => TlacitkoPanelu(
        text: text,
        vysoke: true,
        // Nabídka s číslem, Volat / Napsat a Kopírovat všude - i na
        // telefonu (Jan 8. 12. 2026; dřív tam klepnutí rovnou volalo).
        onTap: () => _nabidka(tlacitko, otevri, hodnota),
        onLongPress: () => _nabidka(tlacitko, otevri, hodnota),
      ),
    );
  }

  Future<void> _nabidka(
    BuildContext tlacitko,
    VoidCallback otevri,
    String hodnota,
  ) async {
    final b = BarvyNovehoDetailu.of(tlacitko);
    final box = tlacitko.findRenderObject()! as RenderBox;
    final prekryv =
        Overlay.of(tlacitko).context.findRenderObject()! as RenderBox;
    final misto = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(box.size.bottomLeft(Offset.zero), ancestor: prekryv),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: prekryv),
      ),
      Offset.zero & prekryv.size,
    );
    final styl = AppTextStyles.cardBody.copyWith(color: b.panelText);
    final zpravy = ScaffoldMessenger.of(tlacitko);
    final volba = await showMenu<String>(
      context: tlacitko,
      position: misto,
      color: b.panel,
      items: [
        PopupMenuItem<String>(
          key: const Key('nd-kontakt-hodnota'),
          enabled: false,
          child: Text(
            hodnota,
            style: styl.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        PopupMenuItem<String>(
          key: const Key('nd-kontakt-akce'),
          value: 'akce',
          child: Text(akce, style: styl),
        ),
        PopupMenuItem<String>(
          key: const Key('nd-kontakt-kopirovat'),
          value: 'kopirovat',
          child: Text('Kopírovat', style: styl),
        ),
      ],
    );
    switch (volba) {
      case 'akce':
        otevri();
      case 'kopirovat':
        unawaited(Clipboard.setData(ClipboardData(text: hodnota)));
        zpravy
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(zkopirovano)));
    }
  }
}

/// Tlačítko v tmavém panelu - nikdy plné modré (to má jen Dokončit).
/// Dotykový cíl aspoň 44 px.
class TlacitkoPanelu extends StatelessWidget {
  const TlacitkoPanelu({
    super.key,
    required this.text,
    required this.onTap,
    this.onLongPress,
    this.ikona,
    this.jenIkona = false,
    this.vysoke = false,
    this.obrysove = false,
    this.maly = false,
    this.vUdaji = false,
    this.tooltip,
  });

  final String text;

  /// `null` = nejde (chybí kontakt) - tlačítko je vidět, jen zašedlé.
  final VoidCallback? onTap;

  /// Dlouhé podržení - nabídka s hodnotou u Telefon / E-mail.
  final VoidCallback? onLongPress;
  final IconData? ikona;
  final bool jenIkona;

  /// Plná výška 44 px (Volat, Příjem); jinak menší v řádku údaje.
  final bool vysoke;

  /// Jen okraj - Příjem a Převzít dole v panelu.
  final bool obrysove;

  /// Menší - v buňce mřížky na telefonu (Jan 11. 12. 2026).
  final bool maly;

  /// U údaje v panelu (Kde stojí, Zpracovává…) - všechna stejně široká,
  /// ne podle textu (Jan 11. 12. 2026).
  final bool vUdaji;

  /// Šířka tlačítek u údajů - vejde se Přiřadit i Uvolnit.
  static const sirkaUUdaje = 84.0;
  static const sirkaUUdajeMala = 72.0;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    final styl = TextButton.styleFrom(
      foregroundColor: b.panelText,
      disabledForegroundColor: b.panelTextTlumeny.withValues(alpha: 0.6),
      backgroundColor: obrysove ? Colors.transparent : b.panelTlacitko,
      minimumSize: Size(
        vysoke ? 0 : (maly ? 36 : 44),
        vysoke ? 44 : (maly ? 32 : 36),
      ),
      padding: EdgeInsets.symmetric(horizontal: jenIkona || maly ? 8 : 12),
      // Malé tlačítko v řádku údaje bez neviditelného okraje na 48 px -
      // jinak by každý řádek s tlačítkem zbytečně narostl.
      tapTargetSize: vysoke
          ? MaterialTapTargetSize.padded
          : MaterialTapTargetSize.shrinkWrap,
      textStyle: AppTextStyles.metaSmall.copyWith(fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          RozmeryNovehoDetailu.zaobleniTlacitka,
        ),
        side: obrysove
            ? BorderSide(color: b.panelLinka, width: 1.5)
            : BorderSide.none,
      ),
    );
    final tlacitko = jenIkona && ikona != null
        ? TextButton(
            onPressed: onTap,
            onLongPress: onLongPress,
            style: styl,
            child: Icon(ikona, size: 18, semanticLabel: text),
          )
        : TextButton(
            onPressed: onTap,
            onLongPress: onLongPress,
            style: styl,
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          );
    final popis = tooltip ?? (jenIkona ? text : null);
    final sirka = vUdaji ? (maly ? sirkaUUdajeMala : sirkaUUdaje) : null;
    final hotove = sirka == null
        ? tlacitko
        : SizedBox(width: sirka, child: tlacitko);
    return popis == null ? hotove : Tooltip(message: popis, child: hotove);
  }
}

/// SPZ jako tabulka: bílý štítek s modrým proužkem vlevo, mono písmo.
class SpzStitek extends StatelessWidget {
  const SpzStitek({super.key, required this.spz, this.velky = true});

  final String spz;
  final bool velky;

  @override
  Widget build(BuildContext context) {
    final barvy = BarvyNovehoDetailu.of(context);
    return Container(
      key: const Key('novy-detail-spz'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF0E1B2C), width: 1.5),
      ),
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: velky ? 10 : 7, color: barvy.spzProuzek),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: velky ? 14 : 10,
                vertical: velky ? 6 : 4,
              ),
              child: Text(
                spz.isEmpty ? '—' : spz,
                style: TextStyle(
                  fontFamily: AppFonts.mono,
                  fontSize: velky ? 26 : 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                  // SPZ je vždy na bílém - text navy i v tmavém vzhledu.
                  color: const Color(0xFF0E1B2C),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Řádek ve Zpracovává: skupina, nebo člověk, a vpravo jeho tlačítko.
/// Barva v panelu - stejný kód laku jako v Průběhu opravy: ručně zadaný
/// v plánovači, jinak barva vozu z Heliosu (s názvem, když kód sedí).
@visibleForTesting
String? popisBarvy(ServiceOrder order) {
  final barva = order.barvaVozu;
  final kod = kodLakuZakazky(order.planKlempirny, barva);
  if (kod == null) return null;
  return barva != null && barva.kod == kod ? barva.popis : kod;
}
