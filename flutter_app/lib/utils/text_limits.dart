// Longitud máxima (en caracteres) de los textos que escribe el usuario
// (SEG-5). La UI es la que corta: las reglas de Firestore aplican límites más
// holgados (username 100, notes 1000, content 2000) solo contra abusos.
const int maxUsernameLength = 30;
const int maxNotesLength = 300;
const int maxChatMessageLength = 500;
