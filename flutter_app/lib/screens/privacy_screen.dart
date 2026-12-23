import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../utils/legal_texts.dart';
import '../widgets/moderation_dialogs.dart';
import 'legal_screen.dart';

/// Privacidad y normas: los textos legales y los usuarios bloqueados.
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  late final Stream<Map<String, String>> _blockedStream =
      DatabaseService().getBlockedUsers(AuthService().currentUser!.uid);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacidad y normas')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final document in [termsOfUse, privacyPolicy])
              Card(
                child: ListTile(
                  leading: const Icon(Icons.description_outlined, color: Colors.amberAccent),
                  title: Text(document.title),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Colors.grey),
                  onTap: () => LegalScreen.open(context, document),
                ),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 24, 4, 8),
              child: Text(
                'Usuarios bloqueados',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            StreamBuilder<Map<String, String>>(
              stream: _blockedStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text('No se ha podido cargar la lista.', style: TextStyle(color: Colors.redAccent)),
                  );
                }
                final blocked = snapshot.data;
                if (blocked == null) return const Center(child: CircularProgressIndicator());
                if (blocked.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      'No has bloqueado a nadie. Puedes hacerlo desde el chat o tocando un nombre en la Clasificación.',
                      style: TextStyle(color: Colors.white70),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final MapEntry(key: uid, value: name) in blocked.entries)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.block_rounded, color: Colors.redAccent),
                          title: Text(name),
                          trailing: TextButton(
                            onPressed: () => unblockUser(context, uid: uid, name: name),
                            child: const Text('Desbloquear', style: TextStyle(color: Colors.amberAccent)),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
