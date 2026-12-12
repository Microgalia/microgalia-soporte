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

/// v12: los Equipos y los Tecnicos instalados aparecen en el panel y se quitan al desinstalar.
fn registra_en_panel(modo: &str) -> bool {
    modo == "equipo" || modo == "tecnico"
}

/// Llamado al principio de core_main. Devuelve true si se ha encargado de la ejecucion
/// (el proceso debe terminar).
pub fn gestionar(args: &[String]) -> bool {
    // v14: la marca del instalador se lee una sola vez y se quita, para que no la hereden
    // los procesos que lanza (la bandeja la heredaba y al pulsarla se reinstalaba encima).
    let exe_original = std::env::var("MICROGALIA_EXE").ok();
    std::env::remove_var("MICROGALIA_EXE");
    // v6: el cliente pulsa "Instalar acceso desatendido" en el Soporte rapido.
    // Se instala como Equipo sin contrasenas: las pone el tecnico desde Configuracion.
    // v10: el rapido pasa su contrasena temporal, que queda como permanente: el tecnico que
    // ya estaba conectado puede volver a entrar sin el cliente. Se cambia desde el panel.
    // v13: tercer argumento = configuracion del usuario que ejecuta el rapido. Si Windows
    // eleva con otra cuenta de administrador, se copia para conservar el mismo ID (y la
    // misma clave del equipo): el tecnico sigue conectado al mismo equipo.
    if (1..=3).contains(&args.len()) && args[0] == ARG_DESATENDIDO {
        let temporal = args
            .get(1)
            .filter(|c| !c.is_empty() && c.chars().all(|x| x.is_ascii_alphanumeric()))
            .cloned()
            .unwrap_or_default();
        if crate::platform::is_elevated(None).unwrap_or(false) {
            if let Some(origen) = args.get(2) {
                conservar_id(Path::new(origen));
            }
            instalar(&Datos {
                modo: "equipo".to_owned(),
                password: temporal,
                ..Default::default()
            });
        } else {
            let yo = std::env::current_exe().unwrap_or_default();
            let argumentos = format!(
                "{} {} \"{}\"",
                ARG_DESATENDIDO,
                if temporal.is_empty() { "-" } else { &temporal },
                hbb_common::config::Config::file().display()
            );
            match crate::platform::windows::run_uac(&yo.to_string_lossy(), &argumentos) {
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
    let Some(origen) = exe_original else {
        return false;
    };
    // v14: el programa ya instalado nunca se instala encima de si mismo.
    if es_exe_instalado() {
        return false;
    }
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

/// v14: true si este proceso es el ejecutable instalado (Archivos de programa).
fn es_exe_instalado() -> bool {
    let (_, _, _, exe) = crate::platform::windows::get_install_info();
    std::env::current_exe()
        .map(|actual| actual.to_string_lossy().eq_ignore_ascii_case(&exe))
        .unwrap_or(false)
}

/// v13: el proceso elevado puede ser de otra cuenta (administrador distinto del usuario).
/// Se usa la configuracion del usuario del rapido para que la instalacion conserve su ID.
fn conservar_id(origen: &Path) {
    let propio = hbb_common::config::Config::file();
    let es_toml = origen.extension().map_or(false, |e| e.eq_ignore_ascii_case("toml"));
    if !es_toml || !origen.is_file() || origen == propio.as_path() {
        return;
    }
    if let Some(dir) = propio.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    match std::fs::copy(origen, &propio) {
        Ok(_) => log::info!("microgalia: se conserva el ID del usuario del rapido"),
        Err(e) => log::warn!("microgalia: no se pudo copiar la configuracion: {}", e),
    }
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
    if !d.cliente.is_empty() {
        // v8: el equipo informa del nombre del cliente al panel de contrasenas
        let _ = std::fs::write(Path::new(&ruta).join(ARCHIVO_CLIENTE), &d.cliente);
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
    log::info!("microgalia: instalacion terminada, id {}", id);
    if !avisos.is_empty() {
        texto.push_str("\n\nATENCION:\n");
        texto.push_str(&avisos.join("\n"));
        mensaje(&texto, true);
        return;
    }
    // v8: sin ventana intermedia. Se cierra el Soporte rapido (si la instalacion se lanzo
    // desde su boton) y se abre directamente la aplicacion instalada.
    cerrar_otras_instancias(&exe);
    abrir_aplicacion(&exe);
}

/// Cierra las otras copias del ejecutable desde el que se instala (p. ej. la ventana del
/// Soporte rapido), salvo que se llame igual que la aplicacion instalada.
fn cerrar_otras_instancias(instalado: &Path) {
    use std::os::windows::process::CommandExt;
    let Some(nombre) = std::env::current_exe()
        .ok()
        .and_then(|p| p.file_name().map(|n| n.to_string_lossy().to_string()))
    else {
        return;
    };
    let nombre_instalado = instalado
        .file_name()
        .map(|n| n.to_string_lossy().to_string())
        .unwrap_or_default();
    if nombre.eq_ignore_ascii_case(&nombre_instalado) {
        return;
    }
    let _ = Command::new("taskkill")
        .args([
            "/F",
            "/FI",
            &format!("IMAGENAME eq {}", nombre),
            "/FI",
            &format!("PID ne {}", std::process::id()),
        ])
        .creation_flags(winapi::um::winbase::CREATE_NO_WINDOW)
        .output();
}

/// Abre la aplicacion instalada con el usuario normal (a traves del Explorador, para que
/// no herede los permisos de administrador del instalador).
fn abrir_aplicacion(exe: &Path) {
    std::thread::sleep(std::time::Duration::from_secs(2));
    if Command::new("explorer.exe").arg(exe).spawn().is_err() {
        let _ = Command::new(exe).spawn();
    }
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

// ---------------------------------------------------------------------------------------
// v8: servicio siempre activo y desinstalacion protegida con contrasena.
// ---------------------------------------------------------------------------------------

static REINICIANDO: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

fn sc(args: &[&str]) {
    use std::os::windows::process::CommandExt;
    let _ = Command::new("sc.exe")
        .args(args)
        .creation_flags(winapi::um::winbase::CREATE_NO_WINDOW)
        .output();
}

/// Lo llama el icono de la bandeja: vigila el servicio y, si alguien lo detiene, lo vuelve
/// a arrancar a los 10 segundos. El servicio se crea con permiso de inicio para los
/// usuarios (ver `sc sdset` en windows.rs), asi que no hace falta ser administrador.
pub fn vigilar_servicio() {
    std::thread::spawn(|| loop {
        std::thread::sleep(std::time::Duration::from_secs(10));
        if REINICIANDO.load(std::sync::atomic::Ordering::Relaxed) {
            continue;
        }
        if crate::platform::is_installed() && !crate::platform::is_self_service_running() {
            log::info!("microgalia: el servicio estaba detenido, se vuelve a arrancar");
            sc(&["start", &crate::get_app_name()]);
        }
    });
}

/// Opcion "Reiniciar servicio" del icono de la bandeja.
pub fn reiniciar_servicio() {
    if REINICIANDO.swap(true, std::sync::atomic::Ordering::Relaxed) {
        return;
    }
    std::thread::spawn(|| {
        let app = crate::get_app_name();
        log::info!("microgalia: reiniciando el servicio");
        sc(&["stop", &app]);
        for _ in 0..15 {
            if !crate::platform::is_self_service_running() {
                break;
            }
            std::thread::sleep(std::time::Duration::from_secs(1));
        }
        sc(&["start", &app]);
        REINICIANDO.store(false, std::sync::atomic::Ordering::Relaxed);
    });
}

/// Desinstalacion desde el Panel de control / Configuracion de Windows: si el equipo tiene
/// contrasena de configuracion (la del tecnico), se pide antes de desinstalar.
pub fn confirmar_desinstalacion() -> bool {
    if !confirmar_pin() {
        return false;
    }
    avisar_baja();
    true
}

/// v9: antes de desinstalar un Equipo se avisa al panel (lo envia el servicio, que tiene la
/// clave del equipo). Se espera la confirmacion hasta 10 s; sin red se desinstala igual.
const OPCION_BAJA: &str = "microgalia-baja";

fn avisar_baja() {
    if !registra_en_panel(&modo_instalado()) {
        return;
    }
    let marca = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or_default()
        .to_string();
    crate::ipc::set_option(OPCION_BAJA, &marca);
    let Ok(rt) = hbb_common::tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
    else {
        return;
    };
    // Sondeo cada 0,5 s, como mucho 10 s (sin red se desinstala igual).
    for _ in 0..20 {
        std::thread::sleep(std::time::Duration::from_millis(500));
        if rt.block_on(crate::ipc::get_option_async(OPCION_BAJA)) == "ok" {
            log::info!("microgalia: el panel ha registrado la desinstalacion");
            return;
        }
    }
    log::warn!("microgalia: el panel no confirmo la desinstalacion; se desinstala igualmente");
}

fn confirmar_pin() -> bool {
    let pin = crate::ipc::get_unlock_pin();
    if pin.is_empty() {
        return true;
    }
    for intento in 1..=3 {
        match pedir_contrasena() {
            None => return false,
            Some(c) if c == pin => return true,
            Some(_) if intento < 3 => mensaje("Contrase\u{f1}a incorrecta.", true),
            Some(_) => {}
        }
    }
    mensaje(
        "Contrase\u{f1}a incorrecta. Microgalia Soporte no se ha desinstalado.\n\n\
         Consulte con su t\u{e9}cnico de Microgalia.",
        true,
    );
    false
}

/// Ventana con campo de contrasena (WinForms a traves de PowerShell). Devuelve None si se
/// cancela.
fn pedir_contrasena() -> Option<String> {
    use hbb_common::base64::{engine::general_purpose::STANDARD, Engine};
    use std::os::windows::process::CommandExt;
    let script = "Add-Type -AssemblyName System.Windows.Forms
[System.Windows.Forms.Application]::EnableVisualStyles()
$f = New-Object System.Windows.Forms.Form
$f.Text = 'Microgalia Soporte'
$f.ClientSize = New-Object System.Drawing.Size(380, 130)
$f.StartPosition = 'CenterScreen'
$f.FormBorderStyle = 'FixedDialog'
$f.MaximizeBox = $false
$f.MinimizeBox = $false
$f.TopMost = $true
$l = New-Object System.Windows.Forms.Label
$l.Text = 'Para desinstalar Microgalia Soporte introduzca la contrase\u{f1}a de configuraci\u{f3}n:'
$l.SetBounds(14, 14, 352, 34)
$t = New-Object System.Windows.Forms.TextBox
$t.UseSystemPasswordChar = $true
$t.SetBounds(14, 52, 352, 24)
$ok = New-Object System.Windows.Forms.Button
$ok.Text = 'Desinstalar'
$ok.SetBounds(196, 90, 82, 28)
$ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
$c = New-Object System.Windows.Forms.Button
$c.Text = 'Cancelar'
$c.SetBounds(284, 90, 82, 28)
$c.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
$f.AcceptButton = $ok
$f.CancelButton = $c
$f.Controls.AddRange(@($l, $t, $ok, $c))
$f.Add_Shown({ $f.Activate(); $t.Focus() })
if ($f.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  [Console]::Out.Write('OK:' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($t.Text)))
}";
    let utf16: Vec<u8> = script.encode_utf16().flat_map(|u| u.to_le_bytes()).collect();
    let out = Command::new("powershell.exe")
        .args([
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-WindowStyle",
            "Hidden",
            "-EncodedCommand",
            &STANDARD.encode(utf16),
        ])
        .creation_flags(winapi::um::winbase::CREATE_NO_WINDOW)
        .output()
        .ok()?;
    let s = String::from_utf8_lossy(&out.stdout);
    let b64 = s.trim().strip_prefix("OK:")?;
    String::from_utf8(STANDARD.decode(b64).ok()?).ok()
}

// ---------------------------------------------------------------------------------------
// v8: contrasena permanente gestionada desde el panel (servicio LibretaClaves de la VM).
// El equipo (modo Equipo, proceso --server) pregunta cada minuto si hay una contrasena
// nueva. La peticion va firmada con la clave del equipo; la respuesta va firmada por el
// servidor (clave publica abajo) y la contrasena viaja cifrada para una clave efimera.
// ---------------------------------------------------------------------------------------

const CLAVE_PANEL: &str = "p1GGx5lcdVc/4bG7a4RkRXRIZ7A9G0ycOkIwD4xVbus=";
// v13: clave publica de caja del panel: las contrasenas que informa el equipo van cifradas
// para ella (solo el servicio LibretaClaves puede abrirlas).
const CAJA_PANEL: &str = "PJRUWkFSV2VZrjxsffmYhwYUA5hJp4QiMxV8BpFDilE=";
const OPCION_INFORME: &str = "microgalia-informe";

/// v13: al pulsar Guardar en la configuracion (proceso de la interfaz) se dejan las
/// contrasenas cifradas para el panel; el servicio las manda en su siguiente consulta.
/// "-" = sin cambios; "" = quitada.
pub fn informar_claves(acceso: &str, config: &str) -> bool {
    use hbb_common::base64::{engine::general_purpose::STANDARD, Engine};
    use hbb_common::sodiumoxide::crypto::{box_, sealedbox};
    let _ = hbb_common::sodiumoxide::init();
    let Some(pk) = STANDARD
        .decode(CAJA_PANEL)
        .ok()
        .and_then(|b| box_::PublicKey::from_slice(&b))
    else {
        return false;
    };
    let sellar = |s: &str| -> String {
        if s == "-" {
            "-".to_owned()
        } else {
            STANDARD.encode(sealedbox::seal(s.as_bytes(), &pk))
        }
    };
    if acceso == "-" && config == "-" {
        return true;
    }
    let informe = serde_json::json!({ "a": sellar(acceso), "c": sellar(config) }).to_string();
    crate::ui_interface::set_option(OPCION_INFORME.to_owned(), informe);
    true
}
const ARCHIVO_CLIENTE: &str = "microgalia_cliente.txt";

pub fn sincronizar_clave() {
    // v11: el modo se comprueba en cada vuelta. Al instalar, el servicio arranca antes de
    // que se escriba el archivo de modo y antes se salia para siempre sin contactar el panel.
    std::thread::spawn(|| {
        let Ok(rt) = hbb_common::tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
        else {
            return;
        };
        let _ = hbb_common::sodiumoxide::init();
        let mut espera = 5;
        // v12: tras avisar de la desinstalacion no se consulta en 2 minutos (si se cancela
        // la desinstalacion, la siguiente consulta lo vuelve a dar de alta en el panel).
        let mut baja_enviada: Option<std::time::Instant> = None;
        // v13: un informe de contrasenas nuevo se manda enseguida (solo una vez seguida).
        let mut informe_intentado = String::new();
        loop {
            if !registra_en_panel(&modo_instalado()) {
                std::thread::sleep(std::time::Duration::from_secs(5));
                continue;
            }
            for i in 0..espera {
                std::thread::sleep(std::time::Duration::from_secs(1));
                let informe = hbb_common::config::Config::get_option(OPCION_INFORME);
                if !informe.is_empty() && informe != informe_intentado {
                    break;
                }
                let baja = hbb_common::config::Config::get_option(OPCION_BAJA);
                if !baja.is_empty() && baja != "ok" && (i % 3 == 0 || i < 2) {
                    match rt.block_on(enviar_baja()) {
                        Ok(()) => {
                            log::info!("microgalia: desinstalacion comunicada al panel");
                            baja_enviada = Some(std::time::Instant::now());
                            hbb_common::config::Config::set_option(OPCION_BAJA.to_owned(), "ok".to_owned());
                        }
                        Err(e) => log::warn!("microgalia: no se pudo avisar de la desinstalacion: {}", e),
                    }
                }
            }
            if baja_enviada.map_or(false, |b| b.elapsed().as_secs() < 120) {
                espera = 5;
                continue;
            }
            informe_intentado = hbb_common::config::Config::get_option(OPCION_INFORME);
            espera = match rt.block_on(consultar_clave()) {
                Ok(true) => 5,
                Ok(false) => 60,
                Err(e) => {
                    log::debug!("microgalia: consulta de contrasena: {}", e);
                    60
                }
            };
        }
    });
}

fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{:02x}", x)).collect()
}

fn cliente_instalado() -> String {
    let (_, ruta, _, _) = crate::platform::windows::get_install_info();
    std::fs::read_to_string(Path::new(&ruta).join(ARCHIVO_CLIENTE))
        .map(|s| s.trim().to_owned())
        .unwrap_or_default()
}

/// Devuelve Ok(true) si se ha aplicado algun cambio (para confirmarlo enseguida).
async fn consultar_clave() -> hbb_common::ResultType<bool> {
    use hbb_common::base64::{engine::general_purpose::STANDARD, Engine};
    use hbb_common::config::Config;
    use hbb_common::sodiumoxide::crypto::{box_, sealedbox, sign};

    let api = crate::ui_interface::get_api_server();
    if api.is_empty() {
        return Ok(false);
    }
    let id = Config::get_id();
    let (sk, pk) = Config::get_key_pair();
    let Some(sk) = sign::SecretKey::from_slice(&sk) else {
        hbb_common::bail!("sin clave del equipo");
    };
    let (eph_pk, eph_sk) = box_::gen_keypair();
    let (storage, salt) = Config::get_local_permanent_password_storage_and_salt();
    let huella = if storage.is_empty() {
        String::new()
    } else {
        match hbb_common::config::decode_permanent_password_h1_from_storage(&storage) {
            Some(h1) => {
                let mut h = Sha256::new();
                h.update(h1);
                h.update(b"microgalia-huella");
                hex(&h.finalize())
            }
            None => "?".to_owned(),
        }
    };
    let pin = Config::get_unlock_pin();
    let huella_cfg = if pin.is_empty() {
        String::new()
    } else {
        let mut h = Sha256::new();
        h.update(format!("microgalia-config|{}|{}", id, pin).as_bytes());
        hex(&h.finalize())
    };
    let equipo = std::env::var("COMPUTERNAME").unwrap_or_default();
    let cliente = cliente_instalado();
    let modo = modo_instalado();
    let version = crate::VERSION.to_owned();
    let ts = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)?
        .as_secs()
        .to_string();
    let pk_b64 = STANDARD.encode(&pk);
    let eph_b64 = STANDARD.encode(eph_pk.0);
    let informe = Config::get_option(OPCION_INFORME);
    let formato = if informe.is_empty() { "mgreq2" } else { "mgreq3" };
    let mut campos: Vec<&str> = vec![
        formato, &id, &pk_b64, &eph_b64, &salt, &huella, &huella_cfg, &equipo, &cliente,
        &version, &ts,
    ];
    if !informe.is_empty() {
        campos.push(&informe);
    }
    let msj = campos.join("|");
    let firma = STANDARD.encode(sign::sign_detached(msj.as_bytes(), &sk).to_bytes());
    let cuerpo = serde_json::json!({
        "id": id, "pk": pk_b64, "eph": eph_b64, "salt": salt, "huella": huella,
        "huella_cfg": huella_cfg, "equipo": equipo, "cliente": cliente, "version": version,
        "ts": ts, "firma": firma, "modo": modo, "formato": formato, "informe": informe,
    })
    .to_string();
    let rsp = crate::post_request(format!("{}/mg/clave", api), cuerpo, "").await?;
    let v: serde_json::Value = serde_json::from_str(&rsp)?;
    // v13: el panel ya tiene el informe (si no ha cambiado mientras tanto, se borra).
    if !informe.is_empty() && v.get("error").is_none() && Config::get_option(OPCION_INFORME) == informe {
        Config::set_option(OPCION_INFORME.to_owned(), String::new());
        log::info!("microgalia: contrasenas informadas al panel");
    }
    if v["aplicar"].as_bool() != Some(true) || modo != "equipo" {
        return Ok(false);
    }
    let acceso = v["acceso"].as_str().unwrap_or("-");
    let config = v["config"].as_str().unwrap_or("-");
    let des = v["desinstalar"].as_str().unwrap_or("0");
    let firma_srv = STANDARD.decode(v["firma"].as_str().unwrap_or_default())?;
    let firmado = ["mgrsp2", &id, &eph_b64, acceso, config, des].join("|");
    let pk_srv = sign::PublicKey::from_slice(&STANDARD.decode(CLAVE_PANEL)?)
        .ok_or_else(|| hbb_common::anyhow::anyhow!("clave del panel"))?;
    let firma_srv = sign::Signature::from_bytes(&firma_srv)
        .map_err(|_| hbb_common::anyhow::anyhow!("firma del panel"))?;
    if !sign::verify_detached(&firma_srv, firmado.as_bytes(), &pk_srv) {
        hbb_common::bail!("respuesta del panel con firma no valida");
    }
    let abrir = |sobre: &str| -> hbb_common::ResultType<String> {
        let m = sealedbox::open(&STANDARD.decode(sobre)?, &eph_pk, &eph_sk)
            .map_err(|_| hbb_common::anyhow::anyhow!("no se pudo descifrar"))?;
        Ok(String::from_utf8(m)?)
    };
    if acceso != "-" {
        let clave = abrir(acceso)?;
        if Config::set_permanent_password(&clave) {
            log::info!(
                "microgalia: contrasena de acceso actualizada desde el panel{}",
                if clave.is_empty() { " (acceso bloqueado)" } else { "" }
            );
        } else {
            log::error!("microgalia: no se pudo cambiar la contrasena de acceso");
        }
    }
    if config != "-" {
        let clave = abrir(config)?;
        Config::set_unlock_pin(&clave);
        log::info!("microgalia: contrasena de configuracion actualizada desde el panel");
    }
    if des == "1" {
        log::info!("microgalia: desinstalacion ordenada desde el panel");
        desinstalar_desde_panel();
    }
    Ok(true)
}

async fn enviar_baja() -> hbb_common::ResultType<()> {
    use hbb_common::base64::{engine::general_purpose::STANDARD, Engine};
    use hbb_common::config::Config;
    use hbb_common::sodiumoxide::crypto::sign;
    let api = crate::ui_interface::get_api_server();
    if api.is_empty() {
        hbb_common::bail!("sin servidor del panel");
    }
    let id = Config::get_id();
    let (sk, pk) = Config::get_key_pair();
    let Some(sk) = sign::SecretKey::from_slice(&sk) else {
        hbb_common::bail!("sin clave del equipo");
    };
    let ts = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)?
        .as_secs()
        .to_string();
    let pk_b64 = STANDARD.encode(&pk);
    let msj = ["mgbaja", &id, &pk_b64, &ts].join("|");
    let firma = STANDARD.encode(sign::sign_detached(msj.as_bytes(), &sk).to_bytes());
    let cuerpo = serde_json::json!({ "id": id, "pk": pk_b64, "ts": ts, "firma": firma }).to_string();
    let rsp = crate::post_request(format!("{}/mg/baja", api), cuerpo, "").await?;
    let v: serde_json::Value = serde_json::from_str(&rsp)?;
    if v["ok"].as_bool() == Some(true) {
        Ok(())
    } else {
        hbb_common::bail!("respuesta del panel: {}", rsp)
    }
}

/// Desinstala la aplicacion sin preguntar (orden firmada del panel). Lo ejecuta el proceso
/// --server (SYSTEM): se lanza un cmd independiente porque la desinstalacion detiene el
/// servicio y cierra este proceso.
fn desinstalar_desde_panel() {
    use std::os::windows::process::CommandExt;
    let cmds = match crate::platform::windows::microgalia_comandos_desinstalar() {
        Ok(c) => c,
        Err(e) => {
            log::error!("microgalia: no se pudo preparar la desinstalacion: {}", e);
            return;
        }
    };
    let bat = std::env::temp_dir().join("microgalia_desinstalar.cmd");
    let script = format!(
        "@echo off\r\nchcp 65001 >nul\r\nping -n 3 127.0.0.1 >nul\r\n{}\r\n(goto) 2>nul & del \"%~f0\"\r\n",
        cmds.replace('\n', "\r\n")
    );
    if let Err(e) = std::fs::write(&bat, script) {
        log::error!("microgalia: no se pudo escribir {:?}: {}", bat, e);
        return;
    }
    const CREATE_BREAKAWAY_FROM_JOB: u32 = 0x0100_0000;
    const CREATE_NEW_PROCESS_GROUP: u32 = 0x0000_0200;
    let base = winapi::um::winbase::CREATE_NO_WINDOW | CREATE_NEW_PROCESS_GROUP;
    let lanzar = |flags: u32| {
        Command::new("cmd.exe")
            .arg("/c")
            .arg(&bat)
            .creation_flags(flags)
            .spawn()
    };
    if lanzar(base | CREATE_BREAKAWAY_FROM_JOB).is_err() {
        if let Err(e) = lanzar(base) {
            log::error!("microgalia: no se pudo lanzar la desinstalacion: {}", e);
        }
    }
}


/// v13: orden del Tecnico (boton de la barra de la sesion) para instalar el acceso
/// desatendido en un Soporte rapido. Llega como mensaje de chat especial que no se muestra.
pub const ORDEN_DESATENDIDO: &str = "\u{1}microgalia:instalar-desatendido";

static ULTIMA_TEMPORAL: std::sync::Mutex<String> = std::sync::Mutex::new(String::new());

/// v13: al entrar un tecnico, RustDesk cambia la contrasena temporal (un solo uso). Se
/// guarda la que uso el tecnico: es la que queda como permanente al instalar, para que su
/// sesion (que la recuerda) vuelva a entrar sola.
pub fn recordar_temporal(_clave: &str) {
    // v15: ya no se usa (el gancho de la v13 sigue en connection.rs). Se llamaba tras
    // cualquier entrada autorizada, tambien las de Chat/Archivos que entran por la sesion
    // abierta, y entonces la temporal ya era la nueva: ahora se anota en temporal_aceptada.
}

/// v15: el tecnico ha entrado con esta contrasena temporal (antes de que se cambie).
pub fn temporal_aceptada(clave: &str) {
    if !clave.is_empty() {
        *ULTIMA_TEMPORAL.lock().unwrap() = clave.to_owned();
    }
}

/// Mensaje que recibe el Tecnico si el cliente cierra el Soporte rapido (sin reintentos).
pub const CIERRE_RAPIDO: &str = "El cliente ha cerrado el Soporte rapido.";

/// Devuelve true si el texto es la orden (y entonces no se pasa al chat). Solo se ejecuta
/// si el tecnico tiene el control del teclado y el equipo no esta ya instalado.
pub fn orden_remota(texto: &str, permitido: bool) -> bool {
    if texto != ORDEN_DESATENDIDO {
        return false;
    }
    if !permitido || crate::platform::is_installed() {
        log::info!("microgalia: orden de instalar desatendido ignorada");
        return true;
    }
    let ahora = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or_default();
    // Para que el Tecnico vea "Instalando..." y reconecte solo (motivo_cierre).
    hbb_common::config::Config::set_option("microgalia-instalando".to_owned(), ahora.to_string());
    // La contrasena temporal actual queda como permanente: el tecnico vuelve a entrar.
    let mut temporal = ULTIMA_TEMPORAL.lock().unwrap().clone();
    if temporal.is_empty() {
        temporal = hbb_common::password_security::temporary_password();
    }
    let mut cmd = Command::new(std::env::current_exe().unwrap_or_default());
    cmd.arg(ARG_DESATENDIDO);
    if !temporal.is_empty() && temporal.chars().all(|c| c.is_ascii_alphanumeric()) {
        cmd.arg(temporal);
    }
    match cmd.spawn() {
        Ok(_) => log::info!("microgalia: instalando el acceso desatendido por orden del tecnico"),
        Err(e) => log::warn!("microgalia: no se pudo iniciar la instalacion: {}", e),
    }
    true
}

/// v10: al instalar el acceso desatendido desde Soporte rapido se cierra la sesion del
/// tecnico. En vez de "Cerrado manualmente por el par" (sin reintento) se envia un motivo
/// que el Tecnico reintenta solo. El rapido marca la hora en "microgalia-instalando".
pub fn motivo_cierre() -> Option<String> {
    let marca = hbb_common::config::Config::get_option("microgalia-instalando")
        .parse::<u64>()
        .ok()?;
    let ahora = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .ok()?
        .as_secs();
    if ahora.saturating_sub(marca) > 300 {
        return None;
    }
    Some("Instalando el acceso desatendido en el equipo. Se volvera a conectar en unos segundos.".to_owned())
}
