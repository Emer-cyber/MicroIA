# Microscopio AI

Aplicación Flutter para Android: captura una imagen, solicita a Gemini una
identificación probable, información, componentes, ventajas y desventajas, y
permite preguntas que conservan el contexto de la muestra.

La app usa la cámara del teléfono; el aumento óptico depende de la cámara o del
microscopio que se coloque delante. El archivo `assets/model.tflite` no interviene
en el análisis actual: la imagen se envía a Gemini y requiere Internet.

## Configuración

Configura `.env` según `.env.example`, con una clave válida en `GEMINI_API_KEY`.
`GEMINI_MODEL` es opcional; por defecto se usa `gemini-flash-latest`.
La configuración local usa `gemini-3.5-flash-lite`, verificado con una imagen y
una pregunta de seguimiento. Durante la revisión, `gemini-flash-latest` y
`gemini-3.8-flash` devolvieron HTTP 503 por alta demanda; `gemini-2.5-flash`
rechazó el acceso para este proyecto. La lista de modelos por sí sola no
garantiza que una solicitud de generación funcione.
La configuración se incluye al compilar: después de cambiarla hay que generar
e instalar otro APK. `gemini-1.5-flash` ya no está disponible.

El alias `latest` puede cambiar de versión y comportamiento; no garantiza que
la API nunca falle. Las cuotas, permisos y conexión siguen siendo necesarios.

Los scripts leen la clave desde `.env` o desde las variables del entorno.
La clave se empaqueta en el APK mediante `.env`; para una distribución pública
conviene trasladar las solicitudes a un servidor que gestione la clave.

## Verificación y compilación

```powershell
flutter pub get
flutter analyze
flutter test
dart run test_list_models.dart
dart run test_api.dart
flutter build apk --release
```

`test_api.dart` hace dos solicitudes reales: analiza el icono del proyecto y
pregunta por un identificador para comprobar el contexto. También acepta la
ruta de una imagen PNG o JPEG: `dart run test_api.dart ruta/a/muestra.jpg`.

APK: `build/app/outputs/flutter-apk/app-release.apk`, versión 1.0.1 (build 2).
Cuando se autorice compilarlo, instálalo para reemplazar la versión anterior
y prueba **Analizar Muestra**. Esta revisión no genera un APK nuevo.
Esta compilación conserva la firma de depuración que ya usaba el proyecto.

