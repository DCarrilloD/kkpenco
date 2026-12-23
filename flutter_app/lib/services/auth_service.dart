import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_user.dart';
import '../utils/text_limits.dart';
import 'database_service.dart';

// Bandera global para simulación en plataformas no configuradas
bool useMockData = false;

class AuthService {
  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  // Email y tokens FCM, que solo lee el dueño (mismo doc que
  // FirestoreProfileRepository._privateDataRef)
  DocumentReference<Map<String, dynamic>> _privateRef(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('data');

  // Controlador de stream para el estado mock de autenticación
  static final _mockUserStreamController = StreamController<AppUser?>.broadcast();
  static AppUser? _mockCurrentUser;

  // Mapear el usuario de Firebase a AppUser
  AppUser? _mapFirebaseUser(User? user) {
    if (user == null) return null;
    return AppUser(
      uid: user.uid,
      displayName: user.displayName ?? 'Sin Nombre',
      photoURL: user.photoURL,
      email: user.email,
    );
  }

  // Stream para escuchar el estado de autenticación
  Stream<AppUser?> get userChanges {
    if (useMockData) {
      // Enviamos el usuario simulado inicialmente
      Future.microtask(() => _mockUserStreamController.add(_mockCurrentUser));
      return _mockUserStreamController.stream;
    }
    return _auth.authStateChanges().map(_mapFirebaseUser);
  }

  // Obtener usuario actual
  AppUser? get currentUser {
    if (useMockData) {
      return _mockCurrentUser;
    }
    return _mapFirebaseUser(_auth.currentUser);
  }

  // Obtener datos del perfil de usuario desde Firestore
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    if (useMockData) {
      final email = _mockCurrentUser?.email ?? 'mock@kkpenco.com';
      final bool isMockAdmin = email.contains('admin') || uid == 'mock_uid';
      return {
        'username': _mockCurrentUser?.displayName ?? 'Admin Mock',
        'email': email,
        'role': isMockAdmin ? 'admin' : 'user',
      };
    }
    try {
      final doc = await _db.collection('users').doc(uid).get();
      return doc.data();
    } catch (e) {
      debugPrint('Error al obtener perfil de usuario: $e');
      return null;
    }
  }

  // Registro
  Future<dynamic> signUp({
    required String username,
    required String email,
    required String password,
  }) async {
    if (useMockData) {
      throw Exception('El registro no está disponible en modo simulación. Inicia sesión como Invitado (cualquier email/pass).');
    }

    final cleanEmail = email.trim().toLowerCase();

    // El rol siempre se crea como 'user': las reglas de Firestore rechazan crear
    // el documento con role:'admin' (ver firestore.rules), así que el admin de un
    // despliegue nuevo se eleva manualmente desde la consola. Antes se intentaba
    // 'admin' para el primer usuario, lo que hacía fallar su propio registro.
    // La lista blanca la comprueba el servidor al crear la cuenta (función
    // checkWhitelist), así que la app no necesita leerla.
    try {
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      await userCredential.user?.updateDisplayName(username);

      final uid = userCredential.user!.uid;
      final batch = _db.batch()
        ..set(_db.collection('users').doc(uid), {
          'username': username,
          'role': 'user',
          'createdAt': FieldValue.serverTimestamp(),
        })
        // SEG-4: el email va aparte; el doc de `users` lo lee todo el grupo.
        // Con merge: la pantalla de los términos ya puede haber escrito en él.
        ..set(_privateRef(uid), {'email': cleanEmail}, SetOptions(merge: true));
      await batch.commit();

      return userCredential;
    } on FirebaseAuthException catch (e) {
      throw Exception(_translateAuthError(e.code));
    } catch (e) {
      // Errores de red o de Firestore: mensaje amable en vez del crudo.
      throw Exception('No se pudo completar el registro. Revisa tu conexión e inténtalo de nuevo.');
    }
  }

