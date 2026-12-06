# Mejoras previstas para la revisión 2 (1.5.3-2)

Anotadas el 06/12/2026. Implementarlas en `aplicar_marca.py` (no a mano), comprobar
que una segunda ejecución no cambia nada y crear la etiqueta `1.5.3-2`.

## 1. Rendimiento por defecto (prioridad alta)
Objetivo: que la sesión de escritorio vaya fluida y deje ancho de banda a las
transferencias de archivos grandes (2 GB habituales, VHDX de hasta 200 GB puntuales).

Valores por defecto (vía `DEFAULT_DISPLAY_SETTINGS` / `DEFAULT_SETTINGS` en
`libs/hbb_common/src/config.rs`; **verificar los nombres exactos de las claves en el
código de la versión** antes de aplicarlos):
- [ ] Códec: preferir hardware (H.264/H.265) cuando el equipo lo admita.
- [ ] Calidad de imagen: "Optimizar tiempo de reacción".
- [ ] FPS: 30 (subible a 60 por el técnico).
- [ ] Quitar el fondo de escritorio durante las sesiones entrantes.

## 2. Nombre con espacio en accesos directos
- [ ] Accesos directos y menú Inicio como "Microgalia Soporte" en vez de
  "MicrogaliaSoporte" (el nombre interno sigue sin espacio). Tocar los `.lnk` de
  instalación **y** de desinstalación/actualización en `src/platform/windows.rs` a la vez.

## 3. Textos propios (opcional, a decidir por Microgalia)
- [ ] Frase de la pantalla de soporte atendido, p. ej. "Comunica este ID y esta
  contraseña a tu técnico de Microgalia".

## 4. Revisión con capturas reales de la 1.5.3-1
- [ ] Comparar las capturas reales con las maquetas (`maqueta/renders`) y corregir
  lo que difiera.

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
