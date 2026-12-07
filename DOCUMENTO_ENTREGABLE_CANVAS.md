# PROPUESTA DE ASEGURAMIENTO DE CALIDAD DE CÓDIGO MEDIANTE PRUEBAS ESTÁTICAS Y PUERTAS DE CALIDAD

**Proyecto Evaluado:** Microscopio AI (Aplicación Móvil en Dart / Flutter integrada con Google Gemini API y Firebase)  
**Asignatura:** Calidad y Pruebas de Software / Ingeniería de Software  
**Modalidad de Entrega:** Documento Grupal para Canvas (Entregable Oficial)  
**Formato de Exposición:** Infografía Digital Interactiva  

---

## 1. Conceptos Fundamentales

### 1.1. Definición de Pruebas Estáticas
Las pruebas estáticas (*static testing*) son un conjunto de técnicas de verificación y aseguramiento de la calidad de software que analizan el código fuente, especificaciones de arquitectura, modelos y configuraciones **sin requerir la ejecución del programa** en un entorno de runtime (IEEE Computer Society, 2017).

Su adopción se fundamenta en el principio de **Shift-Left Testing**, el cual promueve el aseguramiento de calidad en las fases más tempranas del ciclo de vida del desarrollo de software (SDLC). De acuerdo con Pressman y Maxim (2020), el costo económico y temporal de corregir un defecto detectado durante la fase de codificación mediante análisis estático es entre **10 y 30 veces menor** que resolverlo tras su despliegue en producción o durante pruebas dinámicas tardías.

### 1.2. Tipos de Defectos que Permiten Identificar
A diferencia de los errores detectados en tiempo de ejecución, el análisis estático examina exhaustivamente la estructura interna del código mediante árboles de sintaxis abstracta (AST) y modelos de flujo de control, detectando:

1. **Defectos de Tipado y Null Safety:** Accesos inseguros a variables potencialmente nulas (`null-pointer dereferences`), conversiones de tipos inválidas y omisión del operador de desestructuración segura.
2. **Fugas de Recursos de Hardware y Memoria (*Memory Leaks*):** En aplicaciones móviles, falta de invocación de métodos de desecho (`dispose()`) en controladores de cámara (`CameraController`), controladores de animación o desuscripción de flujos de datos asíncronos (`StreamSubscription`).
3. **Vulnerabilidades de Seguridad (SAST):** Inclusión de claves de API en texto plano (como `GEMINI_API_KEY`), tokens de autenticación hardcodeados, uso de algoritmos criptográficos obsoletos y falta de validación de entradas que facilitan inyecciones.
4. **Deuda Técnica y Antipatrones:** Código inalcanzable (*dead code*), variables e importaciones declaradas sin uso, métodos excesivamente largos y alta complejidad ciclomática.
5. **Incumplimiento de Estándares de Codificación:** Violaciones a las convenciones de nomenclatura, formato inconsistente y omisión de constructores inmutables (`const`) que impactan el rendimiento de renderizado en Flutter.

### 1.3. Complementariedad con las Pruebas Dinámicas
Las pruebas estáticas y dinámicas no son alternativas excluyentes, sino **enfoques ortogonales y sinérgicos** en la pirámide de pruebas (Sommerville, 2016):
* **Pruebas Estáticas:** Identifican la **causa raíz interna** del defecto en el código en reposo (ejemplo: detectar que una llamada HTTP al servicio de inteligencia artificial carece de un bloque de captura de excepción o de un valor de *timeout*).
* **Pruebas Dinámicas:** Validan el **comportamiento observable del sistema en ejecución** (ejemplo: simular la pérdida de conectividad móvil, evaluar si la interfaz de usuario muestra adecuadamente el mensaje de error HTTP 503 por sobrecarga de Gemini o medir el tiempo de respuesta y consumo de batería).

Mientras la prueba estática garantiza que el código está estructuralmente sano y sigue las mejores prácticas, la prueba dinámica confirma que el software cumple los requerimientos funcionales y de rendimiento bajo condiciones reales de operación.

### 1.4. Diferenciación: Revisión Manual vs. Análisis Estático por Herramientas
Existe una distinción conceptual y operativa fundamental entre ambos métodos:

| Criterio | Revisión Manual (Peer Code Review / Inspección) | Análisis Estático Automatizado (Linters / SAST) |
| :--- | :--- | :--- |
| **Agente Evaluador** | Ingenieros de software y pares revisores. | Motores algorítmicos basados en AST y reglas formales. |
| **Foco de Inspección** | Lógica de negocio, diseño arquitectónico, experiencia de usuario y mantenibilidad conceptual. | Sintaxis, tipos, reglas de estilo, métricas numéricas y patrones de vulnerabilidades conocidos. |
| **Velocidad y Costo** | Lenta, requiere tiempo humano significativo y es costosa. | Instantánea (segundos), automatizable en CI y costo marginal cercano a cero. |
| **Determinismo** | Subjetivo, variable según el cansancio o sesgo del revisor. | 100% determinista, objetivo y consistente en cada ejecución. |
| **Capacidad Semántica** | Alta: entiende la intención del requerimiento y del usuario. | Nula: no sabe si el algoritmo resuelve el problema del cliente. |

---

## 2. Investigación y Comparativa de Tres Herramientas

Para el proyecto elegido (**Microscopio AI**, desarrollado en **Dart / Flutter**), se investigaron y compararon tres herramientas representativas de la industria bajo criterios estrictamente homogéneos:

### Herramienta 1: Dart Analyzer (`flutter analyze` & `flutter_lints`)
* **Naturaleza:** Analizador estático y linter oficial provisto por el equipo de Dart/Google, nativo en el SDK.
* **Problemas que Detecta:** Errores de compilación, inconsistencias de tipado estático, violaciones a la guía de estilo oficial de Dart (*Effective Dart*), malas prácticas de programación asíncrona (`unawaited_futures`) y optimizaciones de rendimiento de UI (omisión de constructores `const`).
* **Facilidad de Uso:** **Máxima (10/10)**. No requiere instalación adicional. Viene preconfigurado en cualquier proyecto Flutter y se personaliza de forma declarativa a través del archivo `analysis_options.yaml`.
* **Integración con CI/CD:** **Inmediata**. Se ejecuta en entornos de integración continua (GitHub Actions, GitLab CI) mediante el comando `flutter analyze`. Retorna código de salida `0` si el código está limpio o `1` si existen infracciones, bloqueando el pipeline de forma nativa.
* **Costo y Licencia:** 100% gratuito y de código abierto (Licencia BSD-3).

### Herramienta 2: Dart Code Metrics (DCM)
* **Naturaleza:** Analizador estático avanzado de grado profesional orientado al cálculo de métricas de software y antipatrones de diseño específicos para Flutter.
* **Problemas que Detecta:** Métricas cuantitativas (Complejidad Ciclomática, Complejidad Cognitiva, Halstead, Número de Parámetros, Líneas de Código Ejecutables) y más de 90 reglas especializadas en el árbol de renderizado de Flutter (ej. métodos `build()` excesivamente anidados o abuso de `setState`).
* **Facilidad de Uso:** **Alta (8.5/10)**. Se integra como herramienta de línea de comandos (`dcm analyze lib`) o plugin para editores (VS Code, Android Studio). La configuración se añade al mismo `analysis_options.yaml`.
* **Integración con CI/CD:** **Muy Buena**. Admite exportación de reportes en múltiples formatos (JSON, HTML, consola y formato SARIF para integrarse directamente con GitHub Code Scanning).
* **Costo y Licencia:** Modelo freemium (versión comunitaria abierta con reglas básicas y versión comercial por suscripción para equipos empresariales).

### Herramienta 3: SonarQube / SonarCloud
* **Naturaleza:** Plataforma líder de gobernanza de calidad de código fuente, análisis de seguridad continuo (SAST) y gestión de deuda técnica empresarial.
* **Problemas que Detecta:** Duplicación de código entre múltiples archivos, *Code Smells*, deuda técnica cuantificada en tiempo de remediación, vulnerabilidades de seguridad basadas en el estándar OWASP Top 10 y credenciales expuestas.
* **Facilidad de Uso:** **Media (7/10)**. Posee una curva de aprendizaje más pronunciada. Requiere configurar un servidor centralizado (SonarQube Server vía Docker) o un servicio SaaS (SonarCloud), configurar el archivo `sonar-project.properties` y generar tokens de autenticación.
* **Integración con CI/CD:** **Excelente**. Bloquea *Pull Requests* de manera visual mediante *webhooks*, decora las líneas de código con comentarios automáticos en GitHub/GitLab y provee una Puerta de Calidad configurable en entorno gráfico.
* **Costo y Licencia:** Versión *Community* gratuita y de código abierto para escaneos locales/CI; versiones *Developer/Enterprise* y SonarCloud de pago basadas en el volumen de líneas de código analizadas.