  // Iniciar sesión
  Future<dynamic> signIn({
    required String email,
    required String password,
  }) async {
    if (useMockData) {
      final String uid = email.contains('admin') ? 'mock_uid' : '${email.split('@')[0]}_uid';
      _mockCurrentUser = AppUser(
        uid: uid,
        displayName: email.split('@')[0],
        photoURL: null,
        email: email,
      );
      _mockUserStreamController.add(_mockCurrentUser); // Emitimos el usuario simulado
      return true;
    }
    try {
      final userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return userCredential;
    } on FirebaseAuthException catch (e) {
      throw Exception(_translateAuthError(e.code));
    }
  }

  String _translateAuthError(String code) {
    switch (code) {
      case 'weak-password':
        return 'La contraseña proporcionada es demasiado débil.';
      case 'email-already-in-use':
        return 'Ya existe una cuenta para ese correo electrónico.';
      case 'user-not-found':
        return 'No se encontró ningún usuario con ese correo electrónico.';
      case 'wrong-password':
        return 'La contraseña proporcionada es incorrecta.';
      case 'invalid-email':
        return 'El formato del correo electrónico no es válido.';
      case 'invalid-credential':
        return 'Credenciales inválidas. Verifica tu correo y contraseña.';
      case 'account-exists-with-different-credential':
        return 'Ya existe una cuenta con ese correo pero con otro método de acceso.';
      case 'operation-not-allowed':
        return 'Este método de acceso no está habilitado en Firebase (Authentication → Sign-in method).';
      case 'popup-blocked':
        return 'El navegador ha bloqueado la ventana de Google. Permite las ventanas emergentes e inténtalo de nuevo.';
      // La única función de bloqueo es la lista blanca (checkWhitelist)
      case 'blocking-function-error-response':
        return 'Tu correo no está en la lista de invitados de KKpenco. Pide al administrador que te añada.';
      default:
        return 'Ocurrió un error de autenticación. Código: $code';
    }
  }

  // --- GOOGLE SIGN-IN (OAuth) ---

  // initialize() de google_sign_in debe llamarse una sola vez por sesión de
  // app; el Future compartido evita dobles inicializaciones. En Android el
  // serverClientId sale del recurso default_web_client_id que genera el
  // plugin de google-services desde google-services.json.
  static Future<void>? _googleInitFuture;

  Future<void> _ensureGoogleInitialized() {
    return _googleInitFuture ??= GoogleSignIn.instance.initialize();
  }

  // En algunos dispositivos (ROMs custom con Credential Manager roto) el
  // selector de cuentas nunca llega a mostrarse y authenticate() se queda
  // pendiente para siempre. Pasado este plazo se salta al flujo web. Ojo:
  // también corre mientras el usuario tiene el selector abierto sin decidirse,
  // así que no debe ser demasiado corto.
  static const _googleAuthenticateTimeout = Duration(seconds: 12);

  /// Inicia sesión con Google. Devuelve `false` si el usuario cerró el
  /// selector de cuentas (no es un error); lanza [Exception] con mensaje
  /// amable en los fallos reales.
  Future<bool> signInWithGoogle() async {
    if (useMockData) {
      // El botón está oculto en mock (Windows no soporta google_sign_in);
      // esto es solo un cinturón de seguridad.
      throw Exception('Google Sign-In no está disponible en modo simulación.');
    }
    // En web no existen authenticate() ni signInWithProvider()
    if (kIsWeb) return _signInWithGoogleViaBrowser();

    try {
      await _ensureGoogleInitialized();
      final account = await GoogleSignIn.instance
          .authenticate()
          .timeout(_googleAuthenticateTimeout);
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw Exception('Google no devolvió una credencial válida. Inténtalo de nuevo.');
      }

      final userCredential = await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );

