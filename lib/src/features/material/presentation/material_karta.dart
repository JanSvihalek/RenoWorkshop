import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/dimens.dart';
import '../../../core/utils/date_formats.dart';
import '../../orders/domain/repositories/service_order_repository.dart';
import '../../orders/presentation/controllers/orders_providers.dart';
import '../../orders/presentation/widgets/detail_cards.dart';
import '../data/material_data_source.dart';
import '../domain/material_zakazky.dart';

/// Materiál zakázky. Zdroj bez materiálu (starší služba) vrátí nic.
final materialZakazkyProvider = FutureProvider.autoDispose
    .family<MaterialZakazky?, String>((ref, orderId) async {
      final zdroj = ref.watch(serviceOrderDataSourceProvider);
      if (zdroj is! MaterialDataSource) return null;
      try {
        return await (zdroj as MaterialDataSource).materialZakazky(orderId);
      } on ServiceOrderException {
        rethrow;
      } catch (chyba) {
        throw ServiceOrderException('Materiál se nepodařilo načíst: $chyba');
      }
    });

/// Řádky pod číslem Objednáno (Jan 10. 12.): od kdy se čeká na nedodané
/// („Od 24. 11.“) a kolik objednaných dílů už přišlo a kdy naposledy
/// („Dodáno 3 z 5 · 26. 11.“). Jako na webu (`radkyObjednano`).
List<String> radkyObjednano(MaterialZakazky m, {DateTime? ted}) {
  String den(DateTime d) => AppDateFormat.dayMonthSmart(d, now: ted);
  final posledni = m.dodanoPosledni;
  final kdy = m.dodanoOdDodavatele > 0 && posledni != null
      ? ' · ${den(posledni)}'
      : '';
  return [
    if (m.objednano > 0 && m.cekaOd != null) 'Od ${den(m.cekaOd!)}',
    if (m.objednanoUDodavatele > 0)
      'Dodáno ${m.dodanoOdDodavatele} z ${m.objednanoUDodavatele}$kdy',
  ];
}

/// Předložka před číslem: „ze 6“ (šesti), „z 5“ (pěti) - podle toho, jak
/// se číslo čte. Ze před dvou, tří, čtyř, šesti, sedmi (i desítkami
/// a stovkami z nich) a před sta. Jako na webu (`predlozkaZ`).
String predlozkaZ(int n) {
  var k = n.abs();
  while (k >= 1000) {
    k ~/= 1000;
  }
  if (k >= 100) {
    if (k < 200) return 'ze';
    k ~/= 100;
  } else if (k >= 20) {
    k ~/= 10;
  }
  return const {2, 3, 4, 6, 7, 12, 13, 14, 16, 17}.contains(k) ? 'ze' : 'z';
}

/// Text prvku Náhradní díly v hlavičce nového detailu (Jan 11. 12. 2026):
/// na kolik dílů se čeká (nevyřízené, které nejsou na skladě, a objednané
/// u dodavatele) a z kolika, nebo že jsou všechny k dispozici. Bez dílů
/// null. Jako na webu (`souhrnDilu`).
({String nadpis, String radek, bool vse})? souhrnDilu(
  MaterialZakazky? m, {
  DateTime? ted,
}) {
  if (m == null || m.pozadano == 0) return null;
  final ceka = (m.pozadano - m.kDispozici).clamp(0, m.pozadano);
  if (ceka == 0) {
    final n = m.pozadano;
    return (
      nadpis: n == 1
          ? 'Díl je k dispozici'
          : n < 5
          ? 'Všechny $n díly k dispozici'
          : 'Všech $n dílů k dispozici',
      radek: [
        if (m.vRezervaci > 0) '${m.vRezervaci} v rezervaci',
        if (m.vydano > 0) '${m.vydano} vydáno',
        if (m.nevyrizenoSkladem > 0) '${m.nevyrizenoSkladem} na skladě',
      ].join(' · '),
      vse: true,
    );
  }
  final nevyrizeno = (ceka - m.objednano).clamp(0, ceka);
  return (
    nadpis: 'Čeká se na $ceka ${predlozkaZ(m.pozadano)} ${m.pozadano}',
    radek: [
      if (nevyrizeno > 0) '$nevyrizeno nevyřízeno',
      if (m.objednano > 0) '${m.objednano} objednáno',
      if (m.objednano > 0 && m.cekaOd != null)
        'od ${AppDateFormat.dayMonthSmart(m.cekaOd!, now: ted)}',
    ].join(' · '),
    vse: false,
  );
}

/// Skupina dílů - dlaždice a úsek pruhu. Barvy jako pásma vytížení
/// v plánovači a na webu (--vyt-*): červená, oranžová, modrá, zelená.
enum _Skupina {
  nevyrizeno('Nevyřízeno'),
  objednano('Objednáno'),
  rezervace('V rezervaci'),
  vydano('Vydáno');

  const _Skupina(this.nazev);

  final String nazev;

