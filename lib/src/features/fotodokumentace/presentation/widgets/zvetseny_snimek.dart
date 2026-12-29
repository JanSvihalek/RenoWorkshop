import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../../../core/widgets/prehravac_videa.dart';
import '../controllers/fotky_providers.dart';
import 'foceni_snimky.dart';
import 'prohlizeni_fotek.dart';

/// Zvětšený snímek při kontrole: listování, zvětšení prsty, přehrání videa
/// a smazání.
/// Na serveru ještě žádný z nich není.
///
/// Na telefonu přes celou obrazovku, na tabletu jen přes obraz
/// fotoaparátu - panel se snímky zůstává vidět.
class ZvetsenySnimek extends StatefulWidget {
  const ZvetsenySnimek({
    super.key,
    required this.snimky,
    required this.klic,
    required this.onZmena,
    required this.onSmazat,
    required this.onZpet,
    this.naTabletu = false,
  });

  final List<NahravanaFotka> snimky;

  /// Který snímek je vidět.
  final String klic;
  final ValueChanged<String> onZmena;
  final ValueChanged<String> onSmazat;
  final VoidCallback onZpet;
  final bool naTabletu;

  @override
  State<ZvetsenySnimek> createState() => _ZvetsenySnimekState();
}

class _ZvetsenySnimekState extends State<ZvetsenySnimek> {
  late final PageController _stranky = PageController(initialPage: _index);

  /// Zvětšený snímek se posouvá prstem - listování by ho vytrhlo.
  bool _zvetseno = false;

  int get _index {
    final i = widget.snimky.indexWhere((f) => f.klic == widget.klic);
    return i < 0 ? 0 : i;
  }

  @override
  void didUpdateWidget(ZvetsenySnimek stary) {
    super.didUpdateWidget(stary);
    // Klepnutí na jiný náhled v panelu na tabletu. Přechod hlásí změnu
    // stránky zpátky nahoru, proto až po vykreslení.
    if (stary.klic == widget.klic) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_stranky.hasClients) return;
      if (_stranky.page?.round() == _index) return;
      setState(() => _zvetseno = false);
      _stranky.jumpToPage(_index);
    });
  }

  @override
  void dispose() {
    _stranky.dispose();
    super.dispose();
  }

  void _jdiNa(int index) => _stranky.animateToPage(
    index,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final snimky = widget.snimky;
    final index = _index;
    return Material(
      color: Colors.black,
      child: Column(
        children: [
          ColoredBox(
            color: AppColors.bgDark,
            child: SafeArea(
              bottom: false,
              left: !widget.naTabletu,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Insets.sm,
                  vertical: Insets.xxs,
                ),
                child: Row(
                  children: [
                    if (widget.naTabletu)
                      const SizedBox(width: Insets.sm)
                    else
                      IconButton(
                        key: const Key('snimek-zpet'),
                        tooltip: 'Zpět',
                        onPressed: widget.onZpet,
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                        ),
                      ),
                    Expanded(
                      child: Text(
                        poradiSnimku(snimky[index], index, snimky.length),
                        key: const Key('snimek-poradi'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.sectionTitle.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('snimek-smazat'),
                      onPressed: () => widget.onSmazat(snimky[index].klic),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(48, 48),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Smazat'),
                    ),
                    if (widget.naTabletu) ...[
                      const SizedBox(width: Insets.sm),
                      FilledButton(
                        key: const Key('snimek-zpet'),
                        onPressed: widget.onZpet,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.primary,
                          minimumSize: const Size(48, 48),
                        ),
                        child: const Text('Zpět k focení'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                PageView.builder(
                  controller: _stranky,
                  physics: _zvetseno
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  itemCount: snimky.length,
                  onPageChanged: (novy) {
                    setState(() => _zvetseno = false);
                    widget.onZmena(snimky[novy].klic);
                  },
                  itemBuilder: (context, i) => Center(
                    key: ValueKey(snimky[i].klic),
                    child: snimky[i].jeVideo
                        ? _video(snimky[i], aktivni: i == index)
                        : _fotka(snimky[i], i),
                  ),
                ),
                if (index > 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SipkaListovani(
                      ikona: Icons.chevron_left_rounded,
                      popis: 'Předchozí',
                      onTap: () => _jdiNa(index - 1),
                    ),
                  ),
                if (index < snimky.length - 1)
                  Align(
                    alignment: Alignment.centerRight,
                    child: SipkaListovani(
                      ikona: Icons.chevron_right_rounded,
                      popis: 'Další',
                      onTap: () => _jdiNa(index + 1),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Cesta se bere až při otevření - video se po natočení ještě přesouvá.
  Widget _video(NahravanaFotka snimek, {required bool aktivni}) => SafeArea(
    top: false,
    child: PrehravacVidea(
      aktivni: aktivni,
      zdroj: () async => Uri.file(
        widget.snimky
            .firstWhere((f) => f.klic == snimek.klic, orElse: () => snimek)
            .video!
            .cesta,
      ),
    ),
  );

  Widget _fotka(NahravanaFotka snimek, int i) => ZvetseniPrsty(
    onZvetseni: (zvetseno) {
      if (i == _index && zvetseno != _zvetseno) {
        setState(() => _zvetseno = zvetseno);
      }
    },
    child: Image.memory(
      snimek.jpeg!,
      semanticLabel: 'Fotka ${i + 1}',
      fit: BoxFit.contain,
      // Než se fotka připraví, je tu v plném rozlišení - na kontrolu
      // ostrosti stačí to, v jakém se nahraje.
      cacheWidth: 2000,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const Text(
        'Obrázek se nepodařilo přečíst.',
        style: TextStyle(color: Colors.white70),
      ),
    ),
  );
}
