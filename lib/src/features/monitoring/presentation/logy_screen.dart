import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formats.dart';
import '../../../core/widgets/stranka_webu.dart';
import '../../akce/presentation/akce_providers.dart';
import '../domain/logy.dart';
import '../domain/monitoring.dart' show popisKlienta;
import 'monitoring_providers.dart';

/// Text z pole se pošle až chvíli po dopsání, ne po každém písmenu.
const _prodlevaPsani = Duration(milliseconds: 400);

/// Admin › Logy - jednotlivé řádky logu přístupů a událostí s filtrem,
/// řazením klepnutím na hlavičku a stránkováním. Vypadá stejně jako
/// na webu (`LogyStranka.tsx`). Klepnutím na řádek se rozbalí všechno, co
/// v logu je.
class LogyScreen extends ConsumerStatefulWidget {
  const LogyScreen({super.key, this.onZpet});

  final VoidCallback? onZpet;

  @override
  ConsumerState<LogyScreen> createState() => _LogyScreenState();
}

class _LogyScreenState extends ConsumerState<LogyScreen> {
  DruhLogu _druh = DruhLogu.pristupy;
  late FiltrLogu _filtr = FiltrLogu.vychozi(ref.read(dnesProvider));
  String _razeni = 'cas';
  bool _vzestupne = false;
  int _offset = 0;
  int _limit = 100;

  /// Poslední načtená stránka; při načítání další zůstává zešedlá. K ní
  /// druh logu a začátek, se kterými se načetla.
  ({DruhLogu druh, int offset, StrankaLogu data})? _strana;
  bool _nacita = true;
  Object? _chyba;
  String? _rozbaleny;

  /// Číslo dotazu - odpověď na starší (jiný filtr) se zahodí.
  int _dotaz = 0;
  Timer? _psani;

  final _cesta = TextEditingController();
  final _zakazka = TextEditingController();
  final _hledat = TextEditingController();

  @override
  void initState() {
    super.initState();
    // setState v initState nejde - první stránka až po prvním snímku.
    WidgetsBinding.instance.addPostFrameCallback((_) => _nacti());
  }

  @override
  void dispose() {
    _psani?.cancel();
    _cesta.dispose();
    _zakazka.dispose();
    _hledat.dispose();
    super.dispose();
  }

  Future<void> _nacti() async {
    _psani?.cancel();
    final cislo = ++_dotaz;
    final (druh, offset) = (_druh, _offset);
    setState(() => _nacita = true);
    try {
      final data = await ref
          .read(logyDataSourceProvider)
          .nactiLog(
            druh,
            _filtr.dotaz(
              druh,
              razeni: _razeni,
              vzestupne: _vzestupne,
              offset: offset,
              limit: _limit,
            ),
          );
      if (!mounted || cislo != _dotaz) return;
      setState(() {
        _strana = (druh: druh, offset: offset, data: data);
        _chyba = null;
        _nacita = false;
      });
    } on Object catch (chyba) {
      if (!mounted || cislo != _dotaz) return;
      setState(() {
        _strana = null;
        _chyba = chyba;
        _nacita = false;
      });
    }
  }

  /// Jiný filtr, řazení, log nebo stránka. Bez [offset] od první stránky.
  void _zmen(VoidCallback zmena, {int offset = 0}) {
    setState(() {
      zmena();
      _offset = offset;
      _rozbaleny = null;
    });
    _nacti();
  }

  void _zmenFiltr(FiltrLogu novy) => _zmen(() => _filtr = novy);

  void _pise() {
    _psani?.cancel();
    _psani = Timer(_prodlevaPsani, () => _zmen(() {}));
    // Filtr hned kvůli počtu u Zrušit filtr, dotaz až po dopsání.
    setState(
      () => _filtr = _filtr.copyWith(
        cesta: _cesta.text,
        zakazka: _zakazka.text,
        hledat: _hledat.text,
      ),
    );
  }

  void _zrusFiltr() {
    _cesta.clear();
    _zakazka.clear();
    _hledat.clear();
    _zmenFiltr(_filtr.bezFiltru());
  }

  void _serad(String sloupec) => _zmen(() {
    if (sloupec == _razeni) {
      _vzestupne = !_vzestupne;
    } else {
      _razeni = sloupec;
      _vzestupne = sloupec == 'email';
    }
  });

