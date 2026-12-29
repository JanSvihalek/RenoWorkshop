import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/auth_controller.dart';

/// Odhlášení se ptá schválně: dílenský telefon se drží v rukavicích
/// a omylem odhlášený kolega se pak musí znovu prokazovat. Z Nastavení
/// i z nabídky účtu.
Future<void> potvrdOdhlaseni(BuildContext context, WidgetRef ref) async {
  final ucet = ref.read(authControllerProvider.notifier);
  final potvrzeno = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: const Text('Odhlásit se?'),
      content: const Text(
        'Příště se budete muset znovu přihlásit firemním účtem.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Zrušit'),
        ),
        TextButton(
          key: const Key('potvrdit-odhlaseni'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Odhlásit'),
        ),
      ],
    ),
  );

  if (potvrzeno ?? false) await ucet.signOut();
}
