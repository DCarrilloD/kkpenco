import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../services/push_notification_service.dart';
import '../widgets/responsive_layout.dart';
import 'legal_screen.dart';

/// Deja pasar a [child] solo a quien ha aceptado los términos: Google Play
/// exige aceptarlos antes de poder publicar nada. Va después del login, así
/// que cubre el registro con correo, el de Google y las cuentas antiguas.
class TermsGate extends StatefulWidget {
  final String uid;
  final Widget child;

  const TermsGate({super.key, required this.uid, required this.child});

  @override
  State<TermsGate> createState() => _TermsGateState();
}

class _TermsGateState extends State<TermsGate> {
  final _dbService = DatabaseService();

  bool? _accepted; // null mientras se comprueba
  bool _termsChecked = false;
  bool _healthChecked = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    bool accepted;
    try {
      accepted = await _dbService.hasAcceptedTerms(widget.uid).timeout(const Duration(seconds: 8));
    } catch (e) {
      // Sin red y sin copia local no se sabe: volver a pedirlos no hace daño
      debugPrint('No se pudo comprobar si se aceptaron los términos: $e');
      accepted = false;
    }
    if (mounted) setState(() => _accepted = accepted);
  }

  Future<void> _accept() async {
    await _dbService.acceptTerms(widget.uid);
    if (mounted) setState(() => _accepted = true);
  }

  Future<void> _decline() async {
    // Como al cerrar sesión desde el perfil: una cuenta antigua puede tener
    // registrado este móvil para los avisos
    await PushNotificationService().unregisterDeviceForUser(widget.uid);
    await AuthService().signOut();
  }

  Widget _buildCheck({
    required bool value,
    required ValueChanged<bool?> onChanged,
    required String text,
  }) {
    return CheckboxListTile(
      value: value,
      onChanged: onChanged,
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      activeColor: Colors.brown[400],
      title: Text(text, style: const TextStyle(color: Colors.white, fontSize: 14)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accepted = _accepted;
    if (accepted == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (accepted) return widget.child;

    return ResponsiveLayout(
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Antes de empezar',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'KKpenco es para echarse unas risas con el grupo. No se permiten insultos, acoso, '
                    'contenido sexual o violento ni fotos de otras personas sin su permiso. '
                    'Puedes denunciar mensajes y bloquear a quien quieras.',
                    style: TextStyle(color: Colors.white70, fontSize: 14, height: 1.45),
                  ),
                  const SizedBox(height: 8),
                  const LegalLinks(),
                  const SizedBox(height: 8),
                  _buildCheck(
                    value: _termsChecked,
                    onChanged: (v) => setState(() => _termsChecked = v ?? false),
                    text: 'Tengo 14 años o más y acepto los Términos de uso y la Política de privacidad.',
                  ),
                  _buildCheck(
                    value: _healthChecked,
                    onChanged: (v) => setState(() => _healthChecked = v ?? false),
                    text: 'Consiento que KKpenco guarde mis registros, que pueden revelar datos sobre mi salud, '
                        'y que los demás usuarios los vean.',
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _termsChecked && _healthChecked ? _accept : null,
                    style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                    child: const Text('Aceptar y continuar',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _decline,
                    style: TextButton.styleFrom(foregroundColor: Colors.grey[400]),
                    child: const Text('No acepto, cerrar sesión'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