  @override
  Widget build(BuildContext context) {
    final strana = _strana;
    return StrankaWebu(
      klicPosunu: const Key('logy'),
      onObnovit: _nacti,
      hlavicka: HlavickaStranky(
        nadpis: 'Logy',
        onZpet: widget.onZpet,
        popis:
            'Přístupy se drží 90 dní, události 30 dní, chyby a audit 90 dní. '
            'Obsah poznámek ani hledaný text se do logu nezapisují.',
        ovladani: OvladaniStranky(
          volba: PilulkyVolby<DruhLogu>(
            key: const Key('logy-druh'),
            volby: [for (final d in DruhLogu.values) (d, d.popis)],
            vybrana: _druh,
            onVyber: (d) => _zmen(() {
              _druh = d;
              _razeni = 'cas';
              _vzestupne = false;
            }),
          ),
          onObnovit: _nacita ? null : _nacti,
        ),
      ),
      children: [
        MrizkaFiltru(children: _poleFiltru()),
        KartaStranky(
          child: strana != null
              ? _stranka(strana.druh, strana.offset, strana.data)
              : _chyba != null
              ? ChybaStranky(_chyba, nahradni: 'Log se nepodařilo načíst.')
              : const NacitaniStranky('Načítám log…'),
        ),
      ],
    );
  }

  List<Widget> _poleFiltru() {
    final volby = ref.watch(volbyLoguProvider).valueOrNull ?? const VolbyLogu();
    final dnes = ref.watch(dnesProvider);
    final f = _filtr;
    final pocet = f.pocet(_druh);

    PoleFiltru vyber(
      String popisek,
      String klic,
      String hodnota,
      List<(String, String)> moznosti,
      FiltrLogu Function(String) zmena, {
      double sirkaNabidky = 240,
    }) => PoleFiltru(
      popisek: popisek,
      child: PoleVyberu<String>(
        key: Key('logy-filtr-$klic'),
        hodnota: hodnota,
        volby: moznosti,
        sirkaNabidky: sirkaNabidky,
        onZmena: (v) => _zmenFiltr(zmena(v)),
      ),
    );

    PoleFiltru text(
      String popisek,
      String klic,
      TextEditingController controller,
      String napoveda,
    ) => PoleFiltru(
      popisek: popisek,
      child: PoleTextu(
        key: Key('logy-filtr-$klic'),
        controller: controller,
        napoveda: napoveda,
        onZmena: (_) => _pise(),
      ),
    );

    return [
      PoleFiltru(
        popisek: 'Od',
        child: PoleData(
          key: const Key('logy-od'),
          hodnota: f.od,
          od: dnes.subtract(const Duration(days: 91)),
          do_: f.do_,
          onZmena: (den) => _zmenFiltr(f.copyWith(od: den)),
        ),
      ),
      PoleFiltru(
        popisek: 'Do',
        child: PoleData(
          key: const Key('logy-do'),
          hodnota: f.do_,
          od: f.od,
          do_: dnes,
          onZmena: (den) => _zmenFiltr(f.copyWith(do_: den)),
        ),
      ),
      vyber(
        'Uživatel',
        'uzivatel',
        f.email,
        [
          ('', 'Všichni'),
          for (final u in volby.uzivatele)
            (u.email, u.jmeno == null ? u.email : '${u.jmeno} (${u.email})'),
        ],
        (v) => f.copyWith(email: v),
        sirkaNabidky: 340,
      ),
      vyber('Odkud', 'odkud', f.klient, const [
        ('', 'Všude'),
        ('aplikace', 'Aplikace'),
        ('web', 'Web'),
        ('plan', 'Plánovač'),
      ], (v) => f.copyWith(klient: v)),
      if (_druh == DruhLogu.pristupy) ...[
        vyber(
          'Zobrazit',
          'zobrazit',
          f.jenAkce ? 'akce' : 'vse',
          const [('akce', 'Akce uživatele'), ('vse', 'Všechny požadavky')],
          (v) => f.copyWith(jenAkce: v == 'akce'),
        ),
        vyber('Metoda', 'metoda', f.metoda, const [
          ('', 'Všechny'),
          ('GET', 'GET – čtení'),
          ('POST', 'POST'),
          ('PUT', 'PUT'),
          ('PATCH', 'PATCH'),
          ('DELETE', 'DELETE'),
        ], (v) => f.copyWith(metoda: v)),
        vyber('Výsledek', 'vysledek', f.vysledek, const [
          ('', 'Vše'),
          ('ok', 'V pořádku'),
          ('chyby', 'Chyby (bez 401)'),
          ('4xx', 'Odmítnuté 4xx'),
          ('5xx', 'Chyby služby 5xx'),
          ('401', 'Vypršené přihlášení 401'),
        ], (v) => f.copyWith(vysledek: v)),
        vyber('Doba', 'doba', f.minMs, const [
          ('', 'Jakákoli'),
          ('500', 'nad 0,5 s'),
          ('1000', 'nad 1 s'),
          ('3000', 'nad 3 s'),
          ('10000', 'nad 10 s'),
        ], (v) => f.copyWith(minMs: v)),
        text('Cesta obsahuje', 'cesta', _cesta, 'stavy, photos…'),
      ] else ...[
        vyber(
          'Zobrazit',
          'kliky',
          f.kliky,
          volbyKliku,
          (v) => f.copyWith(kliky: v),
        ),
        vyber('Typ', 'typ', f.typ, const [
          ('', 'Vše'),
          ('udalost', 'Události'),
          ('chyba', 'Chyby'),
          ('audit', 'Audit'),
        ], (v) => f.copyWith(typ: v)),
        vyber('Název', 'nazev', f.nazev, [
          ('', 'Všechny'),
          for (final n in volby.udalosti) (n, n),
        ], (v) => f.copyWith(nazev: v)),
        text('Hledat', 'hledat', _hledat, 'obrazovka, detail, chyba…'),
      ],
      text('Zakázka', 'zakazka', _zakazka, 'číslo zakázky'),
      Align(
        alignment: Alignment.centerLeft,
        child: TlacitkoStranky(
          key: const Key('logy-zrusit-filtr'),
          popisek: 'Zrušit filtr${pocet > 0 ? ' ($pocet)' : ''}',
          onTap: pocet == 0 ? null : _zrusFiltr,
        ),
      ),
    ];
  }

