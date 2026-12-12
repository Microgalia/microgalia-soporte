# Mejoras previstas para la revisión 2 (1.5.3-2)

Anotadas el 06/12/2026. Implementarlas en `aplicar_marca.py` (no a mano), comprobar
que una segunda ejecución no cambia nada y crear la etiqueta `1.5.3-2`.

## 1. Rendimiento por defecto (prioridad alta)
Objetivo: que la sesión de escritorio vaya fluida y deje ancho de banda a las
transferencias de archivos grandes (2 GB habituales, VHDX de hasta 200 GB puntuales).

Valores por defecto (vía `DEFAULT_DISPLAY_SETTINGS` / `DEFAULT_SETTINGS` en
`libs/hbb_common/src/config.rs`; **verificar los nombres exactos de las claves en el
código de la versión** antes de aplicarlos):
- [x] Códec: hardware (H.264/H.265) — ya es el valor de fábrica (`enable-hwcodec`, códec `auto`).
- [x] Calidad de imagen: "Optimizar tiempo de reacción" (`image_quality=low`) — aplicado en 1.5.3-2.
- [x] FPS: 30 — ya es el valor de fábrica.
- [x] Quitar el fondo de escritorio (`allow-remove-wallpaper=Y`) — aplicado en 1.5.3-2.

## 2. Nombre con espacio en accesos directos (aplazado: +15 sitios en instalar/actualizar/desinstalar y MSI)
- [ ] Accesos directos y menú Inicio como "Microgalia Soporte" en vez de
  "MicrogaliaSoporte" (el nombre interno sigue sin espacio). Tocar los `.lnk` de
  instalación **y** de desinstalación/actualización en `src/platform/windows.rs` a la vez.

## 3. Textos propios (opcional, a decidir por Microgalia)
- [ ] Frase de la pantalla de soporte atendido, p. ej. "Comunica este ID y esta
  contraseña a tu técnico de Microgalia".

## 4. Revisión con capturas reales de la 1.5.3-1
- [ ] Comparar las capturas reales con las maquetas (`maqueta/renders`) y corregir
  lo que difiera.

## Corregido en 1.5.3-2
- La 1.5.3-1 falló: al crear el repo desde Windows se perdieron los bits de ejecución
  (30 scripts) y no se subieron 121 archivos que `.gitignore` excluye pero RustDesk
  fuerza (iconos, svg, `libs/portable/src/res/label.png`) ni nuestros `flutter/assets/logo*.png`.
  Se añadieron con `git add -f` y excepciones en `.gitignore`.

## Aplicado en 1.5.3-3 (07/12/2026)
- Soporte atendido (`-qs-`): ventana sencilla "solo entrante" (HARD_SETTINGS conn-type=incoming).
- Servidor, clave y API como ajustes por defecto: desaparece "configure su propio servidor".
- Libreta compartida: api-server `https://microgalia.microgaliaconecta.es:21114` y
  `allow-https-21114=Y` (si no, el cliente quita el puerto e iría al 443 de Wing FTP).
- Fabricante del MSI: Microgalia.
- Tema: se mantiene el de Windows (decisión de Microgalia).

## 5. Más adelante
- [ ] Firma de código: certificado de Windows y cuenta de Apple Developer cuando se
  compren (los workflows ya tienen los pasos; solo faltan los secretos).
- [ ] Doble factor (2FA) en los servidores más críticos (se activa por equipo).

## Descartado
- Lista blanca de IPs en los servidores: los técnicos se conectan desde ubicaciones
  variables.

## Ya aplicado en el servidor (DC01), no en el cliente
- 06/12/2026 – Límites del relay hbbr: 800 Mb/s por sesión, sin recorte a los 30 min
  (LIMIT_SPEED = 800), 900 Mb/s en total. Al migrar a 10 Gb: 3000 / 3000 / 8000
  (variables en `wrappers\RustDeskWrapper.cs`, recompilar y reiniciar solo hbbr).

## Revision 4 (1.5.3-4)
- Tres programas: Soporte rapido (`-rapido`, sin instalar, sin boton Instalar ni ajustes),
  Equipo (instalado, ventana de solo ID y contrasena) y Tecnico (app completa).
- Equipo y Tecnico se generan por cliente con `microgalia/despliegue/generar_instalador.ps1`:
  contrasena de acceso y contrasena de configuracion incluidas y cifradas al final del
  ejecutable (codigo en `microgalia/codigo/microgalia.rs`). Se instalan solos como servicio.
- Configuracion protegida con contrasena al abrir Ajustes (estilo Supremo), minimo 8 caracteres.

## Revision 5 (1.5.3-5)
- Directorio como arbol de carpetas Cliente -> Sede -> Equipos (etiquetas "Cliente/Sede"),
  con buscador, recuentos, doble clic para conectar, "Añadir equipo aqui" y
  arrastrar y soltar equipos entre carpetas (mueve: quita la de origen).
