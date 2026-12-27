<!--
Esta página existe en cinco idiomas: README.md (coreano), docs/README.en.md, docs/README.ja.md, docs/README.zh-TW.md, docs/README.es.md
Si cambias una, cambia las demás en el mismo commit. Los textos del dibujo están en docs/story/<idioma>.json; ejecuta node docs/story/build.mjs para volver a generarlo.
-->
<p align="center"><a href="../README.md">한국어</a> · <a href="README.en.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-TW.md">繁體中文</a> · <b>Español</b></p>

<p align="center"><img src="../icons/1-cat.png" width="180" alt="Un gato con auriculares, el logotipo de Non-Stop Sound"></p>

<h1 align="center">Non-Stop Sound</h1>

<p align="center"><b>Pones un vídeo y la música se pausa. Acaba el vídeo y la música sigue.</b><br>Una app para la barra de menús del Mac que pausa y reanuda por ti YouTube Music en Chrome</p>

<p align="center"><a href="https://github.com/Amylo-jh/non-stop-sound/releases/latest"><b>Descargar la última versión</b></a><br>macOS 14.4 o posterior · Google Chrome 116 o posterior · Gratis y de código abierto</p>

> **De momento la app solo está en coreano.** En esta guía, cada texto en coreano va acompañado de su significado.

## Instalación rápida

**1. Abre la app**