  Widget _stranka(DruhLogu druh, int offset, StrankaLogu data) {
    final pocet = data.polozky.length;
    Widget strankovani({required bool dole}) => _Strankovani(
      popis:
          '${popisStrankyLogu(offset, pocet, data.celkem)}'
          '${_nacita ? ' · načítám…' : ''}',
      limit: _limit,
      dole: dole,
      onLimit: (l) => _zmen(() => _limit = l),
      onPredchozi: offset == 0
          ? null
          : () => _zmen(() {}, offset: offset > _limit ? offset - _limit : 0),
      onDalsi: offset + pocet >= data.celkem
          ? null
          : () => _zmen(() {}, offset: offset + _limit),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        strankovani(dole: false),
        const SizedBox(height: 12),
        if (pocet == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Filtru nic neodpovídá.',
              textAlign: TextAlign.center,
              style: malyText(context),
            ),
          )
        else
          AnimatedOpacity(
            opacity: _nacita ? 0.55 : 1,
            duration: const Duration(milliseconds: 150),
            child: TabulkaStranky(
              sloupce: druh == DruhLogu.pristupy
                  ? _sloupcePristupu
                  : _sloupceUdalosti,
              razeni: _razeni,
              vzestupne: _vzestupne,
              onRazeni: _serad,
              radky: [for (final z in data.polozky) _radek(druh, z)],
            ),
          ),
        if (data.celkem > pocet) ...[
          const SizedBox(height: 12),
          strankovani(dole: true),
        ],
      ],
    );
  }

  RadekTabulky _radek(DruhLogu druh, ZaznamLogu z) {
    final rozbaleny = _rozbaleny == z.id;
    return RadekTabulky(
      key: Key('log-${z.id}'),
      vybrany: rozbaleny,
      tooltip: z.auto
          ? 'Načetla aplikace nebo web sami - ne akce uživatele'
          : null,
      onTap: () => setState(() => _rozbaleny = rozbaleny ? null : z.id),
      bunky: druh == DruhLogu.pristupy ? _bunkyPristupu(z) : _bunkyUdalosti(z),
      detail: rozbaleny ? _Detail(z.detaily) : null,
    );
  }

  List<Widget> _spolecne(ZaznamLogu z) {
    final palette = context.palette;
    return [
      NezalomenyText(
        z.kdy == null ? '—' : AppDateFormat.dateTime(z.kdy!),
        style: z.auto ? TextStyle(color: palette.muted) : null,
      ),
      if (z.email == null)
        Text('nepřihlášený', style: TextStyle(color: palette.muted))
      else
        InkWell(
          onTap: () => _zmenFiltr(_filtr.copyWith(email: z.email)),
          child: Text(
            z.jmeno ?? z.email!,
            style: z.auto
                ? TextStyle(color: palette.muted2, fontWeight: FontWeight.w500)
                : const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      StitekKlienta(popisKlienta(z.klient)),
    ];
  }

  Widget _odkazZakazky(ZaznamLogu z) => switch (z.zakazka) {
    final cislo? => OdkazTabulky(
      cislo,
      onTap: () => context.push(AppRoutes.orderDetail(cislo)),
    ),
    null => const SizedBox.shrink(),
  };

  List<Widget> _bunkyPristupu(ZaznamLogu z) {
    final palette = context.palette;
    final barvy = BarvyWebu.of(context);
    final stav = z.stav ?? 0;
    final ms = z.ms ?? 0;
    final tlumene = z.auto ? palette.muted : null;
    return [
      ..._spolecne(z),
      DvaRadky(
        Text(
          z.popis,
          style: z.zapis
              ? TextStyle(color: barvy.odkaz, fontWeight: FontWeight.w600)
              : TextStyle(color: tlumene),
        ),
        z.podpopis ?? '',
      ),
      _odkazZakazky(z),
      Text(
        '$stav',
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: stav >= 500
              ? barvy.nebezpeci
              : stav == 401
              ? palette.muted
              : stav >= 400
              ? barvy.oranzova
              : barvy.zelena,
        ),
      ),
      NezalomenyText(
        '${cisloLogu(ms)} ms',
        style: ms >= 3000
            ? TextStyle(color: barvy.nebezpeci, fontWeight: FontWeight.w600)
            : TextStyle(color: tlumene),
      ),
    ];
  }

  List<Widget> _bunkyUdalosti(ZaznamLogu z) {
    final barvy = BarvyWebu.of(context);
    final barvaTypu = switch (z.typ) {
      'chyba' => barvy.nebezpeci,
      'audit' => barvy.oranzova,
      _ => null,
    };
    return [
      ..._spolecne(z),
      Text(
        switch (z.typ) {
          'chyba' => 'Chyba',
          'audit' => 'Audit',
          'udalost' => 'Událost',
          final jiny => jiny ?? '',
        },
        style: barvaTypu == null
            ? null
            : TextStyle(color: barvaTypu, fontWeight: FontWeight.w600),
      ),
      Text(z.popis),
      Text(z.podpopis ?? ''),
      _odkazZakazky(z),
      Text(
        z.chyba ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: context.palette.muted2),
      ),
    ];
  }
}