  int pocet(MaterialZakazky m) => switch (this) {
    nevyrizeno => m.nevyrizeno,
    objednano => m.objednano,
    rezervace => m.vRezervaci,
    vydano => m.vydano,
  };

  ({Color pruh, Color text, Color pozadi}) barvy(bool tmava) => switch (this) {
    nevyrizeno => (
      pruh: tmava ? const Color(0xFFFF7A7A) : const Color(0xFFC62828),
      text: tmava ? const Color(0xFFFF7A7A) : const Color(0xFFB71C1C),
      pozadi: tmava ? const Color(0x29FF7A7A) : const Color(0xFFFDE3E3),
    ),
    objednano => (
      pruh: tmava ? const Color(0xFFE8A93A) : const Color(0xFFE0A100),
      text: tmava ? const Color(0xFFE8A93A) : const Color(0xFF8A5A00),
      pozadi: tmava ? const Color(0x29E8A93A) : const Color(0xFFFFF1D6),
    ),
    rezervace => (
      pruh: AppColors.accent,
      text: tmava ? const Color(0xFF8CC0FF) : const Color(0xFF1F4F8F),
      pozadi: tmava ? const Color(0x294599FE) : const Color(0xFFEAF2FC),
    ),
    vydano => (
      pruh: tmava ? const Color(0xFF5FD38D) : const Color(0xFF2E9E5B),
      text: tmava ? const Color(0xFF5FD38D) : const Color(0xFF1B6E3C),
      pozadi: tmava ? const Color(0x295FD38D) : const Color(0xFFE3F5EA),
    ),
  };
}

/// Karta Materiál v detailu zakázky - načte si souhrn sama.
class MaterialZakazkyKarta extends ConsumerWidget {
  const MaterialZakazkyKarta({
    super.key,
    required this.orderId,
    this.aktivni = true,
  });

  final String orderId;

  /// Rozdělaná zakázka - jen u ní se materiál z Heliosu obnovuje.
  final bool aktivni;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final material = ref.watch(materialZakazkyProvider(orderId));
    return MaterialKarta(
      material: material.valueOrNull,
      aktivni: aktivni,
      nacita: material.isLoading && !material.hasValue,
      chyba: material.hasError && !material.hasValue,
      onZnovu: () => ref.invalidate(materialZakazkyProvider(orderId)),
    );
  }
}

/// Materiál - díly skladnické objednávky z Heliosu (Jan 10. 12. 2026):
/// celkem a kde jsou (nevyřízeno, objednáno, v rezervaci, vydáno), pod
/// tím pruh v poměru. Jako na webu (sekce.tsx `MaterialSekce`).
class MaterialKarta extends StatelessWidget {
  const MaterialKarta({
    super.key,
    required this.material,
    this.aktivni = true,
    this.nacita = false,
    this.chyba = false,
    this.onZnovu,
  });

  final MaterialZakazky? material;

  /// Z Heliosu se čtou jen rozdělané zakázky; ukončená si nechá poslední
  /// stav, ukončená před nasazením (10. 12. 2026) souhrn nemá.
  final bool aktivni;
  final bool nacita;
  final bool chyba;
  final VoidCallback? onZnovu;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final m = material;
    final aktualizovano = m?.aktualizovano;

    Widget text(String t) =>
        Text(t, style: AppTextStyles.cardBody.copyWith(color: palette.muted));

    // Obyčejná karta bez zeleného podkladu - jako Závady/úkony (Jan 10. 12.).
    return DetailCard(
      key: const Key('material-karta'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              SectionLabel('MATERIÁL'),
              SizedBox(width: Insets.sm),
              // Zkušební verze - počty se ještě ověřují (Jan 10. 12.).
              _Beta(),
            ],
          ),
          if (aktualizovano != null) ...[
            const SizedBox(height: 2),
            Text(
              'aktualizováno ${AppDateFormat.relativeDateTime(aktualizovano)}',
              style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
            ),
          ],
          const SizedBox(height: Insets.md),
          if (chyba)
            Row(
              children: [
                Expanded(child: text('Materiál se nepodařilo načíst.')),
                if (onZnovu != null)
                  TextButton(onPressed: onZnovu, child: const Text('Znovu')),
              ],
            )
          else if (nacita)
            text('Načítám materiál…')
          else if (m == null && !aktivni)
            text('Materiál se z Heliosu načítá jen u rozdělaných zakázek.')
          else if (m == null || m.pozadano == 0)
            text('Na sklad se k zakázce zatím nic nepožadovalo.')
          else ...[
            _Dlazdice(material: m),
            const SizedBox(height: Insets.md),
            PruhMaterialu(material: m),
          ],
        ],
      ),
    );
  }
}

/// Štítek BETA u nadpisu - oranžový jako „Objednáno“, jako na webu.
class _Beta extends StatelessWidget {
  const _Beta();

  @override
  Widget build(BuildContext context) {
    final barvy = _Skupina.objednano.barvy(context.isDarkMode);
    return Tooltip(
      message: 'Zkušební verze - počty se ještě ověřují',
      child: Container(
        key: const Key('material-beta'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
          color: barvy.pozadi,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          'BETA',
          style: AppTextStyles.metaSmall.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: barvy.text,
          ),
        ),
      ),
    );
  }
}

