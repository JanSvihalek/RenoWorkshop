import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../controllers/fotky_providers.dart';
import 'prohlizeni_fotek.dart';

/// Kontrola fotek z právě probíhajícího focení: listování, zvětšení prsty
/// a zahození té, která se nepovedla. Na serveru ještě žádná z nich není -
/// odešlou se, až focení skončí.
class KontrolaVyfocenych extends ConsumerStatefulWidget {
  const KontrolaVyfocenych({
    super.key,
    required this.vyfocene,
    required this.onZahodit,
  });

  final ProviderListenable<List<NahravanaFotka>> vyfocene;
  final void Function(String klic) onZahodit;

  @override
  ConsumerState<KontrolaVyfocenych> createState() => _KontrolaVyfocenychState();
}

class _KontrolaVyfocenychState extends ConsumerState<KontrolaVyfocenych> {
  // Otevírá se klepnutím na náhled poslední fotky, tak se jí i začíná.
  late int _aktualni = ref.read(widget.vyfocene).length - 1;
  late final PageController _stranky = PageController(
    initialPage: _aktualni < 0 ? 0 : _aktualni,
  );

  /// Zvětšená fotka se posouvá prstem - listování by ji vytrhlo.
  bool _zvetseno = false;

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

  Future<void> _zahod(NahravanaFotka fotka) async {
    final potvrzeno = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog.adaptive(
        title: const Text('Zahodit fotku?'),
        content: const Text('Fotka se na server nenahraje.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Zrušit'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Zahodit'),
          ),
        ],
      ),
    );
    if (potvrzeno != true || !mounted) return;
    widget.onZahodit(fotka.klic);
    final zbyva = ref.read(widget.vyfocene).length;
    // Poslední - není co ukazovat, zpátky k focení.
    if (zbyva == 0) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      if (_aktualni >= zbyva) _aktualni = zbyva - 1;
      _zvetseno = false;
    });
    _stranky.jumpToPage(_aktualni);
  }

  @override
  Widget build(BuildContext context) {
    final fotky = ref.watch(widget.vyfocene);
    // Prázdno je jen na okamžik: zahozená poslední nebo odhlášení.
    final index = fotky.isEmpty ? -1 : _aktualni.clamp(0, fotky.length - 1);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          index < 0 ? '' : '${index + 1} / ${fotky.length}',
          key: const Key('kontrola-poradi'),
          style: AppTextStyles.cardBody.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          if (index >= 0)
            TextButton.icon(
              key: const Key('kontrola-zahodit'),
              onPressed: () => _zahod(fotky[index]),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Zahodit'),
            ),
          const SizedBox(width: Insets.sm),
        ],
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: _stranky,
            physics: _zvetseno
                ? const NeverScrollableScrollPhysics()
                : const PageScrollPhysics(),
            itemCount: fotky.length,
            onPageChanged: (novy) => setState(() {
              _aktualni = novy;
              _zvetseno = false;
            }),
            itemBuilder: (context, i) => Center(
              key: ValueKey(fotky[i].klic),
              child: ZvetseniPrsty(
                onZvetseni: (zvetseno) {
                  if (i == _aktualni && zvetseno != _zvetseno) {
                    setState(() => _zvetseno = zvetseno);
                  }
                },
                child: Image.memory(
                  fotky[i].jpeg,
                  fit: BoxFit.contain,
                  // Než se fotka připraví, je tu v plném rozlišení - na
                  // kontrolu ostrosti stačí to, v jakém se nahraje.
                  cacheWidth: 2000,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const Text(
                    'Obrázek se nepodařilo přečíst.',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ),
            ),
          ),
          if (index > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: SipkaListovani(
                ikona: Icons.chevron_left_rounded,
                popis: 'Předchozí fotka',
                onTap: () => _jdiNa(index - 1),
              ),
            ),
          if (index >= 0 && index < fotky.length - 1)
            Align(
              alignment: Alignment.centerRight,
              child: SipkaListovani(
                ikona: Icons.chevron_right_rounded,
                popis: 'Další fotka',
                onTap: () => _jdiNa(index + 1),
              ),
            ),
        ],
      ),
    );
  }
}
