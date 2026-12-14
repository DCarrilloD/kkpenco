/// Separación mínima entre llamadas a un servicio externo. REN-3: la política
/// de uso de Nominatim permite como mucho una petición por segundo.
///
/// El turno se reserva de forma síncrona antes de esperar, así que varias
/// llamadas concurrentes (p. ej. dos cargas del mapa a la vez) también quedan
/// espaciadas entre sí.
class RateLimiter {
  RateLimiter(
    this.minGap, {
    DateTime Function()? now,
    Future<void> Function(Duration)? delay,
  })  : _now = now ?? DateTime.now,
        _delay = delay ?? Future<void>.delayed;

  final Duration minGap;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _delay;
  DateTime? _nextSlot;

  /// Espera (si hace falta) hasta el siguiente turno libre.
  Future<void> wait() async {
    final now = _now();
    final next = _nextSlot;
    final slot = (next == null || next.isBefore(now)) ? now : next;
    _nextSlot = slot.add(minGap);
    final pending = slot.difference(now);
    if (pending > Duration.zero) await _delay(pending);
  }
}
