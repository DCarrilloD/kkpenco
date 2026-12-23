import 'package:flutter/material.dart';

import '../utils/legal_texts.dart';

/// Muestra los términos de uso o la política de privacidad.
class LegalScreen extends StatelessWidget {
  final LegalDocument document;

  const LegalScreen({super.key, required this.document});

  static void open(BuildContext context, LegalDocument document) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (context) => LegalScreen(document: document)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(document.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            for (final section in document.sections) ...[
              Text(
                section.title,
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                section.body,
                style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.45),
              ),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }
}

/// Los enlaces a los dos textos (login y aceptación de los términos).
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        for (final document in [termsOfUse, privacyPolicy])
          TextButton(
            onPressed: () => LegalScreen.open(context, document),
            style: TextButton.styleFrom(foregroundColor: Colors.brown[300]),
            child: Text(document.title, style: const TextStyle(fontSize: 13)),
          ),
      ],
    );
  }
}
