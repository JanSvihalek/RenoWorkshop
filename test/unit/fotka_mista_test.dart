import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/fotka_mista.dart';

void main() {
  Fotka fotka(String id, KategorieFotky k, DateTime kdy) =>
      Fotka(id: id, kategorie: k, nahranoAt: kdy);

  test('nejnovější fotka místa po zápisu místa, jinak nic', () {
    final fotky = [
      fotka('a', KategorieFotky.umisteni, DateTime(2026, 12, 1, 10)),
      fotka('b', KategorieFotky.umisteni, DateTime(2026, 11, 30)),
    ];
    expect(fotkaMista(fotky, null)?.id, 'a');
    expect(fotkaMista(fotky, DateTime(2026, 12, 1, 9))?.id, 'a');
    // Vůz se přesunul až po fotce - stará by mátla.
    expect(fotkaMista(fotky, DateTime(2026, 12, 1, 11)), isNull);
    expect(fotkaMista(const [], null), isNull);
  });

  test('jen kategorie Umístění', () {
    final jina = KategorieFotky.values.firstWhere(
      (k) => k != KategorieFotky.umisteni,
    );
    expect(fotkaMista([fotka('x', jina, DateTime(2026, 12, 1))], null), isNull);
  });
}
