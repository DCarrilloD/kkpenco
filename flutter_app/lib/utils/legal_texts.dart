/// Textos legales que se leen dentro de la app. Tienen que describir lo que la
/// app hace de verdad: si cambia un dato que se guarda o un servicio externo,
/// actualízalos y sube `termsVersion` (`profile_repository.dart`).
class LegalDocument {
  final String title;
  final List<({String title, String body})> sections;

  const LegalDocument({required this.title, required this.sections});
}

const String _updatedAt = 'Última actualización: 23 de diciembre de 2026.';

/// Cómo contactar con el responsable. La ficha de Google Play siempre muestra
/// su nombre y su correo.
const String _contact =
    'el correo de contacto que aparece en la ficha de KKpenco en Google Play';

const LegalDocument termsOfUse = LegalDocument(
  title: 'Términos de uso',
  sections: [
    (
      title: 'Qué es KKpenco',
      body: '$_updatedAt\n\n'
          'KKpenco es una app de humor para registrar tus visitas al baño y compartirlas con un grupo de amigos. '
          'No es una app médica: ni diagnostica ni sustituye a un profesional. Si algo te preocupa, consulta a tu médico.',
    ),
    (
      title: 'Quién puede usarla',
      body: 'Debes tener al menos 14 años. El acceso puede estar limitado a personas invitadas. '
          'Eres responsable de lo que se haga con tu cuenta.',
    ),
    (
      title: 'Lo que no se permite',
      body: 'Al escribir en el chat, subir fotos, elegir tu nombre o usar cualquier otra función, no puedes:\n'
          '• insultar, acosar o amenazar a nadie;\n'
          '• publicar contenido sexual, violento o ilegal;\n'
          '• difundir odio o discriminar;\n'
          '• publicar datos o fotos de otras personas sin su permiso;\n'
          '• hacerte pasar por otra persona, enviar spam o engañar.\n\n'
          'No hay ninguna tolerancia con este contenido ni con quien lo publica.',
    ),
    (
      title: 'Denunciar y bloquear',
      body: 'Para denunciar un mensaje o bloquear a su autor, mantenlo pulsado o toca los tres puntos que tiene al lado. '
          'Para denunciar o bloquear a un usuario, toca su nombre en la Clasificación.\n\n'
          'Las denuncias las revisa el administrador, que puede borrar el contenido y expulsar a quien incumpla estas normas. '
          'Si bloqueas a alguien, dejas de ver sus mensajes y retos y de recibir sus avisos.',
    ),
    (
      title: 'Tu contenido',
      body: 'Lo que publicas sigue siendo tuyo. Solo nos permites guardarlo y mostrarlo dentro de la app para que funcione. '
          'Puedes borrar tus mensajes cuando quieras y tu cuenta entera desde Perfil.',
    ),
    (
      title: 'Kakadólares y juegos',
      body: 'Los Kakadólares (K\$), los logros y los aspectos son parte del juego: no se compran con dinero real, '
          'no tienen valor económico y no se pueden canjear.',
    ),
    (
      title: 'Disponibilidad y cambios',
      body: 'La app es gratuita y se ofrece tal cual, sin garantía de que funcione siempre. '
          'Si estos términos cambian de forma importante, te pediremos que los aceptes de nuevo.\n\n'
          'Para cualquier duda, escribe a $_contact.',
    ),
  ],
);

