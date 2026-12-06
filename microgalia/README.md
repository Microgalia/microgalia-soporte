# Microgalia Soporte

Cliente de escritorio remoto de **Microgalia**, basado en
[RustDesk](https://github.com/rustdesk/rustdesk) 1.5.3 (© Purslane Tech Pte. Ltd.),
distribuido bajo la licencia **AGPL-3.0** (ver `LICENCE` en la raíz). Este repositorio
contiene el código fuente completo, incluidas nuestras modificaciones.

## Modificaciones respecto a RustDesk
- Nombre de la aplicación, logotipos, iconos y colores corporativos.
- Servidor de conexión propio preconfigurado.
- Desactivada la comprobación de actualizaciones de RustDesk.
- Compilación (GitHub Actions) reducida a Windows, macOS y Android.

Todos los cambios se aplican con los scripts de esta carpeta:

| Script | Función |
|---|---|
| `aplicar_marca.py` | Aplica nombre, servidor, colores y ajustes de compilación |
| `generar_recursos.py` | Genera iconos y logos a partir de `fuente/isotipo.png` (requiere Pillow) |
| `despliegue/instalar_servidor.ps1` | Instalación desatendida en servidores con contraseña fija |

## Compilar una versión
Crear y subir una etiqueta (por ejemplo `1.5.3-1`). El workflow *Flutter Tag Build*
publica los instaladores en la sección **Releases**.

## Actualizar a una versión nueva de RustDesk
1. Descargar el código de la nueva versión.
2. Copiar esta carpeta `microgalia/` dentro.
3. `python microgalia/aplicar_marca.py` y `python microgalia/generar_recursos.py`
   (el primero se detiene y avisa si algún punto ha cambiado en la nueva versión).
4. Revisar, hacer commit y crear la etiqueta.
