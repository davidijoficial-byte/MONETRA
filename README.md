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
- Importación asistida pegando el texto de un aviso bancario; el importe y algunos formatos de comercio se detectan como ayuda.
- Detección básica de avisos duplicados cuando el texto recibido es idéntico.

## Importación bancaria: limitaciones
MONETRA no se conecta a Ruralvía ni a Open Banking. iOS no permite que una app de terceros lea libremente todos los SMS de Mensajes en segundo plano. La importación actual es asistida y requiere que el usuario pegue el aviso. La extracción depende del formato real del SMS y siempre debe revisarse antes de guardar. La integración con el menú Compartir/Atajos queda pendiente de desarrollo y pruebas en un iPhone real.

## Privacidad y almacenamiento
Los movimientos se guardan localmente en el dispositivo. Esta fase no incluye sincronización en la nube, copias de seguridad propias ni cifrado adicional de la base de datos. No introduzcas credenciales bancarias ni datos de acceso.

## Estado
Esta es una versión de desarrollo. Requiere análisis, pruebas automatizadas y pruebas funcionales en un dispositivo iOS antes de considerarse lista para uso diario o distribución.