- Selector de carpeta con buscador al dar de alta un equipo y en "Cambiar carpeta".
- Renombrar/eliminar carpeta actualiza tambien los equipos (el servidor no lo hace).
- Textos del menu: "tag" -> "carpeta"; "Sin itiquetar" -> "Sin cliente".
- Columna izquierda: logo vertical centrado, textos/ID/contrasena mas grandes,
  boton grande "Configuracion" abajo (tecnico y equipo; no en soporte rapido).
- Contrasena de un solo uso: minimo 8 caracteres en todas las versiones.

## Revision 6 (1.5.3-6)
- Soporte rapido: pantalla estrecha propia (franja cian, "SOPORTE PUNTUAL", ID y contrasena)
  con boton "Instalar acceso desatendido" (instala como Equipo sin contrasenas, conserva el ID).
- Equipo: pantalla ancha propia (cabecera azul marino, "ACCESO DESATENDIDO ACTIVO",
  Configuracion arriba a la derecha, aviso "Configuracion sin proteger").
- La plantilla MicrogaliaSoporte-base-*.exe avisa si se ejecuta directamente.
- Tecnico: columna azul marino con insignia TECNICO y usuario del Directorio; boton "Archivos".
- Seguridad estilo Supremo: contrasena permanente, fuerza de la temporal (8/10), solicitar
  autorizacion, proteger la configuracion, boton Guardar.
- Desbloqueo "Requiere la contrasena de acceso"; se vuelve a bloquear al cerrar Ajustes y a
  los 5 minutos sin uso.
- Boton "Guardar en el Directorio" en la sesion remota y aviso al cerrar una sesion con un
  equipo que no esta guardado (el dialogo se abre en la ventana principal).
- Iconos de Windows: isotipo en circulo blanco con borde azul marino.

## Revision 7 (1.5.3-7)
- Directorio: recuadro de inicio de sesion propio (Nombre del tecnico, Contrasena, Entrar) con mensajes en espanol.
- Columna del tecnico: nombre visible del usuario del panel (p. ej. "Kike · Microgalia") y enlace "Cerrar sesion".
- Sin lapiz junto a la contrasena de un solo uso (kMgMostrarLapiz = false).
- Version visible "Microgalia Soporte 1.5.3-7" bajo Configuracion, en las pantallas del Soporte rapido y del Equipo, y en Acerca de (kMgVersion en microgalia_comun.dart: subirla en cada compilacion).
- Al arrancar o iniciar sesion se abre siempre la libreta compartida "Clientes Microgalia".

## Revision 8 (1.5.3-8)
- Version a la derecha, a la altura del estado "Listo" (tecnico, soporte rapido y equipo).
- Equipo: sin el aviso "Configuracion sin proteger".
- Instalacion sin ventana intermedia: se cierra el Soporte rapido y se abre la aplicacion instalada (solo sale mensaje si hay errores).
- Cerrar sesion del Directorio solo desde Configuracion > Cuenta (quitado de la columna).
- Si el servicio se detuvo desde la bandeja, se vuelve a arrancar al abrir la aplicacion.
- Nombre que ve el cliente: "Kike · Microgalia" (usuario + " · Microgalia"; el servidor no envia el nombre visible).
- Servicio siempre activo: el icono de la bandeja ofrece "Reiniciar servicio" (no "Detener"); si el servicio se detiene, se vuelve a arrancar a los 10 s (vigilancia desde la bandeja + recuperacion de Windows). Sin boton "Detener" en Configuracion.
- Desinstalar desde Windows pide la contrasena del tecnico (contrasena de configuracion); 3 intentos. Sin contrasena configurada no pide nada.
- Sin acceso directo en "Inicio" de Windows (se borra el de versiones anteriores): el servicio abre el icono de la bandeja al iniciar sesion.
- Configuracion: menu seleccionado en azul claro y boton sol/luna en la cabecera para cambiar tema claro/oscuro.
- Contrasena permanente gestionada desde el panel (pagina "Contrasenas de equipos", servicio LibretaClaves en la VM,
  fuente en VM_libreta/claves). El equipo consulta cada minuto (proceso --server, solo modo Equipo); peticion firmada
  con la clave Ed25519 del equipo (TOFU), respuesta firmada por el panel (CLAVE_PANEL en microgalia.rs) y contrasena
  cifrada con crypto_box_seal. El equipo envia una huella sha256(h1||"microgalia-huella") para que el panel sepa si
  coincide; reconoce las contrasenas de los instaladores generados (conocidas.json). Al instalar con cliente se guarda
  microgalia_cliente.txt para que el panel muestre el nombre.