---

## 3. Métricas de Calidad de Código

Para gobernar objetivamente la mantenibilidad y fiabilidad de **Microscopio AI**, se seleccionaron tres métricas fundamentales:

### 3.1. Complejidad Ciclomática (McCabe, 1976)
* **Definición e Información que Aporta:** Mide el número de caminos de ejecución linealmente independientes a través del código fuente de un método o función. Se calcula formalmente a partir del grafo de flujo de control como:
  $$V(G) = E - N + 2P$$
  donde $E$ es el número de aristas, $N$ el número de nodos y $P$ el número de componentes conexos. De forma práctica, equivale al número de puntos de decisión condicional (`if`, `switch-case`, `while`, `catch`, operadores ternarios) más 1.
* **Relevancia para el Proyecto:** En *Microscopio AI*, los módulos de interacción con la API de Gemini y de procesamiento de cámara presentan múltiples ramas de control para gestionar estados de error (errores HTTP 503 por alta demanda del modelo, falta de permisos de cámara, desconexión de red o respuestas vacías). Un método con complejidad ciclomática elevada es propenso a regresiones y requiere una cantidad prohibitiva de casos de prueba unitaria para alcanzar una cobertura total de rutas.

### 3.2. Porcentaje de Duplicación de Código (*Code Duplication %*)
* **Definición e Información que Aporta:** Expresa la proporción matemática entre la cantidad de líneas de código duplicadas y el total de líneas de código del proyecto:
  $$\% \text{ Duplicación} = \left( \frac{\text{Líneas de Código Duplicadas}}{\text{Total de Líneas de Código}} \right) \times 100$$
  Indica si los desarrolladores están reutilizando abstracciones o recurriendo a la práctica de "copiar y pegar" bloques sintácticos similares.
* **Relevancia para el Proyecto:** En Flutter es sumamente común duplicar configuraciones de diálogos modales, estilos visuales de botones y encabezados de peticiones HTTP en diferentes pantallas. La duplicación dispersa la lógica: si Google actualiza la versión del endpoint de Gemini o el formato del JSON de respuesta, el equipo tendría que modificar manualmente múltiples archivos, aumentando el riesgo de inconsistencias graves.

### 3.3. Tamaño de Métodos y Widgets (*Lines of Code - LOC por Unidad*)
* **Definición e Información que Aporta:** Cuantifica el número de líneas de código efectivas por función, método o método de renderizado `Widget build(BuildContext context)`. Permite monitorear la adherencia al Principio de Responsabilidad Única (SRP) propuesto por Martin (2008).
* **Relevancia para el Proyecto:** En el framework Flutter, la estructura declarativa de widgets tiende a generar el problema conocido como *Widget Tree Hell*: métodos de construcción que superan las 150 líneas, anidando múltiples contenedores, detectores de gestos y layouts. Reducir y controlar el tamaño de los métodos obliga a los desarrolladores a extraer subwidgets modulares (`StatelessWidget`), lo cual no solo clarifica la lectura del código, sino que optimiza drásticamente el rendimiento de renderizado a 60 cuadros por segundo al evitar reconstrucciones innecesarias de árboles gigantes.

---

## 4. Criterios de Revisión Pre-Integración (Pull Requests)

Antes de autorizar la integración de un cambio de código a las ramas principales (`develop` o `main`), el equipo de *Microscopio AI* someterá el cambio al siguiente checklist, diferenciando estrictamente qué aspectos valida una herramienta y cuáles demandan juicio humano:

