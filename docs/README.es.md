<!--
Esta página existe en cinco idiomas: README.md (coreano), docs/README.en.md, docs/README.ja.md, docs/README.zh-TW.md, docs/README.es.md
Si cambias una, cambia las demás en el mismo commit. Los textos del dibujo están en docs/story/<idioma>.json; ejecuta node docs/story/build.mjs para volver a generarlo.
-->
<p align="center"><a href="../README.md">한국어</a> · <a href="README.en.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-TW.md">繁體中文</a> · <b>Español</b></p>

<p align="center"><img src="../icons/1-cat.png" width="180" alt="Un gato con auriculares, el logotipo de Non-Stop Sound"></p>

<h1 align="center">Non-Stop Sound</h1>

<p align="center"><b>Pones un vídeo y la música se pausa. Acaba el vídeo y la música sigue.</b><br>Una app para la barra de menús del Mac que pausa y reanuda por ti YouTube Music en Chrome</p>

<p align="center"><a href="https://github.com/Amylo-jh/non-stop-sound/releases/latest"><b>Descargar la última versión</b></a><br>macOS 14.4 o posterior · Google Chrome 116 o posterior · Gratis y de código abierto</p>

> **Es una versión beta.** Por ahora la instalación lleva algún paso más (macOS bloquea la primera apertura y la extensión de Chrome se añade a mano), y puede que tengas que volver a permitir el acceso al sonido tras una actualización. Si algo se te resiste, mira primero las [preguntas frecuentes y problemas conocidos](#preguntas-frecuentes-y-problemas-conocidos).

## Instalación rápida

**1. Abre la app**

1. Descarga `NonStopSound-<versión>.zip` de la [última versión](https://github.com/Amylo-jh/non-stop-sound/releases/latest) y ábrelo. No necesitas el archivo `.sig`.
2. Mueve **Non-Stop Sound** a la carpeta **Aplicaciones** y ábrela. No funciona desde ningún otro sitio.
3. La primera vez, macOS la bloquea. Pulsa **Aceptar** (o **Listo**), no el botón que la manda a la papelera.
4. Abre **Ajustes del Sistema > Privacidad y seguridad** y, abajo, pulsa **Abrir igualmente** (o **Abrir de todos modos**). macOS te pedirá la contraseña del Mac.

**2. Conecta Chrome**

1. Al abrir la app aparece la configuración inicial. Elige el idioma y deja **YouTube Music** como app de música.
2. Escribe `chrome://extensions` en la barra de direcciones de Chrome y activa el **Modo de desarrollador** arriba a la derecha.
3. En la ventana de la app, pulsa **Ver la carpeta de la extensión** y arrastra la carpeta `NonStopSound-extension` a esa página de Chrome. En unos 30 segundos la app mostrará **Conectado**.

**3. Empezar**

1. Elige el dispositivo con el que escuchas, por ejemplo tus auriculares.
2. En el paso **Detectar otras apps**, pulsa **Permitir**, permite la **grabación del audio del sistema** cuando macOS lo pida y pulsa **Volver a abrir**. La app solo mide el volumen de las demás apps y nunca guarda el sonido.
3. Elige si las llamadas pausan la música y si quieres un atajo, y pulsa **Empezar**.

> **¿Por qué la bloquea macOS?** Porque la app no está certificada por Apple, algo que exige pagar el Apple Developer Program. Si no te fías, puedes compilarla tú a partir del código. No desactives las funciones de seguridad de macOS. Por el mismo motivo, **tienes que volver a permitir la grabación del audio del sistema cada vez que instales una versión nueva.** La app te avisa al abrirse.
>
> Probada en un Mac con chip de Apple. Aún no se ha probado en un Mac con Intel.

🐱 Esta app está hecha 100% con vibe coding, así que a veces puede ser un poco torpe. Pruébala sin compromiso y, si ves algo raro, cuéntamelo en [Issues](https://github.com/Amylo-jh/non-stop-sound/issues).

## Por qué la hice

<p align="center"><img src="story/es.png" width="680" alt="Navegas con música puesta y reproduces un vídeo de gatos. Hasta ahora tenías que pausar la música y volver a ponerla al acabar el vídeo. Con Non-Stop Sound la música se pausa sola y sigue sola cuando acaba el vídeo."></p>

Estaba mirando Twitter con música puesta y apareció un vídeo de gatos. Le di a reproducir, pero la música seguía sonando, así que la pausé y volví a ver el vídeo desde el principio. Al acabar, también tuve que volver a poner la música yo.

Pasa lo mismo cuando alguien comparte un Short de gatos en Discord. El vídeo empieza en cuanto lo pulso, pero la música lo tapa, y otra vez a pausar y a reproducir. Si se me olvida, tardo un buen rato en darme cuenta del silencio. Al final, navegar dejó de ser divertido.

Por eso hice una app que pausa y reproduce la música por mí.

## Cómo se usa

Abre YouTube Music en Chrome y pon una canción. Ya está. Sigue a lo tuyo.

| Cuándo | Qué pasa |
|---|---|
| Pones un vídeo en otra pestaña de Chrome | La música se pausa y sigue cuando para el sonido |
| Suena otra app | La música se pausa si el sonido dura más de 1 segundo y sigue cuando para |
| Estás en una llamada | La música se pausa mientras la app de llamadas usa el micrófono y sigue 3 segundos después de terminar |
| Pausas tú la música | Se queda en pausa hasta que la pongas de nuevo |
| Se acaba la lista de reproducción | Vuelve a empezar. También puede parar y avisarte |
| Escuchas con un dispositivo que no elegiste | Nada |
| Quieres desactivarla un rato | Apágala 30 minutos o 1 hora desde el icono de la barra de menús, o usa el atajo (⌃⌥⌘N, que puedes cambiar y probar al momento) |

Lo demás, como ignorar una app o decidir a partir de qué volumen reacciona, está en **Ajustes**, en el icono de la barra de menús.

**¿No funciona?** Abre **Estado** en la ventana de la app. Verás qué falla y botones para arreglarlo. Los problemas más comunes están reunidos [más abajo](#preguntas-frecuentes-y-problemas-conocidos).

La app está en español, inglés, japonés, coreano y chino tradicional. Sigue el idioma de macOS y puedes cambiarlo en la pantalla **General**.

## Preguntas frecuentes y problemas conocidos

Pulsa lo que te está pasando para abrirlo.

<details>
<summary><b>Suenan dos YouTube Music a la vez</b></summary>

Si pones YouTube Music en su app (la que se instala desde Chrome) y también en una pestaña de Chrome, las canciones se solapan. Non-Stop Sound considera que ambas son tu música, así que al poner una no pausa la otra. Pasa lo mismo con dos pestañas.

**Pon la música solo en la app o en una pestaña, y pausa tú la otra.** Si pones otro vídeo se pausan las dos, aunque una puede tardar unos 2 segundos más. Cuando el vídeo termina, solo sigue una de ellas.

</details>

<details>
<summary><b>macOS bloquea la app la primera vez</b></summary>

La app no está certificada por Apple, así que ocurre una vez. Sigue el paso 1 de la [instalación rápida](#instalación-rápida): pulsa **Aceptar** (o **Listo**) y luego **Abrir igualmente** en Ajustes del Sistema.

</details>

<details>
<summary><b>Tras actualizar, la música no se pausa con otras apps</b></summary>

Si se pausa con otras pestañas de Chrome pero no con otras apps, casi siempre es por el permiso de **grabación del audio del sistema**. macOS lo retira en cada actualización.

1. Abre **Ajustes del Sistema > Privacidad y seguridad > Grabación de pantalla y del audio del sistema**.
2. Activa Non-Stop Sound en la lista **Solo grabación del audio del sistema**. Si ya está activada, desactívala y actívala.
3. Pulsa **Volver a abrir** en la app.

Si el permiso está concedido, puede que el sonido sea más bajo que el nivel elegido o que hayas decidido ignorar esa app. Míralo en la pantalla **Sonido de apps**.

</details>

<details>
<summary><b>Dice que estoy en una llamada y no es así</b></summary>

Si dictas texto en Chrome con una web de Google Meet, Teams, Zoom o Discord abierta, cuenta como llamada. La app sabe que Chrome usa el micrófono, pero no en qué pestaña. Cierra la pestaña de la web de llamadas y la música seguirá.

</details>

<details>
<summary><b>¿Funciona con Spotify?</b></summary>

Puedes elegirlo, pero todavía es experimental. Consulta **Spotify (experimental)** en [En detalle](#en-detalle).

</details>

<details>
<summary><b>Otras limitaciones conocidas</b></summary>

- Solo controla YouTube Music en Google Chrome. El sonido de otros navegadores se trata como el de cualquier otra app.
- Si añades la extensión a varios perfiles de Chrome, solo funciona el primero que se conecta.
- Que la hayas pausado tú o que haya acabado la lista se deduce del estado de la página de YouTube Music. Puede fallar si el sitio cambia. Las pruebas automáticas usan una página simulada, no el sitio real.
- No se puede aplicar la sensibilidad a las demás pestañas de Chrome. Hasta un sonido muy bajo puede pausar la música.
- También se compila para Mac con Intel, pero no se ha probado en ninguno.
- Salvo el coreano, las traducciones de la app no las ha revisado un hablante nativo.

</details>

¿Te pasa otra cosa? Cuéntanoslo en [Issues](https://github.com/Amylo-jh/non-stop-sound/issues). Con decir qué hacías y qué pasó ya ayudas mucho.

## En detalle

Pulsa un tema para abrirlo.

<details>
<summary><b>La ventana de la app</b></summary>

| Pantalla | Qué puedes hacer |
|---|---|
| Reproducción | Ver el estado actual y su motivo, volver a poner la música, elegir qué pasa al acabar la lista, el color de los avisos de la barra de menús, la pausa automática, desactivarla un rato, abrir YouTube Music, elegir la app de música |
| Dispositivos | Elegir en qué dispositivos sigue la música, sonido de prueba |
| Sonido de apps | Ajustar la sensibilidad y oír un ejemplo, ver qué apps suenan ahora, ajustes de cada app (volumen, sensibilidad, duración) |
| Llamadas | Elegir qué apps pausan la música al usar el micrófono, cuándo sigue tras la llamada, cuenta atrás en la barra de menús |
| Estado | Ver qué falla, con botones para arreglarlo. Si algo requiere tu atención, aparece un signo de exclamación en la lista |
| Registro | Ver en directo lo más reciente, abrirlo en otra ventana, exportarlo, guardarlo en un archivo |
| General | Abrir al iniciar sesión, idioma, atajo, actualizaciones, 10 iconos para elegir, versión, guía, salir, repetir la configuración inicial, restablecer los ajustes |

**Acerca de Non-Stop Sound**, abajo a la izquierda, abre la ventana de información. Mientras la ventana está abierta, los menús de la parte superior de la pantalla ofrecen las mismas funciones.

</details>

<details>
<summary><b>El sonido de otras apps y la sensibilidad</b></summary>

La música se pausa cuando el sonido de otra app alcanza el nivel fijado (de -70 a -20 dB, -60 dB por defecto) y dura el tiempo fijado. Puedes elegir 1, 3, 5 o 10 segundos. Por defecto es 1 segundo, y 3 para Windows App. En **Sonido de apps**, **Ajustes de cada app** permite ajustar o ignorar cada app.

- Cuando un sonido supera el nivel, se considera que continúa hasta que baja 12 dB. Así la música no se enciende y se apaga en las partes más suaves de una voz. Nunca se extiende a sonidos por debajo de los -60 dB predeterminados.
- **Oír ejemplo** reproduce en el dispositivo de salida actual un sonido cuyo momento más fuerte coincide con el nivel. Si hay música, se pausa un momento y luego sigue. Se oye distinto según el volumen del Mac.
- Si pones tú la música después de que otra app la pausara, sigue sonando hasta que esa app lleve más de 5 segundos en silencio. No se aplica a las demás pestañas de Chrome.
- De las demás pestañas de Chrome solo se sabe si suenan, así que la sensibilidad no se aplica.
- Sin el permiso de **grabación del audio del sistema** no se puede medir el volumen. La música no se pausa con otras apps y el icono de la barra de menús muestra una advertencia.

</details>

<details>
<summary><b>En las llamadas</b></summary>

La música se pausa cuando una app de llamadas usa el micrófono y sigue en pausa durante toda la llamada, aunque paren otros sonidos. Se elige en la pantalla **Llamadas**.

- **Solo apps de llamadas** (por defecto): se pausa con Zoom, Microsoft Teams, Discord, FaceTime, Slack, Webex, KakaoTalk, LINE, Telegram, WhatsApp, Signal y las apps que añadas. Si usa el micrófono otra app, como una de dictado, la música sigue.
- **Cualquier app**: se pausa con cualquier app que use el micrófono. Puedes excluir apps.
- **Llamadas en Chrome**: solo cuenta como llamada si Chrome usa el micrófono y hay abierta una web de Google Meet, Teams, Zoom o Discord. La extensión solo mira si esa web está abierta y no ejecuta ni lee nada en ella.
- Al terminar, la música puede seguir enseguida, tras unos segundos (3 por defecto) o cuando tú la pongas. Mientras tanto, la barra de menús muestra una cuenta atrás que puedes desactivar.

La app solo mira qué app tiene abierto el micrófono y nunca escucha, así que no necesita permiso para usarlo. Si una app cierra el micrófono al silenciarte, puede parecer que la llamada terminó.

</details>

<details>
<summary><b>Cuándo se queda la música en pausa</b></summary>

Si la música para sin que la app lo haya pedido, se entiende que la has pausado tú y no se reanuda aunque suenen y paren otros sonidos. La barra de menús explica el motivo durante 5 segundos y después queda un icono de pausa.

Para reanudarla, ponla en YouTube Music, pulsa **Reanudar la música** en el menú o en la pantalla de reproducción, o apaga y enciende la pausa automática.

Si pasan unos 4 segundos desde el final de una canción y no empieza otra, se entiende que la lista ha acabado y se hace lo que hayas elegido en **Al terminar la lista**, en la pantalla de reproducción.

- **Empezar de nuevo** (por defecto): empieza por la primera canción o, si no la encuentra, por la última. Si suena otra cosa, espera a que pare. Si no arranca en 10 segundos, o si se acaba nada más empezar tres veces seguidas, avisa de que no ha podido y se queda en pausa.
- **Parar y avisar**: avisa y se queda en pausa, como cuando la pausas tú.

En estos casos no se entiende que la has pausado tú y la música sigue:

- La pausó la app por otro sonido
- Paró mientras cambiaba o cargaba una canción
- Paró en los 3 segundos antes o después de cambiar el dispositivo de salida
- YouTube Music preguntó si sigues escuchando
- Chrome bloqueó la reproducción automática

</details>

<details>
<summary><b>Spotify (experimental)</b></summary>

En la configuración inicial o en la pantalla **Reproducción** puedes elegir la app de Spotify para Mac en lugar de YouTube Music. Así no necesitas Chrome ni la extensión, pero sin ella todas las pestañas de Chrome cuentan como una sola app. macOS pregunta si la app puede controlar Spotify y puede volver a preguntar tras una actualización.

**Solo se ha probado con un Spotify simulado, no con la app real.** Si usas Spotify, pruébala y cuéntame qué tal funciona en [Issues](https://github.com/Amylo-jh/non-stop-sound/issues).

</details>

<details>
<summary><b>Actualizaciones</b></summary>

Se eligen en la pantalla **General**. La app comprueba si hay versiones nuevas una vez al día o a la semana. También lo comprueba al abrir la ventana de información, pero solo muestra el resultado.

- **Avisar si hay versión nueva** (por defecto): avisa una vez en la barra de menús y muestra **Instalar**, **Ver novedades** y **Omitir esta versión** en el menú y en la pantalla General.
- **Instalar automáticamente**: instala y reinicia la app cuando no estás escuchando otra cosa ni tienes abierta su ventana.
- **No buscar**: solo lo comprueba cuando pulsas **Buscar ahora**.

Lo descargado solo se instala tras verificar su firma con una clave pública incluida en la app, y si la versión nueva no arranca se vuelve a la anterior. Los ajustes se conservan. La app también cambia la extensión por la nueva y hace que se recargue.

**macOS retira el permiso de grabación del audio del sistema en cada actualización.** Sin la certificación de Apple ni un certificado de desarrollador, cada versión parece una app distinta. En las [preguntas frecuentes](#preguntas-frecuentes-y-problemas-conocidos) se explica cómo volver a permitirlo.

</details>

<details>
<summary><b>Permisos y privacidad</b></summary>

| Qué | Para qué |
|---|---|
| macOS: grabación del audio del sistema | Mide el volumen de las demás apps. Solo usa el valor máximo y nunca guarda ni envía el sonido |
| macOS: automatización (solo si eliges Spotify) | Reproduce y pausa Spotify y consulta su estado |
| Chrome: acceso a `music.youtube.com`, ejecución de scripts | Reproduce y pausa la pestaña de música y averigua por qué se paró |
| Chrome: acceso a las webs de Google Meet, Teams, Zoom y Discord | Solo mira si hay abierta una web de llamadas. No ejecuta nada en ella |
| Chrome: mensajería nativa | Permite que la extensión hable con la app de este Mac |
| Chrome: almacenamiento, alarmas | Recuerda dentro de Chrome la dirección de la última canción y reintenta cada 30 segundos una conexión perdida |

- Pausar en las llamadas y usar el atajo no requiere más permisos.
- La app y la extensión solo se comunican dentro de este Mac.
- La app se conecta a internet solo para las actualizaciones. Pregunta a GitHub por la última versión y descarga el archivo al instalar. Solo envía el nombre del repositorio y la versión que descarga, nunca tus ajustes, registros ni la versión actual de la app o de macOS. Como en cualquier conexión, GitHub puede ver tu dirección IP. Con **No buscar**, no se conecta por su cuenta.
- De las pestañas que no son de música ni de llamadas solo ve si suenan. No tiene permiso para leer su dirección ni su título.
- El título de la canción actual se muestra en la app, pero no se guarda.
- En los ajustes de la app quedan el nombre y el ID de los dispositivos elegidos, y el nombre y las reglas de las apps que han sonado.

</details>

<details>
<summary><b>Registro</b></summary>

La parte inferior de la pantalla de registro muestra en directo las últimas 300 líneas, y **Ver registro** lo abre entero en otra ventana. Se conserva hasta 1 MB, solo en memoria, y desaparece al salir de la app.

Si activas **Guardar el registro en un archivo**, también se guarda en `NonStopSound.log`, en la carpeta que elijas. Al superar el tamaño fijado (1, 5 o 20 MB) se borran las líneas más antiguas. La carpeta predeterminada es `~/Library/Logs/NonStopSound`.

Registra cuándo empieza y acaba el sonido de cada app, su volumen y duración, por qué se pausó o siguió la música, las órdenes enviadas a la pestaña de música y su resultado, y los cambios de permisos y conexión. No registra títulos de canciones ni datos de las pestañas. Cada app tiene un máximo de 10 líneas por minuto y el resto se resume en un número.

</details>

<details>
<summary><b>Compilar desde el código</b></summary>

Necesitas las herramientas de línea de comandos de Apple (`xcode-select --install`). Si la app está abierta, ciérrala antes.

```bash
./build.sh
```

Si pasa sus propias pruebas, se instala en estos dos sitios y sustituye lo que hubiera.

- `~/Applications/Non-Stop Sound.app`
- `~/Applications/NonStopSound-extension`

Para compilar y ejecutar las pruebas sin instalar, usa `./build.sh --check`.

</details>

## Colabora

La compilación, las pruebas y la estructura del código están en [CONTRIBUTING.md](../CONTRIBUTING.md), y los cambios de cada versión en [CHANGELOG.md](../CHANGELOG.md), ambos en coreano. Esta traducción no la ha revisado un hablante nativo, así que las correcciones son bienvenidas. La [guía de traducción (en inglés)](../translations/GUIDE.md) explica cómo corregir un texto o añadir un idioma, sin saber programar.

[Licencia MIT](../LICENSE), también para los dibujos y los iconos.