const _sloupcePristupu = [
  SloupecTabulky('Čas', min: 146, podil: 57, razeni: 'cas'),
  SloupecTabulky('Uživatel', min: 96, podil: 31, razeni: 'email'),
  SloupecTabulky('Odkud', min: 88, podil: 30),
  SloupecTabulky('Akce', min: 170, podil: 64, razeni: 'cesta'),
  SloupecTabulky('Zakázka', min: 104, podil: 31),
  SloupecTabulky('Stav', min: 62, podil: 5, vpravo: true, razeni: 'stav'),
  SloupecTabulky('Doba', min: 90, podil: 20, vpravo: true, razeni: 'trvani'),
];

const _sloupceUdalosti = [
  SloupecTabulky('Čas', min: 146, podil: 20, razeni: 'cas'),
  SloupecTabulky('Uživatel', min: 96, podil: 20, razeni: 'email'),
  SloupecTabulky('Odkud', min: 88, podil: 15),
  SloupecTabulky('Typ', min: 76, podil: 12, razeni: 'typ'),
  SloupecTabulky('Název', min: 120, podil: 25, razeni: 'nazev'),
  SloupecTabulky('Obrazovka', min: 130, podil: 45),
  SloupecTabulky('Zakázka', min: 104, podil: 10),
  SloupecTabulky('Detail', min: 150, podil: 60),
];

/// „1–100 z 140“, řádků na stránku a Předchozí / Další.
class _Strankovani extends StatelessWidget {
  const _Strankovani({
    required this.popis,
    required this.limit,
    required this.dole,
    required this.onLimit,
    required this.onPredchozi,
    required this.onDalsi,
  });

  final String popis;
  final int limit;

  /// Pod tabulkou - bez volby počtu řádků.
  final bool dole;
  final ValueChanged<int> onLimit;
  final VoidCallback? onPredchozi;
  final VoidCallback? onDalsi;

  @override
  Widget build(BuildContext context) {
    final kde = dole ? '-dole' : '';
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 8,
      children: [
        Text(popis, key: Key('logy-pocet$kde'), style: malyText(context)),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!dole)
              SizedBox(
                width: 142,
                child: PoleVyberu<int>(
                  key: const Key('logy-na-stranku'),
                  hodnota: limit,
                  volby: [
                    for (final v in velikostiStrankyLogu) (v, '$v na stránku'),
                  ],
                  sirkaNabidky: 160,
                  onZmena: onLimit,
                ),
              ),
            TlacitkoStranky(
              key: Key('logy-predchozi$kde'),
              popisek: 'Předchozí',
              ikona: Icons.chevron_left,
              onTap: onPredchozi,
            ),
            TlacitkoStranky(
              key: Key('logy-dalsi$kde'),
              popisek: 'Další',
              ikona: Icons.chevron_right,
              ikonaVpravo: true,
              onTap: onDalsi,
            ),
          ],
        ),
      ],
    );
  }
}

/// Rozbalený řádek - všechno ostatní, co v logu je.
class _Detail extends StatelessWidget {
  const _Detail(this.udaje);

  final List<(String, String)> udaje;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final styl = malyText(context).copyWith(fontSize: 13);
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      children: [
        for (final (popisek, hodnota) in udaje)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 16, bottom: 4),
                child: Text(
                  popisek,
                  style: styl.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              SelectableText(
                hodnota,
                style: styl.copyWith(color: palette.text),
              ),
            ],
          ),
      ],
    );
  }
}
