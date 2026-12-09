//! Microgalia Soporte: instaladores personalizados por cliente (estilo Supremo).
//!
//! `microgalia/generar_instalador.ps1` copia el ejecutable base y le anade al final un
//! bloque cifrado con: modo ("equipo" o "tecnico"), contrasena permanente, contrasena de
//! configuracion y nombre del cliente. El lanzador (libs/portable) pasa la ruta del
//! ejecutable original en la variable MICROGALIA_EXE; aqui se lee ese bloque y, si existe,
//! se instala la aplicacion como servicio y se aplican los datos sin preguntar nada.
//!
//! Formato del bloque (al final del archivo):
//!   [16 bytes nonce][json cifrado][u32 LE longitud de nonce+json][8 bytes "MGCFGv01"]
//! Cifrado: XOR con SHA256(SECRETO || nonce || contador u32 LE), bloques de 32 bytes.
//! Es una ofuscacion: el programa necesita poder leerlo. Por eso el ejecutable generado
//! no se envia al cliente; lo ejecuta el tecnico y despues se borra.

use hbb_common::log;
use sha2::{Digest, Sha256};
use std::io::{Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::process::Command;

const MAGIC: &[u8; 8] = b"MGCFGv01";
const SECRETO: &[u8] = b"Microgalia-Soporte/instalador/2026";
pub const ARG_INSTALAR: &str = "--microgalia-instalar";
/// Boton "Instalar acceso desatendido" del Soporte rapido (v6).
pub const ARG_DESATENDIDO: &str = "--microgalia-desatendido";
const ARCHIVO_MODO: &str = "microgalia_modo.txt";

#[derive(serde_derive::Deserialize, Default, Clone, Debug)]
pub struct Datos {
    #[serde(default)]
    pub modo: String,
    #[serde(default)]
    pub password: String,
    #[serde(default)]
    pub clave_config: String,
    #[serde(default)]
    pub cliente: String,
}

fn xor_flujo(nonce: &[u8], datos: &mut [u8]) {
    for (i, trozo) in datos.chunks_mut(32).enumerate() {
        let mut h = Sha256::new();
        h.update(SECRETO);
        h.update(nonce);
        h.update((i as u32).to_le_bytes());
        let k = h.finalize();
        for (b, kb) in trozo.iter_mut().zip(k.iter()) {
            *b ^= kb;
        }
    }
}

pub fn leer(ruta: &Path) -> Option<Datos> {
    let mut f = std::fs::File::open(ruta).ok()?;
    let total = f.metadata().ok()?.len();
    if total < 12 {
        return None;
    }
    f.seek(SeekFrom::End(-12)).ok()?;
    let mut cola = [0u8; 12];
    f.read_exact(&mut cola).ok()?;
    if &cola[4..] != MAGIC {
        return None;
    }
    let n = u32::from_le_bytes([cola[0], cola[1], cola[2], cola[3]]) as u64;
    if n < 17 || n > 65536 || n + 12 > total {
        return None;
    }
    f.seek(SeekFrom::End(-((12 + n) as i64))).ok()?;
    let mut buf = vec![0u8; n as usize];
    f.read_exact(&mut buf).ok()?;
    let (nonce, cifrado) = buf.split_at_mut(16);
    xor_flujo(nonce, cifrado);
    serde_json::from_slice::<Datos>(cifrado).ok()
}

/// Modo con el que se instalo esta copia ("equipo", "tecnico" o vacio).
/// Se guarda junto al ejecutable instalado (Archivos de programa: solo administradores).
pub fn modo_instalado() -> String {
    if !crate::platform::is_installed() {
        return String::new();
    }
    let (_, ruta, _, _) = crate::platform::windows::get_install_info();
    std::fs::read_to_string(Path::new(&ruta).join(ARCHIVO_MODO))
        .map(|s| s.trim().to_lowercase())
        .unwrap_or_default()
}

/// Llamado al principio de core_main. Devuelve true si se ha encargado de la ejecucion
/// (el proceso debe terminar).
pub fn gestionar(args: &[String]) -> bool {
    // v6: el cliente pulsa "Instalar acceso desatendido" en el Soporte rapido.
    // Se instala como Equipo sin contrasenas: las pone el tecnico desde Configuracion.
    if args.len() == 1 && args[0] == ARG_DESATENDIDO {
        if crate::platform::is_elevated(None).unwrap_or(false) {
            instalar(&Datos {
                modo: "equipo".to_owned(),
                ..Default::default()
            });
        } else {
            let yo = std::env::current_exe().unwrap_or_default();
            match crate::platform::windows::run_uac(&yo.to_string_lossy(), ARG_DESATENDIDO) {
                Ok(true) => {}
                _ => mensaje(
                    "Para instalar el acceso desatendido hay que aceptar el aviso de permisos de administrador.",
                    true,
                ),
            }
        }
        return true;
    }
    // 2.a fase: proceso elevado que hemos lanzado nosotros.
    if args.len() == 2 && args[0] == ARG_INSTALAR {
        match leer(Path::new(&args[1])) {
            Some(d) if es_modo_instalable(&d) => instalar(&d),
            _ => mensaje("El instalador no contiene una configuracion valida.", true),
        }
        return true;
    }
    if !args.is_empty() {
        return false;
    }
    let Ok(origen) = std::env::var("MICROGALIA_EXE") else {
        return false;
    };
    let Some(d) = leer(Path::new(&origen)) else {
        // v6: la plantilla del generador no se ejecuta directamente.
        let nombre = Path::new(&origen)
            .file_name()
            .map(|n| n.to_string_lossy().to_lowercase())
            .unwrap_or_default();
        if nombre.contains("-base-") {
            mensaje(
                "Este archivo es la plantilla del generador de instaladores.\n\n\
                 Use 'Generar instalador de EQUIPO.cmd' o 'Generar instalador de TECNICO.cmd' \
                 para crear el instalador.",
                true,
            );
            return true;
        }
        return false;
    };
    if !es_modo_instalable(&d) {
        return false;
    }
    if crate::platform::is_elevated(None).unwrap_or(false) {
        instalar(&d);
    } else {
        let yo = std::env::current_exe().unwrap_or_default();
        let arg = format!("{} \"{}\"", ARG_INSTALAR, origen);
        match crate::platform::windows::run_uac(&yo.to_string_lossy(), &arg) {
            Ok(true) => {}
            _ => mensaje(
                "Para instalar Microgalia Soporte hay que aceptar el aviso de permisos de administrador.",
                true,
            ),
        }
    }
    true
}

fn es_modo_instalable(d: &Datos) -> bool {
    d.modo == "equipo" || d.modo == "tecnico"
}

fn ejecutar(exe: &Path, args: &[&str]) -> String {
    use std::os::windows::process::CommandExt;
    match Command::new(exe)
        .args(args)
        .creation_flags(winapi::um::winbase::CREATE_NO_WINDOW)
        .output()
    {
        Ok(o) => String::from_utf8_lossy(&o.stdout).trim().to_owned(),
        Err(e) => {
            log::error!("microgalia: no se pudo ejecutar {:?}: {}", exe, e);
            String::new()
        }
    }
}

/// Repite una orden hasta que su salida cumpla la condicion (el servicio tarda unos
/// segundos en abrir su canal IPC despues de instalarse).
fn reintentar(exe: &Path, args: &[&str], ok: impl Fn(&str) -> bool) -> Option<String> {
    for _ in 0..40 {
        let out = ejecutar(exe, args);
        if ok(&out) {
            return Some(out);
        }
        std::thread::sleep(std::time::Duration::from_secs(3));
    }
    None
}

fn instalar(d: &Datos) {
    log::info!("microgalia: instalando en modo {} (cliente {})", d.modo, d.cliente);
    let opciones = crate::platform::windows::get_silent_install_options(None);
    if let Err(e) = crate::platform::install_me(opciones, "".to_owned(), true, false) {
        mensaje(&format!("No se ha podido instalar Microgalia Soporte:\n{e}"), true);
        return;
    }
    let (_, ruta, _, exe) = crate::platform::windows::get_install_info();
    let exe = PathBuf::from(exe);
    if let Err(e) = std::fs::write(Path::new(&ruta).join(ARCHIVO_MODO), &d.modo) {
        log::error!("microgalia: no se pudo guardar el modo: {}", e);
    }
    let mut avisos = Vec::new();
    if !d.password.is_empty() {
        if reintentar(&exe, &["--password", &d.password], |s| s.contains("Done")).is_none() {
            avisos.push("No se pudo fijar la contrasena de acceso.");
        }
    }
    if !d.clave_config.is_empty() {
        if reintentar(&exe, &["--set-unlock-pin", &d.clave_config], |s| s.contains("Done"))
            .is_none()
        {
            avisos.push("No se pudo fijar la contrasena de configuracion.");
        }
    }
    // Se entra con la contrasena de un solo uso o con la permanente.
    ejecutar(&exe, &["--option", "verification-method", "use-both-passwords"]);
    if d.modo == "equipo" {
        // Equipos de clientes: con contrasena, sin ventana de aceptar.
        ejecutar(&exe, &["--option", "approve-mode", "password"]);
    }
    let id = reintentar(&exe, &["--get-id"], |s| {
        !s.is_empty() && s.chars().all(|c| c.is_ascii_digit())
    })
    .unwrap_or_else(|| "(no disponible todavia)".to_owned());
    let id_bonito = agrupar(&id);
    let equipo = std::env::var("COMPUTERNAME").unwrap_or_default();
    let desatendido = d.password.is_empty() && d.clave_config.is_empty() && d.cliente.is_empty();
    let mut texto = if desatendido {
        format!(
            "Acceso desatendido instalado correctamente.\n\nID:  {}\n\n\
             Su t\u{e9}cnico de Microgalia terminar\u{e1} la configuraci\u{f3}n.",
            id_bonito
        )
    } else { format!(
        "Microgalia Soporte instalado correctamente.\n\n\
         Cliente:  {}\nEquipo:  {}\nID:  {}\n\n\
         Anota el ID en la libreta de direcciones.",
        if d.cliente.is_empty() { "-" } else { d.cliente.as_str() },
        equipo,
        id_bonito
    ) };
    if !avisos.is_empty() {
        texto.push_str("\n\nATENCION:\n");
        texto.push_str(&avisos.join("\n"));
    }
    log::info!("microgalia: instalacion terminada, id {}", id);
    mensaje(&texto, !avisos.is_empty());
}

fn agrupar(id: &str) -> String {
    if !id.chars().all(|c| c.is_ascii_digit()) {
        return id.to_owned();
    }
    let v: Vec<char> = id.chars().collect();
    let primero = v.len() % 3;
    let mut s = String::new();
    for (i, c) in v.iter().enumerate() {
        if i > 0 && (i + 3 - primero) % 3 == 0 {
            s.push(' ');
        }
        s.push(*c);
    }
    s
}

fn mensaje(texto: &str, error: bool) {
    use winapi::um::winuser::{MessageBoxW, MB_ICONERROR, MB_ICONINFORMATION, MB_OK, MB_SETFOREGROUND};
    let w = |s: &str| s.encode_utf16().chain(std::iter::once(0)).collect::<Vec<u16>>();
    let t = w(texto);
    let c = w("Microgalia Soporte");
    let icono = if error { MB_ICONERROR } else { MB_ICONINFORMATION };
    unsafe {
        MessageBoxW(
            std::ptr::null_mut(),
            t.as_ptr(),
            c.as_ptr(),
            MB_OK | icono | MB_SETFOREGROUND,
        )
    };
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn agrupa_ids() {
        assert_eq!(agrupar("1742911820"), "1 742 911 820");
        assert_eq!(agrupar("522236316"), "522 236 316");
    }
}