### Aspectos Comprobados por Herramientas Automáticas (Pipeline de CI)
1. **Formato Sintáctico Homogéneo:** Comprobado automáticamente por `dart format --output=none --set-exit-if-changed .`. Ningún desarrollador debe invertir tiempo discutiendo indentación o saltos de línea.
2. **Ausencia Absoluta de Errores y Advertencias Estáticas:** Verificado por `flutter analyze`. El código debe compilar limpiamente y cumplir las reglas de `flutter_lints` (cero variables sin uso, cero suscripciones no canceladas, constructores `const` aplicados).
3. **Escaneo de Secretos y Vulnerabilidades en Paquetes:** Herramientas automáticas (GitGuardian / `dart pub audit`) validan que no se hayan introducido claves privadas en el código ni dependencias con vulnerabilidades reportadas en CVEs.
4. **Cumplimiento de Umbrales Numéricos de Calidad:** La herramienta DCM o SonarQube valida que la complejidad ciclomática del método nuevo no exceda el límite permitido y que no exista duplicación en las líneas modificadas.

### Aspectos que Requieren Juicio de una Persona (Peer Code Review)
1. **Validez y Coherencia de la Lógica de Negocio:** Un revisor humano valida si el cambio cumple fielmente con el requerimiento funcional de la aplicación (por ejemplo: si la clasificación de la muestra microscópica se presenta con la claridad científica necesaria).
2. **Ingeniería de Prompts y Consideraciones Éticas de IA:** En un proyecto que consume modelos generativos de Google Gemini, el revisor debe evaluar si el *prompt del sistema* previene alucinaciones y añade las advertencias de deslinde de responsabilidad médica correspondientes.
3. **Diseño Arquitectónico y Desacoplamiento:** El revisor verifica que la capa visual (UI) no esté acoplada a llamadas HTTP directas ni maneje estado global descontrolado, exigiendo el uso de capas de repositorio o servicios especializados.
4. **Claridad Semántica y Nomenclatura:** Juicio sobre la legibilidad del código: ¿Los nombres de las clases y funciones expresan claramente su propósito en el dominio del problema? (ej. `MicroscopeSampleAnalyzer` en vez de `DataHandler2`).

---

## 5. Puerta de Calidad Propuesta (Quality Gate)

Se define una **Puerta de Calidad Automatizada** que actúa como filtro infranqueable en el pipeline de Integración Continua (GitHub Actions). Se establecen **tres condiciones obligatorias** para autorizar la integración de cualquier cambio de código:

### Condición 1: Cero Errores y Cero Advertencias en el Análisis Estático
* **Regla y Umbral Propuesto:**  
  `flutter_analyze_errors == 0 && flutter_analyze_warnings == 0`
* **Justificación Técnica:**  
  En Dart/Flutter, una advertencia de análisis estático (como omitir el `await` en una función asíncrona o no liberar un controlador de hardware) suele traducirse directamente en un error catastrófico en producción: congelamiento de la interfaz o fallas de memoria. Mantener tolerancia cero erradica la acumulación progresiva de bugs silenciosos.
* **Acción si no se cumple:**  
  El pipeline de CI finaliza con código de error (`exit 1`) y bloquea automáticamente la opción de mezclar (*Merge*) en GitHub/GitLab. El autor del cambio debe ejecutar `flutter analyze` en su estación local, corregir todas las advertencias reportadas y enviar un nuevo commit.

### Condición 2: Complejidad Ciclomática Máxima por Función ≤ 10
* **Regla y Umbral Propuesto:**  
  `Max_Cyclomatic_Complexity(New_Methods) ≤ 10`
* **Justificación Técnica:**  
  Conforme a las directrices de McCabe (1976) y Martin (2008), una función con una complejidad ciclomática menor o igual a 10 se considera simple, comprensible y de bajo riesgo de mantenimiento. Al acotar este indicador en el código nuevo, se garantiza que los algoritmos de comunicación con la API de IA permanezcan modulares y completamente testeables.
* **Acción si no se cumple:**  
  El sistema de análisis emite una alerta de bloqueo y marca el Pull Request con el estado de *Changes Requested*. El desarrollador debe refactorizar el método aplicando técnicas como *Extract Method* (extracción de submétodos especializados) o polimorfismo, fragmentando las decisiones complejas antes de volver a solicitar revisión.

### Condición 3: Porcentaje de Duplicación en Código Nuevo = 0.0%
* **Regla y Umbral Propuesto:**  
  `Duplicated_Lines_Density(New_Code) == 0.0%` (Tolerancia máxima global del repositorio < 3.0%).
