import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formats.dart';
import '../../../core/utils/hledani.dart';
import '../../../core/widgets/stranka_webu.dart';
import '../../monitoring/domain/monitoring.dart' show popisKlienta;
import '../../orders/domain/repositories/service_order_repository.dart';
import '../domain/zarizeni.dart';
import 'zarizeni_providers.dart';

const _sloupce = [
  SloupecTabulky('Zařízení', min: 120, podil: 157),
  SloupecTabulky('Naposledy', min: 92, podil: 5),
  SloupecTabulky('Poprvé', min: 92, podil: 33),
  SloupecTabulky('Stav', min: 130, podil: 6),
  SloupecTabulky('', min: 158, podil: 239, vpravo: true),
];

/// Admin › Zařízení - povolit, zablokovat a pojmenovat telefony, iPady
/// a prohlížeče. Vypadá stejně jako na webu (`ZarizeniStranka.tsx`).
class ZarizeniScreen extends ConsumerStatefulWidget {
  const ZarizeniScreen({super.key, this.onZpet});

  final VoidCallback? onZpet;

  @override
  ConsumerState<ZarizeniScreen> createState() => _ZarizeniScreenState();
}

class _ZarizeniScreenState extends ConsumerState<ZarizeniScreen> {
  final _hledat = TextEditingController();

  @override
  void dispose() {
    _hledat.dispose();
    super.dispose();
  }

  Future<void> _uloz(Future<void> Function() zmena, String hotovo) async {
    final zpravy = ScaffoldMessenger.of(context);
    try {
      await zmena();
      if (!mounted) return;
      ref.invalidate(prehledZarizeniProvider);
      zpravy.showSnackBar(SnackBar(content: Text(hotovo)));
    } on ServiceOrderException catch (chyba) {
      zpravy.showSnackBar(SnackBar(content: Text(chyba.message)));
    }
  }

  Future<void> _nastavStav(Zarizeni z, StavZarizeni stav) async {
    final blokuje = stav == StavZarizeni.blokovano;
    if (blokuje) {
      final ano = await ukazOkno<bool>(
        context,
        (context) => OknoStranky(
          nadpis: 'Zablokovat zařízení?',
          sirka: 420,
          akce: [
            TlacitkoStranky(
              popisek: 'Ponechat',
              onTap: () => Navigator.pop(context),
            ),
            TlacitkoStranky(
              key: const Key('zarizeni-zablokovat-ano'),
              popisek: 'Zablokovat',
              vzhled: VzhledTlacitka.nebezpecne,
              onTap: () => Navigator.pop(context, true),
            ),
          ],
          child: Text(
            '${z.popisek} (naposledy ${z.posledniKdo ?? '–'}) se odhlásí '
            'a nikdo se na něm nepřihlásí, dokud ho znovu nepovolíte.',
          ),
        ),
      );
      if (ano != true || !mounted) return;
    }
    await _uloz(
      () => ref.read(zarizeniDataSourceProvider).nastavStavZarizeni(z.id, stav),
      '${z.popisek}: ${blokuje ? 'zablokováno' : 'povoleno'}',
    );
  }

  Future<void> _pojmenuj(Zarizeni z) async {
    final nazev = await ukazOkno<String>(context, (_) => _OknoNazvu(z));
    if (nazev == null || !mounted) return;
    await _uloz(
      () => ref.read(zarizeniDataSourceProvider).pojmenujZarizeni(z.id, nazev),
      'Název uložen',
    );
  }

  @override
  Widget build(BuildContext context) {
    final prehled = ref.watch(prehledZarizeniProvider);
    final data = prehled.valueOrNull;
    final slovo = proHledani(_hledat.text);
    final videna = [
      for (final z in data?.zarizeni ?? const <Zarizeni>[])
        if (proHledani(
          [
            'č. ${z.id}',
            z.nazev,
            z.pocitac,
            z.ip,
            z.popis,
            z.posledniKdo,
            z.prvniKdo,
            z.stav.popis,
          ].nonNulls.join('|'),
        ).contains(slovo))
          z,
    ];

    return StrankaWebu(
      klicPosunu: const Key('zarizeni'),
      onObnovit: () => ref.refresh(prehledZarizeniProvider.future),
      hlavicka: HlavickaStranky(
        nadpis: 'Zařízení',
        onZpet: widget.onZpet,
        popis: data == null
            ? null
            : data.vynucovat
            ? 'Nové zařízení musí povolit admin, do té doby se na něm nikdo '
                  'nepřihlásí.'
            : 'Nové zařízení se povolí samo při prvním přihlášení. '
                  'Zablokované se nepřihlásí.',
        ovladani: PoleTextu(
          key: const Key('zarizeni-hledat'),
          controller: _hledat,
          napoveda: 'Hledat zařízení nebo uživatele',
          onZmena: (_) => setState(() {}),
        ),
      ),
      children: [
        if (prehled.hasError)
          ChybaStranky(
            prehled.error,
            nahradni: 'Zařízení se nepodařilo načíst.',
          )
        else if (data == null)
          const NacitaniStranky('Načítám zařízení…')
        else if (videna.isEmpty)
          PrazdnoStranky(
            ikona: Icons.devices_outlined,
            nadpis: slovo.isEmpty ? 'Zatím žádné zařízení' : 'Nic nenalezeno',
            text: slovo.isEmpty
                ? 'Zapíše se samo při prvním přihlášení.'
                : 'Zkuste jiné hledání.',
          ),
        if (videna.isNotEmpty)
          TabulkaStranky(
            sloupce: _sloupce,
            radky: [
              for (final z in videna)
                RadekTabulky(key: Key('zarizeni-${z.id}'), bunky: _bunky(z)),
            ],
          ),
      ],
    );
  }

