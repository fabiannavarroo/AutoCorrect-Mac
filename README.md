# AutoCorrect Mac

Autocorrector local de español para la barra de menús de macOS. Actúa sobre el editor enfocado mediante Accesibilidad. La primera distribución es una **beta para Apple Silicon**. La compatibilidad depende del control de texto que expone cada aplicación.

![Ajustes reales de AutoCorrect Mac en macOS](docs/ajustes.png)

## Instalación

1. Descarga el ZIP arm64 desde [la página de versiones](https://github.com/fabiannavarroo/AutoCorrect-Mac/releases). Requiere macOS 14 o posterior.
2. Descomprime el ZIP, mueve **AutoCorrect Mac.app** a Aplicaciones y ábrela. La beta lleva firma ad hoc y carece de notarización de Apple. Si Gatekeeper bloquea la apertura y confías en la descarga, utiliza **Abrir igualmente** en Ajustes del Sistema → Privacidad y seguridad.
3. Abre **Ajustes…** desde el icono de la barra de menús y pulsa **Revisar permiso de Accesibilidad**. Autoriza la aplicación en Ajustes del Sistema → Privacidad y seguridad → Accesibilidad. Vuelve al editor. Si macOS lo solicita, cierra y abre de nuevo AutoCorrect Mac.
4. En un documento vacío escribe letra a letra `tb porfavor tambien si `, con el espacio final. El resultado esperado es `También por favor también si `.

## Qué corrige

| Función | Comportamiento |
| --- | --- |
| Ortografía y tildes | Al terminar una palabra con espacio o puntuación aplica un repertorio conservador de errores frecuentes y valida el destino con NSSpellChecker en español. |
| Palabras unidas | Separa combinaciones expresamente reconocidas, como «porfavor», «sinembargo» y «derepente». |
| Abreviaturas | Incluye «tb» y «pq». El panel Diccionario permite crear, actualizar y eliminar expansiones. |
| Diccionario personal | Las palabras añadidas se conservan tal como se escribieron. Las preferencias se guardan en la cuenta local. |
| Mayúsculas | Aplica la inicial mayúscula al inicio del campo y tras un final de frase observado. |
| Deshacer | El menú permite revertir la corrección mientras siguen vigentes el campo, el texto sustituido y la posición del cursor. |
| Exclusiones | Acepta identificadores de aplicación. Incluye Terminal, iTerm2, Xcode, VS Code y Steam. También comprueba la categoría de juegos declarada por cada aplicación. |
| Inicio de sesión | Se activa desde General mediante SMAppService. macOS puede pedir aprobación en Ítems de inicio. |

General permite activar cada función por separado. El menú incluye una pausa global. El motor conserva formas ambiguas como «si», «el» y «esta». El repertorio incorporado es limitado.

## Acceso al texto y privacidad

La aplicación observa el foco y los cambios de selección y valor. Verifica la aplicación activa, el rol, el subrol, la entrada segura del sistema y la capacidad del editor para modificar texto seleccionado. Trabaja con rangos acotados del campo enfocado. Los controles seguros, los roles desconocidos y los editores incompatibles quedan fuera del procesamiento.

Los reemplazos utilizan Accesibilidad. La aplicación prescinde del portapapeles, de eventos sintéticos y de permisos de monitorización del teclado. El texto de la última sustitución se conserva temporalmente en memoria para deshacer. El proyecto carece de historial, telemetría y servicios de red. La identificación de campos protegidos depende de los metadatos de accesibilidad del editor.

## Desarrollo

El paquete Swift contiene un motor de reglas independiente y un ejecutable SwiftUI/AppKit. Para compilar y ejecutar las pruebas con Xcode instalado:

```sh
swift test
scripts/package.sh
open "dist/AutoCorrect Mac.app"
```

El script produce la aplicación y el ZIP arm64 en `dist/`. GitHub Actions ejecuta las pruebas y verifica la firma del paquete en macOS. Se utiliza versionado semántico para las etiquetas de distribución.

## Pruebas y compatibilidad

En un Mac M2 con 8 GB se comprobó el motor AX sobre un NSTextView real con texto de prueba, el restablecimiento de «tb» al deshacer y la suspensión al enfocar un NSSecureTextField. La prueba de integración ejecutó el monitor desde un proceso autorizado. La aplicación descargada necesita su propio permiso de Accesibilidad.

En Brave y Google Chrome for Testing, un área de texto de una página local con perfil temporal no completó la corrección de forma fiable. La beta omite los editores dentro de un área web para preservar el texto y su selección. ChatGPT, Discord y WhatsApp quedan pendientes de validación en sus editores de mensajes. Chrome de distribución normal queda pendiente de prueba. El consumo sostenido de batería y la latencia bajo carga aún no se han medido.

Distribuido bajo la [licencia MIT](LICENSE).
