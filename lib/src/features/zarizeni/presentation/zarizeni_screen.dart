import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/dimens.dart';
import '../../../core/utils/date_formats.dart';
import '../../monitoring/domain/monitoring.dart' show popisKlienta;
import '../../orders/domain/repositories/service_order_repository.dart';
import '../domain/zarizeni.dart';
import 'zarizeni_providers.dart';

/// Admin › Zařízení - povolit, zablokovat a pojmenovat telefony, iPady
/// a prohlížeče. Stejné jako na webu.
class ZarizeniScreen extends ConsumerStatefulWidget {
  const ZarizeniScreen({super.key});

  @override
  ConsumerState<ZarizeniScreen> createState() => _ZarizeniScreenState();
}

class _ZarizeniScreenState extends ConsumerState<ZarizeniScreen> {
  String _hledat = '';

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
      final ano = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Zablokovat zařízení?'),
          content: Text(
            '${z.popisek} (naposledy ${z.posledniKdo ?? '–'}) se odhlásí '
            'a nikdo se na něm nepřihlásí, dokud ho znovu nepovolíte.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Ponechat'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text(
                'Zablokovat',
                style: TextStyle(color: AppColors.danger),
              ),
            ),
          ],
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
    final nazev = await showDialog<String>(
      context: context,
      builder: (_) => _OknoNazvu(z),
    );
    if (nazev == null || !mounted) return;
    await _uloz(
      () => ref.read(zarizeniDataSourceProvider).pojmenujZarizeni(z.id, nazev),
      'Název uložen',
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final male = AppTextStyles.metaSmall.copyWith(color: palette.muted);
    final prehled = ref.watch(prehledZarizeniProvider);
    final slovo = _hledat.trim().toLowerCase();
    final data = prehled.valueOrNull;
    final videna = [
      for (final z in data?.zarizeni ?? const <Zarizeni>[])
        if ([
          'č. ${z.id}',
          z.nazev,
          z.pocitac,
          z.ip,
          z.popis,
          z.posledniKdo,
          z.prvniKdo,
          z.stav.popis,
        ].nonNulls.join(' ').toLowerCase().contains(slovo))
          z,
    ];

    return ColoredBox(
      color: palette.background,
      child: RefreshIndicator.adaptive(
        onRefresh: () => ref.refresh(prehledZarizeniProvider.future),
        child: ListView(
          key: const Key('zarizeni'),
          padding: const EdgeInsets.fromLTRB(
            Insets.lg,
            Insets.base,
            Insets.lg,
            Insets.giant,
          ),
          children: [
            if (data != null) ...[
              Text(
                data.vynucovat
                    ? 'Nové zařízení musí povolit admin, do té doby se na něm '
                          'nikdo nepřihlásí.'
                    : 'Nové zařízení se povolí samo při prvním přihlášení. '
                          'Zablokované se nepřihlásí.',
                style: male,
              ),
              const SizedBox(height: Insets.sm),
            ],
            TextField(
              key: const Key('zarizeni-hledat'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Hledat zařízení nebo uživatele',
              ),
              onChanged: (t) => setState(() => _hledat = t),
            ),
            const SizedBox(height: Insets.sm),
            if (prehled.isLoading && data == null)
              const Padding(
                padding: EdgeInsets.all(Insets.xl),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (prehled.hasError)
              Padding(
                padding: const EdgeInsets.all(Insets.xl),
                child: Column(
                  children: [
                    Text(switch (prehled.error) {
                      ServiceOrderException(:final message) => message,
                      _ => 'Zařízení se nepodařilo načíst.',
                    }, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: () => ref.invalidate(prehledZarizeniProvider),
                      child: const Text('Zkusit znovu'),
                    ),
                  ],
                ),
              )
            else if (videna.isEmpty)
              Padding(
                padding: const EdgeInsets.all(Insets.xl),
                child: Text(
                  slovo.isEmpty ? 'Zatím žádné zařízení.' : 'Nic nenalezeno.',
                  textAlign: TextAlign.center,
                  style: male,
                ),
              ),
            for (final z in videna)
              _Radek(
                z,
                onStav: (stav) => _nastavStav(z, stav),
                onPojmenovat: () => _pojmenuj(z),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tlačítko podle textu - v motivu je přes celou šířku.
final _uzke = FilledButton.styleFrom(
  minimumSize: const Size(0, Sizes.minTouchTarget),
);

class _Radek extends StatelessWidget {
  const _Radek(this.z, {required this.onStav, required this.onPojmenovat});

  final Zarizeni z;
  final ValueChanged<StavZarizeni> onStav;
  final VoidCallback onPojmenovat;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final male = AppTextStyles.metaSmall.copyWith(color: palette.muted);
    final kdy = z.naposledy;
    return Container(
      key: Key('zarizeni-${z.id}'),
      padding: const EdgeInsets.symmetric(vertical: Insets.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.hairline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  z.popisek,
                  style: AppTextStyles.cardBody.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  [
                    'č. ${z.id}',
                    if (z.klient != null) popisKlienta(z.klient),
                    if (z.klient == 'aplikace') ?z.verze,
                    if (z.nazev != null) ?z.pocitac,
                    if ((z.nazev ?? z.pocitac) != null) ?z.popis,
                    ?z.ip,
                    if (z.toto) 'toto zařízení',
                  ].join(' · '),
                  style: male,
                ),
                Text(
                  [
                    'Naposledy ${z.posledniKdo ?? '–'}',
                    if (kdy != null) AppDateFormat.relativeDateTime(kdy),
                  ].join(' · '),
                  style: male,
                ),
                Text(
                  [
                    z.stav.popis,
                    if (z.rozhodnuto case final kdy?) ...[
                      ?z.rozhodl,
                      AppDateFormat.relativeDateTime(kdy),
                    ],
                  ].join(' · '),
                  style: male.copyWith(
                    fontWeight: FontWeight.w600,
                    color: switch (z.stav) {
                      StavZarizeni.povoleno => palette.muted,
                      StavZarizeni.ceka => const Color(0xFFB8740A),
                      StavZarizeni.blokovano => AppColors.danger,
                    },
                  ),
                ),
              ],
            ),
          ),
          if (z.stav == StavZarizeni.ceka)
            FilledButton(
              key: Key('zarizeni-povolit-${z.id}'),
              style: _uzke,
              onPressed: () => onStav(StavZarizeni.povoleno),
              child: const Text('Povolit'),
            ),
          PopupMenuButton<VoidCallback>(
            key: Key('zarizeni-menu-${z.id}'),
            tooltip: 'Další akce',
            onSelected: (akce) => akce(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: onPojmenovat,
                child: const Text('Pojmenovat'),
              ),
              if (z.stav != StavZarizeni.povoleno)
                PopupMenuItem(
                  value: () => onStav(StavZarizeni.povoleno),
                  child: const Text('Povolit'),
                ),
              if (z.stav != StavZarizeni.blokovano && !z.toto)
                PopupMenuItem(
                  value: () => onStav(StavZarizeni.blokovano),
                  child: const Text('Zablokovat'),
                ),
            ],
          ),
        ],
      ),
    );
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

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Název zařízení'),
    content: TextField(
      key: const Key('zarizeni-nazev'),
      controller: _nazev,
      autofocus: true,
      maxLength: 100,
      decoration: const InputDecoration(hintText: 'iPad příjem Brno'),
      onSubmitted: (t) => Navigator.pop(context, t.trim()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Zrušit'),
      ),
      FilledButton(
        style: _uzke,
        onPressed: () => Navigator.pop(context, _nazev.text.trim()),
        child: const Text('Uložit'),
      ),
    ],
  );
}