1. Descarga `NonStopSound-<versión>.zip` de la [última versión](https://github.com/Amylo-jh/non-stop-sound/releases/latest) y ábrelo. No necesitas el archivo `.sig`.
2. Mueve **Non-Stop Sound** a la carpeta **Aplicaciones** y ábrela. No funciona desde ningún otro sitio.
3. La primera vez, macOS la bloquea. Pulsa **Aceptar** (o **Listo**), no el botón que la manda a la papelera.
4. Abre **Ajustes del Sistema > Privacidad y seguridad** y, abajo, pulsa **Abrir igualmente** (o **Abrir de todos modos**). macOS te pedirá la contraseña del Mac.

**2. Conecta Chrome**

1. Escribe `chrome://extensions` en la barra de direcciones de Chrome y activa el **Modo de desarrollador** arriba a la derecha.
2. En la ventana de la app, pulsa **확장 프로그램 폴더 보기** (Mostrar la carpeta de la extensión) y arrastra la carpeta `NonStopSound-extension` a esa página de Chrome. En unos 30 segundos la app mostrará **연결됨** (Conectado).

**3. Empieza**

1. En la ventana de la app, elige el dispositivo con el que escuchas, por ejemplo tus auriculares, y pulsa **시작하기** (Empezar).
2. Cuando macOS lo pida, permite la **grabación del audio del sistema**. Después pulsa **다시 켜기** (Reiniciar la app) en **연결 및 권한** (Conexión y permisos). La app solo mide el volumen de las demás apps y nunca guarda el sonido.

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
| Pausas tú la música | Se queda en pausa hasta que la pongas de nuevo |
| Se acaba la lista de reproducción | Vuelve a empezar. También puede parar y avisarte |
| Escuchas con un dispositivo que no elegiste | Nada |
| Quieres desactivarla un rato | Apágala 30 minutos o 1 hora desde el icono de la barra de menús |

Lo demás, como ignorar una app o decidir a partir de qué volumen reacciona, está en **설정…** (Ajustes), en el icono de la barra de menús.

**¿No funciona?** Abre **연결 및 권한** (Conexión y permisos) en la ventana de la app. Verás qué falla y botones para arreglarlo. Si la música solo no se pausa con otras apps, casi siempre es por el permiso para medir el sonido.

## En detalle

Pulsa un tema para abrirlo.

<details>
<summary><b>La ventana de la app</b></summary>

| Pantalla | Qué puedes hacer |
|---|---|
| 재생 (Reproducción) | Ver el estado actual y su motivo, volver a poner la música, elegir qué pasa al acabar la lista, el color de los avisos de la barra de menús, el cambio automático, desactivarla un rato, abrir YouTube Music |
| 기기 (Dispositivos) | Elegir en qué dispositivos sigue la música, sonido de prueba |
| 앱 소리 (Sonido de las apps) | Ajustar la sensibilidad y oír un ejemplo, ver qué apps suenan ahora, ajustes de cada app (volumen, sensibilidad, duración) |
| 연결 및 권한 (Conexión y permisos) | Ver qué falla, con botones para arreglarlo. Si algo requiere tu atención, aparece un signo de exclamación en la lista |
| 로그 (Registro) | Ver en directo lo más reciente, abrirlo en otra ventana, exportarlo, guardarlo en un archivo |
| 일반 (General) | Abrir al iniciar sesión, actualizaciones, 10 iconos para elegir, versión, guía, salir |

**Non-Stop Sound 정보** (Acerca de Non-Stop Sound), abajo a la izquierda, abre la ventana de información. Mientras la ventana está abierta, los menús de la parte superior de la pantalla ofrecen las mismas funciones.

</details>

<details>
<summary><b>El sonido de otras apps y la sensibilidad</b></summary>

La música se pausa cuando el sonido de otra app alcanza el nivel fijado (de -70 a -20 dB, -60 dB por defecto) y dura el tiempo fijado. Puedes elegir 1, 3, 5 o 10 segundos. Por defecto es 1 segundo, y 3 para Windows App. En **앱 소리** (Sonido de las apps), **앱별 세부 설정** (Ajustes de cada app) permite ajustar o ignorar cada app.

- Cuando un sonido supera el nivel, se considera que continúa hasta que baja 12 dB. Así la música no se enciende y se apaga en las partes más suaves de una voz. Nunca se extiende a sonidos por debajo de los -60 dB predeterminados.
- **예시 듣기** (Oír un ejemplo) reproduce en el dispositivo de salida actual un sonido cuyo momento más fuerte coincide con el nivel. Si hay música, se pausa un momento y luego sigue. Se oye distinto según el volumen del Mac.
- Si pones tú la música después de que otra app la pausara, sigue sonando hasta que esa app lleve más de 5 segundos en silencio. No se aplica a las demás pestañas de Chrome.
- De las demás pestañas de Chrome solo se sabe si suenan, así que la sensibilidad no se aplica.
- Sin el permiso de **grabación del audio del sistema** no se puede medir el volumen. La música no se pausa con otras apps y el icono de la barra de menús muestra una advertencia.

</details>

<details>
<summary><b>Cuándo se queda la música en pausa</b></summary>

Si la música para sin que la app lo haya pedido, se entiende que la has pausado tú y no se reanuda aunque suenen y paren otros sonidos. La barra de menús explica el motivo durante 5 segundos y después queda un icono de pausa.

Para reanudarla, ponla en YouTube Music, pulsa **음악 다시 재생** (Volver a poner la música) en el menú o en la pantalla de reproducción, o apaga y enciende el cambio automático.

Si pasan unos 4 segundos desde el final de una canción y no empieza otra, se entiende que la lista ha acabado y se hace lo que hayas elegido en **플레이리스트가 끝나면** (Al acabar la lista), en la pantalla de reproducción.

- **처음부터 다시 재생** (Volver a empezar, por defecto): empieza por la primera canción o, si no la encuentra, por la última. Si suena otra cosa, espera a que pare. Si no arranca en 10 segundos, o si se acaba nada más empezar tres veces seguidas, avisa de que no ha podido y se queda en pausa.
- **멈추고 알려 주기** (Parar y avisar): avisa y se queda en pausa, como cuando la pausas tú.

En estos casos no se entiende que la has pausado tú y la música sigue:

- La pausó la app por otro sonido
- Paró mientras cambiaba o cargaba una canción
- Paró en los 3 segundos antes o después de cambiar el dispositivo de salida
- YouTube Music preguntó si sigues escuchando
- Chrome bloqueó la reproducción automática

</details>

<details>
<summary><b>Actualizaciones</b></summary>

Se eligen en la pantalla **일반** (General). La app comprueba si hay versiones nuevas una vez al día o a la semana.

- **새 버전이 있으면 알림** (Avisar si hay una versión nueva, por defecto): avisa una vez en la barra de menús y muestra **설치** (Instalar), **변경 내용 보기** (Ver los cambios) y **이 버전 건너뛰기** (Omitir esta versión) en el menú y en la pantalla General.
- **자동으로 설치** (Instalar automáticamente): instala y reinicia la app cuando no estás escuchando otra cosa ni tienes abierta su ventana.
- **확인하지 않음** (No comprobar): solo lo comprueba cuando pulsas **지금 확인** (Comprobar ahora).

Lo descargado solo se instala tras verificar su firma con una clave pública incluida en la app, y si la versión nueva no arranca se vuelve a la anterior. Los ajustes se conservan. La app también cambia la extensión por la nueva y hace que se recargue.

**macOS retira el permiso de grabación del audio del sistema en cada actualización.** Sin la certificación de Apple ni un certificado de desarrollador, cada versión parece una app distinta. Hasta que lo permitas de nuevo, la música no se pausará con otras apps. Ve a **Ajustes del Sistema > Privacidad y seguridad > Grabación de pantalla y del audio del sistema** y activa Non-Stop Sound en la lista **Solo grabación del audio del sistema**. Si ya está activada, desactívala y actívala. Después pulsa **다시 켜기** (Reiniciar la app) en la app.

</details>

<details>
<summary><b>Permisos y privacidad</b></summary>

| Qué | Para qué |
|---|---|
| macOS: grabación del audio del sistema | Mide el volumen de las demás apps. Solo usa el valor máximo y nunca guarda ni envía el sonido |
| Chrome: acceso a `music.youtube.com`, ejecución de scripts | Reproduce y pausa la pestaña de música y averigua por qué se paró |
| Chrome: mensajería nativa | Permite que la extensión hable con la app de este Mac |
| Chrome: almacenamiento, alarmas | Recuerda dentro de Chrome la dirección de la última canción y reintenta cada 30 segundos una conexión perdida |

- La app y la extensión solo se comunican dentro de este Mac.
- La app se conecta a internet solo para las actualizaciones. Pregunta a GitHub por la última versión y descarga el archivo al instalar. Solo envía el nombre del repositorio y la versión que descarga, nunca tus ajustes, registros ni la versión actual de la app o de macOS. Como en cualquier conexión, GitHub puede ver tu dirección IP. Con **확인하지 않음** (No comprobar), no se conecta por su cuenta.
- De las demás pestañas solo ve si suenan. No tiene permiso para leer sus direcciones ni sus títulos.
- El título de la canción actual se muestra en la app, pero no se guarda.
- En los ajustes de la app quedan el nombre y el ID de los dispositivos elegidos, y el nombre y las reglas de las apps que han sonado.

</details>

<details>
<summary><b>Registro</b></summary>

La parte inferior de la pantalla de registro muestra en directo las últimas 300 líneas, y **로그 보기** (Ver el registro) lo abre entero en otra ventana. Se conserva hasta 1 MB, solo en memoria, y desaparece al salir de la app.

Si activas **로그를 파일로 저장** (Guardar el registro en un archivo), también se guarda en `NonStopSound.log`, en la carpeta que elijas. Al superar el tamaño fijado (1, 5 o 20 MB) se borran las líneas más antiguas. La carpeta predeterminada es `~/Library/Logs/NonStopSound`.

Registra cuándo empieza y acaba el sonido de cada app, su volumen y duración, por qué se pausó o siguió la música, las órdenes enviadas a la pestaña de música y su resultado, y los cambios de permisos y conexión. No registra títulos de canciones ni datos de las pestañas. Cada app tiene un máximo de 10 líneas por minuto y el resto se resume en un número.

</details>

<details>
<summary><b>Limitaciones conocidas</b></summary>

- Solo controla YouTube Music en Google Chrome. El sonido de otros navegadores se trata como el de cualquier app.
- Si añades la extensión a varios perfiles de Chrome, solo funciona el primero que se conecta.
- Que la hayas pausado tú o que haya acabado la lista se deduce del estado de la página de YouTube Music. Puede fallar si el sitio cambia. Las pruebas automáticas usan una página simulada, no el sitio real.
- No se puede aplicar la sensibilidad a las demás pestañas de Chrome. Hasta un sonido muy bajo puede pausar la música.
- También se compila para Mac con Intel, pero no se ha probado en ninguno.
- Las pantallas y el registro solo están en coreano.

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

La compilación, las pruebas y la estructura del código están en [CONTRIBUTING.md](../CONTRIBUTING.md), y los cambios de cada versión en [CHANGELOG.md](../CHANGELOG.md), ambos en coreano. Esta traducción no la ha revisado un hablante nativo, así que las correcciones son bienvenidas.

[Licencia MIT](../LICENSE), también para los dibujos y los iconos.