  List<Widget> _bunky(Zarizeni z) {
    final barvy = BarvyWebu.of(context);
    String cas(DateTime? kdy) => kdy == null ? '' : AppDateFormat.dateTime(kdy);
    final naposledy = z.naposledy;
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                z.popisek,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (z.toto)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: context.palette.hlavickaPrvek,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Text(
                    'toto zařízení',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
            ],
          ),
          Text(
            [
              'č. ${z.id}',
              if (z.klient != null) popisKlienta(z.klient),
              if (z.klient == 'aplikace') ?z.verze,
              if (z.nazev != null) ?z.pocitac,
              if ((z.nazev ?? z.pocitac) != null) ?z.popis,
              ?z.ip,
            ].join(' · '),
            style: malyText(context),
          ),
        ],
      ),
      DvaRadky(
        Text(z.posledniKdo ?? '–'),
        naposledy == null
            ? ''
            : '${AppDateFormat.dayMonthSmart(naposledy)} '
                  '${AppDateFormat.time(naposledy)}',
      ),
      DvaRadky(Text(z.prvniKdo ?? '–'), cas(z.poprve)),
      DvaRadky(
        NezalomenyText(
          z.stav.popis,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: switch (z.stav) {
              StavZarizeni.povoleno => null,
              StavZarizeni.ceka => barvy.oranzova,
              StavZarizeni.blokovano => barvy.nebezpeci,
            },
          ),
        ),
        z.rozhodl == null || z.rozhodnuto == null
            ? ''
            : '${z.rozhodl} · ${cas(z.rozhodnuto)}',
      ),
      Wrap(
        alignment: WrapAlignment.end,
        children: [
          TlacitkoStranky(
            key: Key('zarizeni-pojmenovat-${z.id}'),
            popisek: 'Pojmenovat',
            ikona: Icons.edit,
            onTap: () => _pojmenuj(z),
          ),
          if (z.stav != StavZarizeni.povoleno)
            TlacitkoStranky(
              key: Key('zarizeni-povolit-${z.id}'),
              popisek: 'Povolit',
              ikona: Icons.check,
              onTap: () => _nastavStav(z, StavZarizeni.povoleno),
            ),
          if (z.stav != StavZarizeni.blokovano && !z.toto)
            TlacitkoStranky(
              key: Key('zarizeni-zablokovat-${z.id}'),
              popisek: 'Zablokovat',
              ikona: Icons.lock_outline,
              vzhled: VzhledTlacitka.textoveNebezpecne,
              onTap: () => _nastavStav(z, StavZarizeni.blokovano),
            ),
        ],
      ),
    ];
  }
}

class _OknoNazvu extends StatefulWidget {
  const _OknoNazvu(this.z);

  final Zarizeni z;

  @override
  State<_OknoNazvu> createState() => _OknoNazvuState();
}

class _OknoNazvuState extends State<_OknoNazvu> {
  late final _nazev = TextEditingController(text: widget.z.nazev);

  @override
  void dispose() {
    _nazev.dispose();
    super.dispose();
  }

  void _uloz() => Navigator.pop(context, _nazev.text.trim());

  @override
  Widget build(BuildContext context) => OknoStranky(
    nadpis: 'Název zařízení',
    podnadpis: widget.z.popis,
    sirka: 440,
    akce: [
      TlacitkoStranky(popisek: 'Zrušit', onTap: () => Navigator.pop(context)),
      TlacitkoStranky(
        popisek: 'Uložit',
        vzhled: VzhledTlacitka.hlavni,
        onTap: _uloz,
      ),
    ],
    child: PoleTextu(
      key: const Key('zarizeni-nazev'),
      controller: _nazev,
      napoveda: 'iPad příjem Brno',
      maxDelka: 100,
      autofocus: true,
      onPotvrdit: (_) => _uloz(),
    ),
  );
}
