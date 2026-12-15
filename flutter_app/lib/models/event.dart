import 'package:cloud_firestore/cloud_firestore.dart';

enum Consistency {
  normal('Normal', 300),
  jurasica('Jurásica', 750),
  espurruteo('Espurruteo', 150),
  cabra('Cabra', 50);

  final String displayName;
  final int baseWeight;
  const Consistency(this.displayName, this.baseWeight);

  static Consistency fromString(String value) {
    return Consistency.values.firstWhere(
      (e) => e.displayName.toLowerCase() == value.toLowerCase() || e.name.toLowerCase() == value.toLowerCase(),
      orElse: () => Consistency.normal,
    );
  }
}

enum PoopColor {
  cafe('Marrón'),
  amarillo('Amarillo'),
  verde('Verde'),
  negro('Negro'),
  rojo('Rojo'),
  arcilla('Arcilla/Blanco');

  final String displayName;
  const PoopColor(this.displayName);

  static PoopColor fromString(String value) {
    return PoopColor.values.firstWhere(
      (e) => e.displayName.toLowerCase() == value.toLowerCase() || e.name.toLowerCase() == value.toLowerCase(),
      orElse: () => PoopColor.cafe,
    );
  }
}

enum LocationTag {
  casa('Casa'),
  trabajo('Trabajo'),
  publico('Baño Público'),
  naturaleza('Naturaleza'),
  visita('Visita');

  final String displayName;
  const LocationTag(this.displayName);

  static LocationTag fromString(String value) {
    return LocationTag.values.firstWhere(
      (e) => e.displayName.toLowerCase() == value.toLowerCase() || e.name.toLowerCase() == value.toLowerCase(),
      orElse: () => LocationTag.casa,
    );
  }
}

class KKEvent {
  final String id;
  final String userId;
  final String? displayName;
  final DateTime timestamp;
  final int? duration; // en segundos
  final Consistency consistency;
  final PoopColor color;
  final LocationTag location;
  final int difficulty; // escala 1-5
  final double estimatedWeight; // en gramos
  final String? notes;
  final double? latitude;
  final double? longitude;

  KKEvent({
    required this.id,
    required this.userId,
    this.displayName,
    required this.timestamp,
    this.duration,
    required this.consistency,
    required this.color,
    required this.location,
    required this.difficulty,
    required this.estimatedWeight,
    this.notes,
    this.latitude,
    this.longitude,
  });

  /// Coordenada redondeada a 2 decimales (~1 km): los eventos los lee todo el
  /// grupo y la ubicación exacta delataba casas y trabajos (SEG-4, D4a).
  /// Mismo redondeo que `round2` en functions/index.js.
  static double? roundCoordinate(double? value) =>
      value == null ? null : (value * 100).round() / 100;

  // Fórmula matemática para estimar el peso en gramos
  static double calculateWeight({
    required Consistency consistency,
    required int? durationSeconds, // Mantenido por compatibilidad
    required int difficulty,
  }) {
    double base = consistency.baseWeight.toDouble();

    // Dificultad (1-5, factor 1.0 a 1.2)
    double difficultyFactor = 1.0 + ((difficulty - 1) * 0.05);

    double calculated = base * difficultyFactor;
    
    // Variabilidad coherente
    double clamped = calculated.clamp(50.0, 1000.0);

    return double.parse(clamped.toStringAsFixed(1));
  }

  // Calcula la racha consecutiva de registros diarios
  static int calculateStreak(List<KKEvent> userEvents) {
    if (userEvents.isEmpty) return 0;

    final dates = userEvents
        .map((e) => DateTime(e.timestamp.year, e.timestamp.month, e.timestamp.day))
        .toSet()
        .toList();

    dates.sort((a, b) => b.compareTo(a));

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    if (dates.first != today && dates.first != yesterday) {
      return 0;
    }

    int streak = 0;
    DateTime expectedDate = dates.first;

    for (var date in dates) {
      if (date == expectedDate) {
        streak++;
        expectedDate = expectedDate.subtract(const Duration(days: 1));
      } else if (date.isBefore(expectedDate)) {
        break;
      }
    }

    return streak;
  }

