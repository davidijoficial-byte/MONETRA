# MONETRA

**Personal Finance · Smart Savings**

Aplicación de finanzas personales para iPhone, con interfaz oscura, sin categorías de gastos y con movimientos individuales.

## Funciones implementadas en esta fase
- Resumen mensual calculado a partir de los movimientos registrados.
- Historial individual de ingresos y gastos.
- Alta, edición y eliminación de movimientos.
- Fecha de cada operación.
- Objetivo mensual de ahorro configurable.
- Persistencia local en el dispositivo mediante almacenamiento de preferencias.
- Recepción de texto desde Atajos mediante el enlace interno \`monetra://import?text=...\`.
- Extracción inicial de importe y comercio desde avisos bancarios.
- Detección de avisos repetidos idénticos recibidos en un intervalo corto.

## Flujo previsto con Ruralvía y Atajos
La automatización de iOS debe combinar el título y el cuerpo de la notificación de Ruralvía en una acción Texto, codificar ese texto para URL y abrir un enlace con este formato:

\`\`\`
monetra://import?text=TEXTO_CODIFICADO
\`\`\`

MONETRA recibe el enlace y registra automáticamente el movimiento cuando reconoce el comercio y el importe. Si el formato del aviso no se reconoce, abre el formulario de revisión para evitar guardar un gasto incorrecto. La fecha se registra como la hora de recepción/importación, salvo que se añada posteriormente extracción de fecha del propio aviso.

La compatibilidad con el enlace interno está añadida al código, pero todavía debe compilarse y probarse en un iPhone real. La automatización de Atajos también debe cambiar su acción final de «Compartir texto» a «Abrir URL» para utilizar el enlace anterior.

## Limitaciones de iOS
iOS no permite a MONETRA leer por sí sola el historial de notificaciones de Ruralvía. El flujo depende de que la automatización de Atajos proporcione el título y el cuerpo que expone el disparador de notificación. No se conecta a Ruralvía ni a Open Banking.

## Privacidad y almacenamiento
Los movimientos se guardan localmente en el dispositivo. Esta fase no incluye sincronización en la nube, copias de seguridad propias ni cifrado adicional de la base de datos. No introduzcas credenciales bancarias ni datos de acceso.

## Estado
Esta es una versión de desarrollo. Requiere análisis, pruebas automatizadas y pruebas funcionales en un dispositivo iOS antes de considerarse lista para uso diario o distribución.
