import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/dimens.dart';
import '../../../../core/widgets/kostra.dart';

/// Kostra karty zakázky, než se seznam načte: stejný rámeček, odsazení
/// a přibližně výška jako OrderCard, ať karty po načtení neposkočí.
class KostraKarty extends StatelessWidget {
  const KostraKarty({super.key, this.kompaktni = false});

  /// Telefon na šířku - nižší karta se čtyřmi řádky.
  final bool kompaktni;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: palette.hairline),
        boxShadow: palette.cardShadow,
      ),
      padding: kompaktni
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
          : const EdgeInsets.symmetric(horizontal: 15, vertical: Insets.lg),
      child: kompaktni ? const _Kompaktni() : const _Bezna(),
    );
  }
}

/// Číslo, SPZ a model, typ, zákazník, zodpovídá, rámeček stavu, stav
/// Helios s termínem a patička.
class _Bezna extends StatelessWidget {
  const _Bezna();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const KostraPlocha(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KostraRadek(sirka: 104, vyska: 17),
              SizedBox(height: 7),
              _SpzAModel(),
              SizedBox(height: 6),
              KostraRadek(sirka: 120, vyska: 22, okraj: 1),
              SizedBox(height: 5),
              KostraRadek(sirka: 180, vyska: 18),
              SizedBox(height: 3),
              KostraRadek(sirka: 150, vyska: 17),
            ],
          ),
        ),
        const SizedBox(height: 9),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const KostraPlocha(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KostraRadek(sirka: 130, vyska: 18),
                KostraRadek(sirka: 170, vyska: 16),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        const KostraPlocha(child: _Kraje(vlevo: 74, vpravo: 84, vyska: 19)),
        const SizedBox(height: 8),
        Divider(height: 1, thickness: 1, color: palette.hairline),
        const SizedBox(height: 7),
        const KostraPlocha(child: _Kraje(vlevo: 120, vpravo: 62, vyska: 17)),
      ],
    );
  }
}

class _Kompaktni extends StatelessWidget {
  const _Kompaktni();

  @override
  Widget build(BuildContext context) => const KostraPlocha(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Kraje(vlevo: 100, vpravo: 70, vyska: 16),
        SizedBox(height: 7),
        _SpzAModel(),
        SizedBox(height: 7),
        KostraRadek(sirka: 190, vyska: 16),
        SizedBox(height: 7),
        _Kraje(vlevo: 120, vpravo: 60, vyska: 26, okraj: 1),
      ],
    ),
  );
}

class _SpzAModel extends StatelessWidget {
  const _SpzAModel();

  @override
  Widget build(BuildContext context) => const Row(
    children: [
      KostraRadek(sirka: 92, vyska: 27, okraj: 0),
      SizedBox(width: 9),
      Flexible(child: KostraRadek(sirka: 130, vyska: 20)),
    ],
  );
}

/// Dva proužky u krajů karty - štítek a termín, kdo má vůz a přijetí.
class _Kraje extends StatelessWidget {
  const _Kraje({
    required this.vlevo,
    required this.vpravo,
    required this.vyska,
    this.okraj = 3,
  });

  final double vlevo;
  final double vpravo;
  final double vyska;
  final double okraj;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Flexible(
        child: KostraRadek(sirka: vlevo, vyska: vyska, okraj: okraj),
      ),
      KostraRadek(sirka: vpravo, vyska: vyska),
    ],
  );
}