const LegalDocument privacyPolicy = LegalDocument(
  title: 'Política de privacidad',
  sections: [
    (
      title: 'Responsable',
      body: '$_updatedAt\n\n'
          'El responsable de tus datos es el desarrollador de KKpenco, que figura en su ficha de Google Play. '
          'Para cualquier consulta sobre privacidad, escribe a $_contact.',
    ),
    (
      title: 'Qué datos guardamos',
      body: '• Cuenta: correo, nombre de usuario y, si la añades o entras con Google, tu foto de perfil. '
          'La contraseña la gestiona Firebase Authentication; nosotros no la vemos.\n'
          '• Registros: fecha, duración, consistencia, color, dificultad, tipo de lugar, peso estimado y las notas que escribas. '
          'Pueden revelar información sobre tu salud, así que solo los guardamos con tu consentimiento.\n'
          '• Ubicación: solo si pulsas «Geolocaliza la KK» o activas «Autolocalizar al Iniciar», y solo con la app abierta. '
          'Se redondea a 1 km aproximadamente antes de guardarla.\n'
          '• Chat: mensajes, fotos, reacciones y si estás escribiendo.\n'
          '• Juego: rachas, logros, duelos, puntuaciones y Kakadólares.\n'
          '• Moderación: a quién bloqueas, las denuncias que envías y cuándo aceptaste los términos.\n'
          '• Datos técnicos: un identificador del dispositivo para los avisos y los informes de errores, '
          'que incluyen el modelo del móvil y la versión del sistema.',
    ),
    (
      title: 'Para qué los usamos',
      body: 'Para que la app funcione: tu historial, la clasificación, el mapa, el chat, los duelos y los avisos. '
          'También para arreglar errores y evitar abusos. No hay publicidad, no vendemos tus datos y no hacemos perfiles comerciales.\n\n'
          'La base legal es tu consentimiento para los registros y la ubicación, la prestación del servicio para el resto, '
          'y nuestro interés legítimo en la seguridad de la app para los errores y las denuncias.',
    ),
    (
      title: 'Quién los ve',
      body: 'KKpenco es una app de grupo. Las demás personas con cuenta pueden ver tu nombre, tus registros '
          '(también las notas y la ubicación aproximada), tus estadísticas y lo que publicas en el chat, '
          'y pueden incluirlos en los informes que exportan.\n\n'
          'Tu correo, a quién bloqueas y el identificador de avisos no los ven los demás usuarios. '
          'Las denuncias solo las ve el administrador.',
    ),
    (
      title: 'Servicios externos',
      body: '• Google Firebase: guarda los datos, las fotos y las cuentas, envía los avisos y recoge los errores. '
          'Los servidores están en Estados Unidos.\n'
          '• Otros servicios de Google: inicio de sesión, comprobación de que la app es auténtica y tipos de letra. '
          'Si abres una ubicación en Google Maps, Google recibe esas coordenadas.\n'
          '• CARTO: sirve las imágenes del mapa y recibe tu dirección IP y la zona que miras.\n'
          '• OpenStreetMap (Nominatim): recibe coordenadas aproximadas, sin tu nombre, para saber el país.',
    ),
    (
      title: 'Cómo los protegemos',
      body: 'Los datos viajan cifrados entre la app y los servidores, y Google los guarda cifrados. '
          'Las reglas del servidor limitan lo que puede leer y cambiar cada cuenta: los demás usuarios no pueden leer '
          'tu correo, tu lista de bloqueados ni tu identificador de avisos. '
          'La ubicación se redondea en el móvil, antes de enviarla.',
    ),
    (
      title: 'Cuánto tiempo los guardamos',
      body: 'Mientras tengas la cuenta. Al borrarla se eliminan tu perfil, tus registros, tus mensajes, tus fotos, '
          'tus duelos y las denuncias que enviaste o recibiste. '
          'Pueden quedar mensajes de otras personas o avisos automáticos del chat que mencionen tu nombre, '
          'tu nombre en la lista de quien te bloqueó y los informes que alguien haya exportado antes.\n\n'
          'Si borras un mensaje con foto, deja de verse en el chat; el archivo se elimina al borrar la cuenta.\n\n'
          'Los informes de errores se conservan 90 días. Google puede tardar hasta 180 días en eliminar '
          'de sus copias de seguridad los datos de una cuenta borrada.',
    ),
    (
      title: 'Tus derechos',
      body: '• Borrar tu cuenta y tus datos: Perfil → «Autodestrucción de Cuenta e Historial».\n'
          '• Llevarte una copia de tus registros: Perfil → «Exportar JSON».\n'
          '• Corregir tu nombre, tu foto o tu correo: en Perfil.\n'
          '• Retirar el permiso de ubicación: en los ajustes del móvil.\n\n'
          'También puedes pedir el acceso a tus datos, oponerte a su uso, limitarlo o retirar tu consentimiento '
          'escribiendo a $_contact. Si crees que no los tratamos bien, puedes reclamar ante la '
          'Agencia Española de Protección de Datos (www.aepd.es).',
    ),
    (
      title: 'Menores',
      body: 'KKpenco no está dirigida a menores de 14 años. Si sabes que un menor la usa, escríbenos y borraremos su cuenta.',
    ),
  ],
);