* **Justificación Técnica:**  
  Permitir que un nuevo cambio introduzca código duplicado institucionaliza la degradación del sistema. La política de duplicación cero en código nuevo obliga al equipo a diseñar componentes y utilidades reutilizables desde el primer momento, frenando el crecimiento de la deuda técnica.
* **Acción si no se cumple:**  
  El reporte de CI lista los bloques y archivos implicados en la duplicación. El cambio es rechazado automáticamente hasta que el desarrollador extraiga la lógica duplicada hacia un widget reutilizable (en `lib/widgets/common/`) o hacia un servicio utilitario compartido.

---

## 6. Conclusión y Recomendación Final

### 6.1. Herramienta Recomendada
Para el proyecto **Microscopio AI**, el equipo recomienda formalmente la adopción de una **solución combinada y especializada**:
$$\mathbf{Dart\ Analyzer\ (flutter\_lints)\ +\ Dart\ Code\ Metrics\ (DCM)}$$

### 6.2. Justificación de Ventajas para el Proyecto
1. **Alineación Nativa con Flutter:** Dart Analyzer viene preinstalado en el SDK y DCM está diseñado con conocimiento profundo de los árboles de widgets y el ciclo de vida de Flutter. Ambas herramientas superan a soluciones genéricas al detectar problemas intrínsecos de aplicaciones móviles (fugas de memoria en cámaras, llamadas innecesarias a repintado).
2. **Feedback Inmediato sin Fricción:** Los análisis se ejecutan en milisegundos directamente dentro de los entornos de desarrollo (VS Code, Android Studio), permitiendo que el desarrollador reciba retroalimentación instantánea mientras escribe código, sin esperar la ejecución de servidores remotos.
3. **Cero Sobrecarga de Infraestructura:** No demanda el despliegue ni mantenimiento de un servidor dedicado con base de datos (a diferencia de SonarQube on-premise), lo cual resulta óptimo para un equipo ágil de desarrollo de software.
4. **Integración Directa en GitHub Actions:** Ambos componentes se configuran fácilmente mediante scripts sencillos de consola y admiten la exportación de resultados al estándar abierto SARIF para auditoría y visualización de seguridad.

### 6.3. Limitaciones y Estrategia de Mitigación
* **Limitación 1: Falta de un Cuadro de Mando Histórico Global.** A diferencia de SonarQube, Dart Analyzer por sí solo no provee una interfaz gráfica web para observar la evolución temporal de la deuda técnica.  
  *Mitigación:* Se mitiga integrando DCM con exportación de reportes HTML en los artefactos de GitHub Actions y publicando métricas consolidadas en el resumen del Pull Request.
* **Limitación 2: Imposibilidad de Evaluar la Semántica de la Inteligencia Artificial.** Ninguna herramienta estática puede juzgar si las respuestas del modelo Gemini son científicamente válidas o clínicamente pertinentes.  
  *Mitigación:* Se mitiga mediante el protocolo de **Revisión Manual por Pares (Peer Review)** establecido en los criterios de aceptación, donde el factor humano valida la calidad del prompt y la mitigación de alucinaciones.

---

## 7. Referencias Bibliográficas (Normas APA 7.ª Edición)

* Dart Foundation. (2024). *Customizing static analysis in Dart and Flutter*. Google Open Source. https://dart.dev/tools/analysis
* IEEE Computer Society. (2017). *IEEE Standard for Software Reviews and Audits* (IEEE Std 1028-2008). Institute of Electrical and Electronics Engineers. https://doi.org/10.1109/IEEESTD.2008.4601584
* Martin, R. C. (2008). *Clean Code: A Handbook of Agile Software Craftsmanship*. Prentice Hall.
* McCabe, T. J. (1976). A complexity measure. *IEEE Transactions on Software Engineering*, SE-2(4), 308–320. https://doi.org/10.1109/TSE.1976.233837
* Pressman, R. S., & Maxim, B. R. (2020). *Software Engineering: A Practitioner's Approach* (9.ª ed.). McGraw-Hill Education.
* Sommerville, I. (2016). *Software Engineering* (10.ª ed.). Pearson Education.
