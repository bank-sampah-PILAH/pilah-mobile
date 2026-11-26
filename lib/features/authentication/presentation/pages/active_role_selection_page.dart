import 'package:flutter/material.dart';

class ActiveRoleSelectionPage extends StatelessWidget {
  const ActiveRoleSelectionPage({super.key});

  static const route = '/select-role';

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: SafeArea(child: Center(child: Text('Pilih Peran'))),
  );
}