- Panel unificado: seccion "Equipos de clientes" dentro del panel (iframe de claves.html desde el menu lateral) con
  contrasena de acceso y de configuracion (crear/guardar/cambiar, ver/copiar), bloquear acceso y DESINSTALAR remoto
  (orden firmada mgrsp2; el --server lanza un cmd con los comandos de desinstalacion como SYSTEM). Protocolo mgreq2.

## Revision 9 (1.5.3-9)
- Bandeja de Windows: icono = res/tray-icon.ico (circulo blanco). Antes cogia flutter/assets/icon.png (logo azul sin fondo, se veia negro).
- Doble clic en la bandeja / abrir la app: el runner buscaba la ventana por el nombre interno "MicrogaliaSoporte" pero se titula "Microgalia Soporte" y abria otra copia cada vez. Ahora, en la app instalada (Program Files), busca tambien por el titulo visible.
- Soporte rapido: una desinstalacion deja "stop-service=Y" en la configuracion del usuario y el rapido salia con "El servicio no se esta ejecutando". mgArrancarServicioSiParado tambien actua sin instalar.
- Desinstalar (Windows, --uninstall y orden del panel): borra %APPDATA%\MicrogaliaSoporte de todos los usuarios y del perfil del servicio (ID, claves, contrasenas, registros). Al reinstalar no quedan contrasenas antiguas. El equipo genera claves nuevas: en el panel saldra el aviso de reinstalado (Olvidar y vuelve a aparecer).

## Revision 10 (1.5.3-10)
- Tecnico con sesion iniciada en el panel: ya no falla con "Failed to secure tcp" (el hbbs OSS no hace intercambio de claves; no se envia el token al hbbs).
- La conexion directa espera como mucho 4 s antes de pasar al relay (antes 18 s la primera vez).
- Sin ventana de conexiones en el equipo del cliente (estilo Supremo); solo aparece si se abre el chat.
- Minimizar la ventana principal (Tecnico/Equipo instalado) la oculta en la bandeja junto al reloj.
- Bandeja: un clic abre la aplicacion al momento (se vacia la cola de eventos; antes los de mover el raton retrasaban o perdian el clic).
- Dialogo de desinstalacion: pide "la contrasena de configuracion".
- Instalar el acceso desatendido desde el rapido durante una sesion: el Tecnico ve "Instalando el acceso desatendido..." y reconecta solo (antes "Cerrado manualmente por el par", sin reintento).
- Al pasar a desatendido desde el rapido, la contrasena temporal queda como permanente: el tecnico sigue entrando sin el cliente. Se cambia desde el panel.

## Revision 11 (1.5.3-11)
- Al volver a la pestana Inicio se cierra la de Configuracion (la proxima vez vuelve a pedir la contrasena).
- Equipo: el servicio ya no se queda sin contactar el panel si arranca antes de escribirse el archivo de modo (pasaba siempre al instalar). Por eso ningun Equipo real aparecia en el panel y la desinstalacion esperaba 20 s.
- Desinstalar: la confirmacion del panel se espera como mucho 10 s (sondeo cada 0,5 s).

## Revision 12 (1.5.3-12)
- Los Tecnicos instalados tambien se registran en el panel (modo "tecnico", sin contrasenas gestionadas) y avisan al desinstalar.
- Panel > Equipos: los desinstalados (desde Windows o desde el panel) se borran solos de la lista; grupos Clientes / Tecnicos segun el modo.
- Tras avisar de la desinstalacion el servicio no consulta el panel en 2 minutos; si la desinstalacion se cancela, vuelve a aparecer.