      // Con OAuth no se pasa por signUp: crear el doc de `users` la primera
      // vez (las reglas permiten crear el propio doc con rol 'user').
      await _ensureUserDocument(userCredential.user);
      return true;
    } on TimeoutException {
      debugPrint('authenticate() sin respuesta tras '
          '${_googleAuthenticateTimeout.inSeconds}s; probando flujo web.');
      return _signInWithGoogleViaBrowser();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return false;
      }
      debugPrint('GoogleSignInException: ${e.code} ${e.description}; probando flujo web.');
      return _signInWithGoogleViaBrowser();
    } on FirebaseAuthException catch (e) {
      throw Exception(_translateAuthError(e.code));
    }
  }

  // Plan B cuando Credential Manager falla o no responde: el flujo OAuth web
  // de Firebase (Custom Tab contra kkpenco-app-2026.firebaseapp.com), que no
  // depende de Google Play Services. En web es el único flujo, en una ventana.
  Future<bool> _signInWithGoogleViaBrowser() async {
    try {
      final provider = GoogleAuthProvider();
      final userCredential = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);
      await _ensureUserDocument(userCredential.user);
      return true;
    } on FirebaseAuthException catch (e) {
      // El usuario cerró la pestaña del navegador sin completar el login.
      if (e.code == 'web-context-canceled' ||
          e.code == 'web-context-cancelled' ||
          e.code == 'user-cancelled' ||
          e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request') {
        return false;
      }
      throw Exception(_translateAuthError(e.code));
    }
  }

  // Crea el documento de usuario si no existe (primer acceso por OAuth).
  Future<void> _ensureUserDocument(User? user) async {
    if (user == null) return;
    try {
      final docRef = _db.collection('users').doc(user.uid);
      final doc = await docRef.get();
      if (doc.exists) return;

      final fallbackName = user.email?.split('@').first ?? 'Sin Nombre';
      // SEG-5: el nombre de Google no pasa por la UI; se corta igual que ella
      final username = (user.displayName ?? fallbackName)
          .characters
          .take(maxUsernameLength)
          .toString();
      final email = user.email?.trim().toLowerCase();
      final batch = _db.batch()
        ..set(docRef, {
          'username': username,
          'role': 'user',
          if (user.photoURL != null) 'photoURL': user.photoURL,
          'createdAt': FieldValue.serverTimestamp(),
        });
      if (email != null) {
        batch.set(_privateRef(user.uid), {'email': email}, SetOptions(merge: true));
      }
      await batch.commit();
    } catch (e) {
      // La sesión ya está iniciada; si esta escritura falla (p. ej. red), no
      // se aborta el login. El email se reconcilia al arrancar de todos modos.
      debugPrint('Error creando el documento de usuario: $e');
    }
  }


  // Actualizar perfil (Nombre y Foto)
  Future<void> updateProfile({String? displayName, Uint8List? avatarImage}) async {
    if (useMockData) return;

    final user = _auth.currentUser;
    if (user == null) throw Exception('Usuario no autenticado.');

    String? photoUrl = user.photoURL;

    // Subir imagen si existe. Fijamos contentType explícito para que las reglas
    // de Storage (que exigen image/*) acepten la subida aunque el archivo del
    // picker venga como heic/octet-stream.
    if (avatarImage != null) {
      final ref = FirebaseStorage.instance.ref().child('avatars/${user.uid}.jpg');
      await ref.putData(avatarImage, SettableMetadata(contentType: 'image/jpeg'));
      photoUrl = await ref.getDownloadURL();
    }

    // Actualizar Firebase Auth
    if (displayName != null) {
      await user.updateDisplayName(displayName);
    }
    if (avatarImage != null) {
      await user.updatePhotoURL(photoUrl);
    }

    // Actualizar Firestore
    final updateData = <String, dynamic>{};
    if (displayName != null) updateData['username'] = displayName;
    if (photoUrl != null) updateData['photoURL'] = photoUrl;

    if (updateData.isNotEmpty) {
      await _db.collection('users').doc(user.uid).set(updateData, SetOptions(merge: true));
    }
    
    // Forzar actualización del stream local (Auth reload)
    await user.reload();
  }

  // Cerrar sesión
  Future<void> signOut() async {
    // Los eventos del grupo cacheados no sobreviven a la sesión (también
    // cubre el borrado de cuenta, que termina aquí)
    DatabaseService.invalidateGroupEventsCache();
    if (useMockData) {
      _mockCurrentUser = null;
      _mockUserStreamController.add(null);
      return;
    }
    // Si se entró con Google, cerrar también esa sesión: si no, el próximo
    // login reutiliza la cuenta anterior sin mostrar el selector.
    if (_googleInitFuture != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (e) {
        debugPrint('Error cerrando la sesión de Google: $e');
      }
    }
    await _auth.signOut();
  }

  // Cambiar contraseña
  // Cambiar Email
  /// [currentPassword] es null en las cuentas sin contraseña (Google).
  Future<void> changeEmail({
    required String? currentPassword,
    required String newEmail,
  }) async {
    if (useMockData) {
      return;
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('Usuario no autenticado.');
    }

    await reauthenticate(currentPassword);

    // Actualizar email vía verificación: Firebase envía un correo de confirmación
    // al nuevo email y el cambio se aplica al pulsar el enlace.
    // (firebase_auth 6 eliminó el antiguo updateEmail directo; ya no hay fallback.)
    // Firestore NO se toca aquí: el cambio solo es real cuando el usuario pulsa
    // el enlace; la copia se reconcilia en syncEmailWithFirestore() al arrancar.
    await user.verifyBeforeUpdateEmail(newEmail);
  }

  /// Reconcilia el displayName de Auth con el username de Firestore (aquí la
  /// fuente de verdad es Firestore, al revés que con el email): se ha visto
  /// que updateDisplayName() confirma el cambio en el servidor pero no llega
  /// a persistir en la caché local si la app se cierra justo después, dejando
  /// el displayName de Auth en null en el próximo arranque aunque Firestore
  /// esté bien. Como tracker/chat/duelos graban el nombre de cada registro
  /// leyendo directamente displayName (no username), ese desajuste se traduce
  /// en registros nuevos guardados para siempre como "Sin Nombre".
  ///
  /// Al revés, si al perfil le falta el username (en julio de 2026 el token
  /// FCM podía crear el doc antes que el registro, sin nombre), lo completa
  /// con el de Auth: sin él, el ranking lo muestra como "Sin Nombre".
  Future<void> syncDisplayNameFromFirestore() async {
    if (useMockData) return;
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final authName = user.displayName?.trim() ?? '';

      final docRef = _db.collection('users').doc(user.uid);
      final doc = await docRef.get();
      // Sin doc, lo está creando el registro: no adelantarse
      if (!doc.exists) return;
      final username = (doc.data()?['username'] as String?)?.trim() ?? '';

      if (authName.isEmpty && username.isNotEmpty) {
        await user.updateDisplayName(username);
      } else if (username.isEmpty && authName.isNotEmpty) {
        await docRef.update({
          'username': authName.characters.take(maxUsernameLength).toString(),
        });
      }
    } catch (e) {
      debugPrint('Error sincronizando displayName con Firestore: $e');
    }
  }

  /// Reconcilia la copia privada del email con el de Auth (fuente de verdad)
  /// y saca del doc público el email y el token FCM antiguos, que lee todo el
  /// grupo (SEG-4). Se llama al arrancar con sesión: cubre también un cambio
  /// de email confirmado por enlace después de que la app se cerrara.
  Future<void> syncEmailWithFirestore() async {
    if (useMockData) return;
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final authEmail = user.email?.trim().toLowerCase();

      final docRef = _db.collection('users').doc(user.uid);
      final privateRef = _privateRef(user.uid);
      final public = (await docRef.get()).data();
      final private = (await privateRef.get()).data();
      final legacyToken = public?['fcmToken'] as String?;

      final privateUpdate = <String, dynamic>{
        if (authEmail != null && private?['email'] != authEmail) 'email': authEmail,
        if (legacyToken != null) 'fcmTokens': FieldValue.arrayUnion([legacyToken]),
      };
      final hasLegacy = public != null &&
          (public.containsKey('email') || public.containsKey('fcmToken'));
      if (privateUpdate.isEmpty && !hasLegacy) return;

      final batch = _db.batch();
      if (privateUpdate.isNotEmpty) {
        batch.set(privateRef, privateUpdate, SetOptions(merge: true));
      }
      if (hasLegacy) {
        batch.update(docRef, {
          'email': FieldValue.delete(),
          'fcmToken': FieldValue.delete(),
        });
      }
      await batch.commit();
    } catch (e) {
      // Reconciliación en segundo plano: sin conexión se reintentará en el
      // próximo arranque.
      debugPrint('Error sincronizando email con Firestore: $e');
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (useMockData) {
      return; // Éxito inmediato en simulación
    }
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw Exception('Usuario no autenticado.');
    }

    // Reautenticar al usuario
    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(cred);

    // Actualizar contraseña
    await user.updatePassword(newPassword);
  }

  /// Si se puede entrar con Google: el modo simulado no tiene Firebase y
  /// Windows no soporta google_sign_in.
  bool get supportsGoogleSignIn => !useMockData;

  /// Si la cuenta entra con contraseña. Las de Google no tienen (BUG-3): se
  /// reautentican con Google y no pueden cambiar la contraseña.
  bool get usesPassword {
    if (useMockData) return true;
    final providers = _auth.currentUser?.providerData ?? const <UserInfo>[];
    return providers.any((p) => p.providerId == EmailAuthProvider.PROVIDER_ID);
  }

  /// Confirma la identidad antes de una operación sensible: con [password]
  /// si la cuenta tiene contraseña y, si no, eligiendo de nuevo la cuenta de
  /// Google (flujo web de Firebase, el mismo del plan B del login).
  Future<void> reauthenticate(String? password) async {
    if (useMockData) {
      return;
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('Usuario no autenticado.');
    }
    if (!usesPassword) {
      // login_hint propone la cuenta de la sesión: elegir otra daría
      // 'user-mismatch'. Se usa el email de Google, no el de Auth, que puede
      // haber cambiado con changeEmail.
      final google = user.providerData
          .where((p) => p.providerId == GoogleAuthProvider.PROVIDER_ID)
          .firstOrNull;
      final hint = google?.email ?? user.email;
      final provider = GoogleAuthProvider();
      if (hint != null) provider.setCustomParameters({'login_hint': hint});
      if (kIsWeb) {
        await user.reauthenticateWithPopup(provider);
      } else {
        await user.reauthenticateWithProvider(provider);
      }
      return;
    }
    if (user.email == null || password == null || password.isEmpty) {
      throw Exception('Introduce tu contraseña actual.');
    }
    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: password,
    );
    await user.reauthenticateWithCredential(cred);
  }

  /// Autodestrucción real de la cuenta vía Cloud Function `deleteMyAccount`.
  /// El borrado debe ser server-side (Admin SDK): las reglas de Firestore no
  /// permiten al dueño borrar su doc de `users` ni sus eventos de más de 5
  /// minutos, así que el antiguo batch de cliente fallaba siempre. La función
  /// borra eventos + monthly_stats + doc de usuario + Storage y, al final, el
  /// usuario de Auth. Aquí solo se llama y se cierra la sesión local (el
  /// usuario ya no existe en el servidor). Quien llama debe haber pasado
  /// antes por [reauthenticate]: con Google, repetirla aquí volvería a abrir
  /// el selector de cuentas. En el modo simulado no hay Functions: se borran
  /// los datos simulados del usuario y se cierra la sesión.
  Future<void> deleteMyAccountRemote() async {
    if (useMockData) {
      final uid = currentUser?.uid;
      if (uid != null) await DatabaseService().deleteAllUserData(uid);
      await signOut();
      return;
    }
    try {
      await FirebaseFunctions.instance
          .httpsCallable('deleteMyAccount')
          .call<Object?>();
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'No se pudo completar el borrado de la cuenta.');
    }

    // El usuario de Auth ya no existe en el servidor: cerrar la sesión local
    // para que authStateChanges lleve de vuelta a la pantalla de login. Con
    // signOut() se cierra también la de Google: si no, el siguiente «Entrar
    // con Google» reutilizaría la cuenta borrada sin preguntar.
    await signOut();
  }

  // Gestión de biometría
  static const String _biometricPrefKey = 'biometrics_enabled';

  /// En el modo simulado no se usa la huella real: la UI muestra un diálogo
  /// que la imita.
  bool get simulatesBiometrics => useMockData;

  /// local_auth no funciona en web.
  bool get supportsBiometrics => !kIsWeb;

  Future<bool> isBiometricEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_biometricPrefKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_biometricPrefKey, enabled);
    } catch (_) {}
  }
}