/// Celkem a čtyři skupiny - na širší kartě v řadě, na úzké po dvou.
class _Dlazdice extends StatelessWidget {
  const _Dlazdice({required this.material});

  final MaterialZakazky material;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tmava = context.isDarkMode;
    final m = material;
    final dlazdice = [
      _Dlazdice1(
        key: const Key('material-celkem'),
        popisek: 'ND celkem',
        pocet: m.pozadano,
        // V rezervaci + vydané + nevyřízené skladem (Jan 10. 12.).
        poznamky: ['K dispozici na skladě ${m.kDispozici}'],
        text: palette.text,
        popisekBarva: palette.muted,
        pozadi: palette.card,
        okraj: palette.hairline,
      ),
      for (final s in _Skupina.values)
        _Dlazdice1(
          key: Key('material-${s.name}'),
          popisek: s.nazev,
          pocet: s.pocet(m),
          poznamky: s == _Skupina.objednano ? radkyObjednano(m) : const [],
          text: s.barvy(tmava).text,
          popisekBarva: s.barvy(tmava).text,
          pozadi: s.barvy(tmava).pozadi,
        ),
    ];

    // Dlaždice v řádku mají stejnou výšku - Objednáno má pod číslem víc
    // řádků („Od…“, „Dodáno…“), ostatní se natáhnou k ní. Na webu to
    // dělá mřížka sama.
    Widget radek(List<Widget> dlazdiceRadku) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, d) in dlazdiceRadku.indexed) ...[
            if (i > 0) const SizedBox(width: Insets.sm),
            Expanded(child: d),
          ],
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final vRade = constraints.maxWidth >= 5 * 120 + 4 * Insets.sm;
        if (vRade) return radek(dlazdice);
        // Na úzké kartě je celkem přes celou šířku, skupiny po dvou.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            dlazdice[0],
            const SizedBox(height: Insets.sm),
            radek(dlazdice.sublist(1, 3)),
            const SizedBox(height: Insets.sm),
            radek(dlazdice.sublist(3, 5)),
          ],
        );
      },
    );
  }
}

class _Dlazdice1 extends StatelessWidget {
  const _Dlazdice1({
    super.key,
    required this.popisek,
    required this.pocet,
    required this.text,
    required this.popisekBarva,
    required this.pozadi,
    this.poznamky = const [],
    this.okraj,
  });

  final String popisek;
  final int pocet;

  /// Řádky pod číslem (u Objednáno „Od 24. 11.“, „Dodáno 3 z 5 · 26. 11.“).
  final List<String> poznamky;
  final Color text;
  final Color popisekBarva;
  final Color pozadi;
  final Color? okraj;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.md,
        vertical: Insets.md,
      ),
      decoration: BoxDecoration(
        color: pozadi,
        borderRadius: BorderRadius.circular(Radii.card),
        border: okraj == null ? null : Border.all(color: okraj!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            popisek,
            style: AppTextStyles.metaSmall.copyWith(color: popisekBarva),
          ),
          const SizedBox(height: 2),
          Text(
            '$pocet',
            style: AppTextStyles.cardBody.copyWith(
              fontSize: 26,
              height: 1.1,
              fontWeight: FontWeight.w700,
              color: text,
            ),
          ),
          for (final p in poznamky)
            Text(
              p,
              style: AppTextStyles.metaSmall.copyWith(color: popisekBarva),
            ),
        ],
      ),
    );
  }
}

/// Pruh v poměru skupin - prázdné skupiny v něm nejsou. V záložce
/// Materiál i v hlavičce nového detailu ([DilyVHlavicce]).
class PruhMaterialu extends StatelessWidget {
  const PruhMaterialu({
    super.key,
    required this.material,
    this.tmava,
    this.vyska = 10,
    this.klic = 'material-pruh',
  });

  final MaterialZakazky material;

  /// Barvy pro tmavý podklad - v tmavém panelu hlavičky vždy.
  final bool? tmava;
  final double vyska;

  /// Začátek klíčů úseků (`<klic>-<skupina>`).
  final String klic;

  @override
  Widget build(BuildContext context) {
    final tmava = this.tmava ?? context.isDarkMode;
    final useky = [
      for (final s in _Skupina.values)
        if (s.pocet(material) > 0) s,
    ];
    return Semantics(
      label: [
        for (final s in _Skupina.values) '${s.nazev} ${s.pocet(material)}',
      ].join(', '),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(vyska / 2),
        child: SizedBox(
          height: vyska,
          // Stretch: úsek (ColoredBox bez obsahu) by jinak měl výšku 0
          // a pruh nebyl vidět (do 2.12.5 v záložce ani v hlavičce).
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, s) in useky.indexed) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  key: Key('$klic-${s.name}'),
                  flex: s.pocet(material),
                  child: ColoredBox(color: s.barvy(tmava).pruh),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
