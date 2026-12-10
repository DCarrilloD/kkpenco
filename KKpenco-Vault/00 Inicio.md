---
tags: [kkpenco, moc]
aliases: [Home, Índice, Mapa del vault]
---
# 💩 KKpenco: vault del proyecto

> [!info] En una frase
> **KKpenco** es una app social y humorística para registrar deposiciones ("KKs") dentro de un grupo de amigos. Tiene tracker con cronómetro, ranking, rachas, duelos 1v1, chat, 64 logros, una economía de monedas ("Kakadólares") y cuatro minijuegos. Está hecha con **Flutter + Firebase** y la interfaz está en español.

- **Versión en `pubspec.yaml`:** `5.4.4+17` · **Último commit:** `9c1240b` (2026-07-08) · **Rama:** `main`
- **Vault generado:** 2026-12-10, a partir de una revisión completa del código.
- Para empezar, lee [[Qué es KKpenco]] → [[Arquitectura general]] → [[Modo simulación (mock)]].

## 🗺️ Mapa

### 1 · Visión general
- [[Qué es KKpenco]]: concepto, público y funcionalidades
- [[Stack tecnológico]]: Flutter, Firebase, Flame y dependencias
- [[Estructura del repositorio]]: qué hay en cada carpeta
- [[Comandos, build y despliegue]]: ejecutar, testear, publicar y CI

### 2 · Arquitectura
- [[Arquitectura general]]: capas, flujo de datos y decisiones de diseño
- [[Modo simulación (mock)]]: el patrón central `useMockData`
- [[Arranque y navegación]]: `main.dart`, `AuthWrapper` y las 4 pestañas

### 3 · Backend (Firebase)
- [[Modelo de datos Firestore]]: colecciones, campos e índices
- [[AuthService]]: login, Google Sign-In y gestión de la cuenta
- [[DatabaseService]]: el servicio de datos único (~2500 líneas)
- [[Reglas de seguridad]]: Firestore y Storage
- [[Cloud Functions]]: push en servidor y borrado de cuenta
- [[Notificaciones push]]: FCM de cliente a servidor

### 4 · Funcionalidades
- [[Tracker]] · [[KKEvent y fórmula de peso]] · [[Rachas]]
- [[Ranking, duelos y empujones]] · [[Chat COS]]
- [[Perfil y gestión de cuenta]] · [[Panel de estadísticas]] · [[Mapa de calor y conquista mundial]]
- [[Logros]] · [[Kakadólares y tienda]] · [[Panel de administración y whitelist]]

### 5 · Modo Juanito (minijuegos)
- [[Modo Juanito]]: sesión Zen, tienda y bonus por título
- [[Arquitectura de los minijuegos]]: Flame, host común y optimizaciones
- [[Caca Catch]] · [[Flappy Poop]] · [[Toilet Jump]] · [[Poop Invaders]]

### 6 · Android
- [[Widgets de escritorio]]: los 5 widgets y el isolate de background
- [[Configuración Android y firma]]: applicationId, firma, SHA y Play

### 7 · Calidad
- [[Tests]]

### 8 · Historia y estado
- [[Historia del proyecto]]
- [[Pendientes, riesgos y hallazgos]]: **resultado de la revisión**
- 📁 Planes de mejora → [[Resumen y estado de los planes]]

### Referencia
- [[Glosario]]

```mermaid
mindmap
  root((KKpenco))
    App Flutter
      Tracker
      Ranking y duelos
      Chat COS
      Perfil
      Modo Juanito
        Caca Catch
        Flappy Poop
        Toilet Jump
        Poop Invaders
    Firebase
      Auth
      Firestore
      Storage
      FCM
      Cloud Functions
    Android
      5 widgets
      Isolate de background
    Desarrollo
      Modo mock en Windows
      47 tests
      CI GitHub Actions
```