## Revision 13 (1.5.3-13)
- Configuracion: botones "Salir" (no guarda nada) y "Guardar" al pie de la columna izquierda; los dos vuelven a Inicio y cierran la pestana.
- Sesion remota: boton "Instalar acceso desatendido" en la barra del Tecnico cuando el equipo remoto es un Soporte rapido (Windows sin instalar). Manda una orden (mensaje de chat especial que no se muestra); el rapido instala con su contrasena temporal y el Tecnico reconecta solo. Durante la sesion la ventana del rapido queda oscurecida y no se podia pulsar su boton.
- Instalar desatendido conserva el ID aunque Windows eleve con otra cuenta de administrador: el proceso elevado recibe la ruta de la configuracion del usuario del rapido y la usa para la instalacion.
- Soporte rapido: al entrar el tecnico se piden los permisos elevados (servicio portable, como "Solicitar elevacion"); el cliente acepta una vez y quedan puestos mientras el rapido este abierto. El tecnico ve y acepta los avisos de Windows.
- Soporte rapido: RustDesk cambia la contrasena temporal al entrar el tecnico; se recuerda la usada, que es la que queda como permanente al instalar el desatendido (la sesion del tecnico vuelve a entrar sola).
- Si el cliente cierra el Soporte rapido, el Tecnico ve "El cliente ha cerrado el Soporte rapido." y no reintenta (antes reintentaba sin fin).
- Soporte rapido: se quita el boton "Instalar acceso desatendido"; lo instala el tecnico desde la barra de la sesion.
- Conexiones: por defecto en "Escala adaptativa" (antes "Original").
- Barra de la sesion remota al estilo Supremo: blanca, iconos con texto, siempre fija (sin chincheta). Botones: Gestor de archivos, Chat (directo), Control, Pantalla completa, Monitores, Visualizacion, Teclado, Directorio, Desatendido, Desconectar (rojo). Quitados: chincheta, llamada de voz, grabacion y acciones de movil.
- La ventana principal ya no muestra pestanas (Inicio / Configuracion): solo el logo y los botones de ventana. Se entra a Configuracion con el icono de menu y se sale con Guardar. Las ventanas de conexion remota conservan sus pestanas.
- Configuracion: nada se da por bueno hasta pulsar Guardar. Al entrar se copia la configuracion; si se sale sin guardar (cierre, fallo, 5 min sin uso) se vuelve a ella, tambien al arrancar. Las contrasenas solo se aplican con Guardar (se quita el Guardar propio de la seccion). Idioma y tema se aplican al momento.
- Contrasenas al panel: al Guardar, la interfaz las cifra para la clave de caja del panel (main_microgalia_informar) y el servicio las manda en la consulta (formato mgreq3, firmado). El servidor solo las guarda si coinciden con la huella. Tecnicos: se ven en el panel (solo ver/copiar). Equipos: el cambio local deja de salir como "Cambiada en el equipo".
- Servidor (ya subido): LibretaClaves con clave_caja.bin (copia en secretos/panel_clave_caja.bin), acepta mgreq2 y mgreq3.
- Panel > Equipos (solo servidor, ya subido): columna "Cliente / Tecnico" con el usuario del panel en los tecnicos, sin el contador en los grupos y la pagina sin cache del navegador.

## Revision 14 (1.5.3-14)
- La bandeja heredaba del instalador la variable MICROGALIA_EXE. Al pulsar el icono, la ventana que abria creia ser el instalador y reinstalaba encima de si misma: el borrado de la carpeta se llevaba data\ (app.so) y la ventana ya no abria (procesos repetidos en el Administrador de tareas). Ahora gestionar() lee la variable una vez y la quita, y el ejecutable instalado (Archivos de programa) nunca se instala encima de si mismo. Afectaba al Tecnico y a los Equipos generados.
- install_me usa los comandos de desinstalar (get_uninstall(false, false)) y desde la v9 incluian el borrado de datos de todos los usuarios. Al pulsar "Desatendido" se borraba la configuracion del rapido antes de --import-config: el ID se conservaba (se genera igual) pero la sal de la contrasena no, y el tecnico tenia que volver a escribirla. Reinstalar el Tecnico tambien empezaba de cero. Ahora el borrado (microgalia_borrar_datos) solo va en la desinstalacion de verdad (kill_self).
- Ventana del Tecnico de al menos 1000x720 (cabia mal el inicio de sesion del Directorio).
- Columna izquierda de Configuracion de 240 (Guardar salia en dos lineas).
- Barra de la sesion blanca tambien con el tema oscuro: el MenuBar de cada boton pintaba el fondo del tema.
- CI (no es de esta revision, ya subido): sustituto de unzip para flutter-action en Windows (las imagenes nuevas ya no lo traen).

## Revision 15 (1.5.3-15)
- Desatendido con "Contrasena incorrecta" al reconectar: la v13 anotaba la temporal tras cualquier entrada autorizada. Las ventanas de Chat o Gestor de archivos entran por la sesion ya abierta (sin la temporal) y en ese momento la temporal ya era la nueva, asi que el Equipo quedaba con una contrasena que el Tecnico no tenia. Ahora se anota en validate_password, solo cuando se entra con la temporal (temporal_aceptada); recordar_temporal queda vacio.
- Boton Ctrl+Alt+Supr en la barra de la sesion (equipos Windows con permiso de teclado), para iniciar sesion en Windows / Windows Server. Antes solo estaba en Control y solo si el equipo tenia el servicio instalado.
- Equipo: botones Guardar y Salir en la configuracion, como en el Tecnico (desde la v13 la seccion Seguridad no tiene Guardar propio y el Equipo no podia guardar las contrasenas). Al salir o guardar se cierra la pestana de configuracion para que se deshaga lo no guardado.
- microgalia/despliegue/tecnico_sin_claves.ps1: genera el Tecnico sin contrasenas (bloque MGCFGv01 como generar_instalador.ps1).