  // Calcula la nueva racha de forma incremental al registrar un evento,
  // comparando la fecha del nuevo evento con el último registro PREVIO.
  // Importante: [previousLastPoop] debe ser el lastPoop anterior al evento
  // que se está registrando, no el ya actualizado.
  static int calculateIncrementalStreak({
    required int currentStreak,
    required DateTime? previousLastPoop,
    required DateTime newEventDate,
  }) {
    if (previousLastPoop == null) {
      // Primera deposición del usuario
      return 1;
    }

    // Diferencia en días naturales (ignorando horas)
    final newMidnight = DateTime(newEventDate.year, newEventDate.month, newEventDate.day);
    final lastMidnight = DateTime(previousLastPoop.year, previousLastPoop.month, previousLastPoop.day);
    final differenceInDays = newMidnight.difference(lastMidnight).inDays;

    if (differenceInDays == 0) {
      // Mismo día: la racha se mantiene
      return currentStreak == 0 ? 1 : currentStreak;
    } else if (differenceInDays == 1) {
      // Día siguiente: racha incrementada
      return currentStreak + 1;
    }
    // Racha rota (hueco de más de un día o evento con fecha anterior)
    return 1;
  }

  /// Racha más larga (días naturales consecutivos) de todo el historial.
  static int calculateMaxStreak(List<KKEvent> events) {
    final days = events
        .map((e) => DateTime(e.timestamp.year, e.timestamp.month, e.timestamp.day))
        .toSet()
        .toList()
      ..sort();
    int best = 0;
    int run = 0;
    DateTime? prev;
    for (final day in days) {
      final consecutive =
          prev != null && DateTime(prev.year, prev.month, prev.day + 1) == day;
      run = consecutive ? run + 1 : 1;
      if (run > best) best = run;
      prev = day;
    }
    return best;
  }

  /// K$ que da registrar este evento (y que se devuelven al borrarlo).
  int get kcoinsReward {
    int reward = 15;
    if (latitude != null) reward += 10;
    if (difficulty >= 4) reward += 5;
    if (notes != null && notes!.length > 20) reward += 5;
    return reward;
  }

  /// Racha que se debe MOSTRAR (BUG-6). La guardada en `users` solo se
  /// recalcula al registrar o borrar, así que si el último registro es de
  /// antes de ayer la racha ya está rota aunque el documento diga otra cosa.
  static int displayStreak(int storedStreak, DateTime? lastPoop, {DateTime? now}) {
    if (lastPoop == null) return 0;
    final n = now ?? DateTime.now();
    final yesterday = DateTime(n.year, n.month, n.day - 1);
    final lastDay = DateTime(lastPoop.year, lastPoop.month, lastPoop.day);
    return lastDay.isBefore(yesterday) ? 0 : storedStreak;
  }

  factory KKEvent.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final consistencyVal = Consistency.fromString(data['consistency'] as String? ?? 'Normal');
    final durationVal = data['duration'] as int?;
    final difficultyVal = data['difficulty'] as int? ?? 3;

    return KKEvent(
      id: doc.id,
      userId: data['userId'] as String? ?? '',
      displayName: data['username'] as String?,
      timestamp: (data['timestamp'] as Timestamp).toDate(),
      duration: durationVal,
      consistency: consistencyVal,
      color: PoopColor.fromString(data['color'] as String? ?? 'Marrón'),
      location: LocationTag.fromString(data['location'] as String? ?? 'Casa'),
      difficulty: difficultyVal,
      estimatedWeight: (data['estimatedWeight'] as num? ?? calculateWeight(
        consistency: consistencyVal,
        durationSeconds: durationVal,
        difficulty: difficultyVal,
      )).toDouble(),
      notes: data['notes'] as String?,
      latitude: data['latitude'] != null ? (data['latitude'] as num).toDouble() : null,
      longitude: data['longitude'] != null ? (data['longitude'] as num).toDouble() : null,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      if (displayName != null) 'username': displayName,
      'timestamp': Timestamp.fromDate(timestamp),
      if (duration != null) 'duration': duration,
      'consistency': consistency.displayName,
      'color': color.displayName,
      'location': location.displayName,
      'difficulty': difficulty,
      'estimatedWeight': estimatedWeight,
      if (notes != null) 'notes': notes,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
    };
  }
}
