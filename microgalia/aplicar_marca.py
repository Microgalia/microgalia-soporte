"""Aplica la marca Microgalia Soporte sobre el codigo de RustDesk.

Uso (desde la raiz del repositorio):  python microgalia/aplicar_marca.py
Es idempotente: se puede ejecutar varias veces. Si una version nueva de RustDesk
cambia algun fragmento esperado, el script se detiene y dice cual.
Despues ejecutar microgalia/generar_recursos.py para iconos y logos.
"""
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

# ----------------------------------------------------------------- datos de marca
APP = "MicrogaliaSoporte"            # nombre interno: servicio, carpetas, ejecutable (sin espacios)
DISPLAY = "Microgalia Soporte"       # nombre visible
PUBLISHER = "Microgalia"
SERVER = "microgalia.microgaliaconecta.es"
KEY = "D2zwWueN+cM5ktalvJuJey+w3CHpJo0GRBQAXIj9m3A="
API = f"https://{SERVER}:21114"    # libreta compartida (rustdesk-api tras HTTPS)
BUNDLE_ID = "es.microgalia.soporte"
COPYRIGHT = "Copyright © 2026 Microgalia. Basado en RustDesk © Purslane Tech Pte. Ltd. (AGPL-3.0)"
ACCENT = "0xFF171695"                # azul marino Microgalia
ACCENT_ALT = "0xFF00A6D6"            # cian Microgalia


def ccolor(alpha_hex, base=ACCENT):
    return "0x" + alpha_hex + base[4:]


errors = []


def patch(rel, pairs, count=None):
    """pairs: lista de (viejo, nuevo). Sustituye todas las apariciones."""
    path = os.path.join(ROOT, rel)
    with open(path, "r", encoding="utf-8", newline="") as f:
        text = f.read()
    orig = text
    for old, new in pairs:
        if new in text:
            pass  # ya aplicado (se mira primero: el texto nuevo puede contener al viejo)
        elif old in text:
            text = text.replace(old, new)
        else:
            errors.append(f"{rel}: no se encuentra -> {old[:90]!r}")
    if text != orig:
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        print("  modificado:", rel)


def patch_re(rel, pattern, repl, expect_min=1):
    path = os.path.join(ROOT, rel)
    with open(path, "r", encoding="utf-8", newline="") as f:
        text = f.read()
    new, n = re.subn(pattern, repl, text, flags=re.M)
    if n < expect_min and repl.replace("\\1", "") not in text:
        errors.append(f"{rel}: patron sin coincidencias -> {pattern[:90]!r}")
    if new != text:
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(new)
        print("  modificado:", rel)


# ----------------------------------------------------------------- nucleo
# v9/v14: al desinstalar se borra la configuracion de todos los usuarios. Desde la v14 solo
# en la desinstalacion de verdad (kill_self): install_me tambien usa estos comandos y
# borraba la configuracion del rapido al instalar el desatendido (y la del Tecnico al
# reinstalar).
V9_INTERMEDIO = """Startup\\\\{app_name} Tray.lnk\\"
    rem microgalia-borrar-datos
    for /d %%U in (\\"%SystemDrive%\\\\Users\\\\*\\") do if exist \\"%%U\\\\AppData\\\\Roaming\\\\{app_name}\\" rd /s /q \\"%%U\\\\AppData\\\\Roaming\\\\{app_name}\\"
    if exist \\"%WINDIR%\\\\System32\\\\config\\\\systemprofile\\\\AppData\\\\Roaming\\\\{app_name}\\" rd /s /q \\"%WINDIR%\\\\System32\\\\config\\\\systemprofile\\\\AppData\\\\Roaming\\\\{app_name}\\"
    if exist \\"%WINDIR%\\\\ServiceProfiles\\\\LocalService\\\\AppData\\\\Roaming\\\\{app_name}\\" rd /s /q \\"%WINDIR%\\\\ServiceProfiles\\\\LocalService\\\\AppData\\\\Roaming\\\\{app_name}\\"
    ",
        before_uninstall=get_before_uninstall(kill_self)?,"""
V9_DESINSTALAR = """Startup\\\\{app_name} Tray.lnk\\"
    {borrar_datos}
    ",
        // microgalia v14: los datos solo se borran al desinstalar de verdad (kill_self).
        borrar_datos = if kill_self { microgalia_borrar_datos() } else { String::new() },
        before_uninstall=get_before_uninstall(kill_self)?,"""


def reemplazar_si(rel, viejo, nuevo):
    """Como patch, pero sin error si no esta: paso de una version anterior del parche."""
    path = os.path.join(ROOT, rel)
    with open(path, "r", encoding="utf-8", newline="") as f:
        text = f.read()
    if nuevo not in text and viejo in text:
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text.replace(viejo, nuevo))
        print("  modificado:", rel)


def core():
    patch("libs/hbb_common/src/config.rs", [
        ('APP_NAME: RwLock<String> = RwLock::new("RustDesk".to_owned());',
         f'APP_NAME: RwLock<String> = RwLock::new("{APP}".to_owned());'),
        ('pub const RENDEZVOUS_SERVERS: &[&str] = &["rs-ny.rustdesk.com"];',
         f'pub const RENDEZVOUS_SERVERS: &[&str] = &["{SERVER}"];'),
        ('pub const RS_PUB_KEY: &str = "OeVuKk5nlHiXp+APNn0Y3pC1Iwpwn44JGqrQCsWqmBw=";',
         f'pub const RS_PUB_KEY: &str = "{KEY}";'),
        # Oculta "Con tecnologia de RustDesk" en la pantalla principal. Los avisos legales
        # (copyright de Purslane y licencia AGPL) siguen en Ajustes > Acerca de.
        ('pub static ref BUILTIN_SETTINGS: RwLock<HashMap<String, String>> = Default::default();',
         'pub static ref BUILTIN_SETTINGS: RwLock<HashMap<String, String>> = RwLock::new(HashMap::from([("hide-powered-by-me".to_owned(), "Y".to_owned()), '
         # v3: sin esto el cliente quita ":21114" de las URL https y la libreta iria al 443 (Wing FTP)
         '("allow-https-21114".to_owned(), "Y".to_owned())]));'),
        # Rendimiento por defecto (v2). Codec por hardware, codec automatico y 30 FPS ya son
        # el valor de fabrica; aqui: calidad "Optimizar tiempo de reaccion" (low) en el lado
        # del tecnico y permitir quitar el fondo de escritorio en el equipo controlado.
        # Son valores por defecto: cada usuario puede cambiarlos.
        ('pub static ref DEFAULT_SETTINGS: RwLock<HashMap<String, String>> = Default::default();',
         'pub static ref DEFAULT_SETTINGS: RwLock<HashMap<String, String>> = RwLock::new(HashMap::from(['
         '("allow-remove-wallpaper".to_owned(), "Y".to_owned()), '
         # v3: servidor/clave/API tambien como ajustes por defecto. Asi la app no muestra
         # "configure su propio servidor" y la libreta usa HTTPS (si no, deduciria http://:21114).
         f'("custom-rendezvous-server".to_owned(), "{SERVER}".to_owned()), '
         f'("key".to_owned(), "{KEY}".to_owned()), '
         f'("api-server".to_owned(), "{API}".to_owned())]));'),
        ('pub static ref DEFAULT_DISPLAY_SETTINGS: RwLock<HashMap<String, String>> = Default::default();',
         'pub static ref DEFAULT_DISPLAY_SETTINGS: RwLock<HashMap<String, String>> = RwLock::new(HashMap::from([("image_quality".to_owned(), "low".to_owned())]));'),
    ])
    winres = [
        ('LegalCopyright = "Copyright © 2026 Purslane Tech Pte. Ltd. All rights reserved."',
         f'LegalCopyright = "{COPYRIGHT}"'),
        ('ProductName = "RustDesk"', f'ProductName = "{DISPLAY}"'),
        ('FileDescription = "RustDesk Remote Desktop"', f'FileDescription = "{DISPLAY} - Asistencia remota"'),
        ('OriginalFilename = "rustdesk.exe"', f'OriginalFilename = "{APP}.exe"'),
    ]
    patch("Cargo.toml", winres + [
        ('[package.metadata.bundle]\nname = "RustDesk"\nidentifier = "com.carriez.rustdesk"',
         f'[package.metadata.bundle]\nname = "{APP}"\nidentifier = "{BUNDLE_ID}"'),
    ])
    patch("libs/portable/Cargo.toml", winres)
    # v3: el ejecutable de soporte atendido (-qs-) abre la ventana sencilla "solo entrante"
    # (ID y contrasena, sin "Controlar escritorio remoto"). La app instalada no cambia.
    patch("src/core_main.rs", [
        ("""        crate::portable_service::client::set_quick_support(_is_quick_support);
    }
""", """        crate::portable_service::client::set_quick_support(_is_quick_support);
        if !crate::platform::is_installed()
            && (is_quick_support_exe(&arg_exe)
                || std::env::args().any(|a| a == "--quick_support"))
        {
            config::HARD_SETTINGS
                .write()
                .unwrap()
                .insert("conn-type".to_owned(), "incoming".to_owned());
        }
    }
"""),
    ])


# ----------------------------------------------------------------- Windows
def windows():
    patch("flutter/windows/runner/Runner.rc", [
        ('VALUE "CompanyName", "Purslane Tech Pte. Ltd."', f'VALUE "CompanyName", "{PUBLISHER}"'),
        ('VALUE "FileDescription", "RustDesk Remote Desktop"', f'VALUE "FileDescription", "{DISPLAY} - Asistencia remota"'),
        ('VALUE "LegalCopyright", "Copyright © 2026 Purslane Tech Pte. Ltd. All rights reserved."',
         f'VALUE "LegalCopyright", "{COPYRIGHT}"'),
        ('VALUE "OriginalFilename", "rustdesk.exe"', f'VALUE "OriginalFilename", "{APP}.exe"'),
        ('VALUE "ProductName", "RustDesk"', f'VALUE "ProductName", "{DISPLAY}"'),
    ])
    # Nombre visible en "Agregar o quitar programas" (solo texto del registro)
    patch("src/platform/windows.rs", [
        ('reg add {subkey} /f /v DisplayName /t REG_SZ /d \\"{app_name}\\"',
         f'reg add {{subkey}} /f /v DisplayName /t REG_SZ /d \\"{DISPLAY}\\"'),
        ('reg add {subkey} /f /v Publisher /t REG_SZ /d \\"{app_name}\\"',
         f'reg add {{subkey}} /f /v Publisher /t REG_SZ /d \\"{PUBLISHER}\\"'),
    ])


# ----------------------------------------------------------------- interfaz Flutter
def flutter_ui():
    patch("flutter/lib/common.dart", [
        ("static const Color accent = Color(0xFF0071FF);", f"static const Color accent = Color({ACCENT});"),
        ("static const Color accent50 = Color(0x770071FF);", f"static const Color accent50 = Color({ccolor('77')});"),
        ("static const Color accent80 = Color(0xAA0071FF);", f"static const Color accent80 = Color({ccolor('AA')});"),
        ("static const Color idColor = Color(0xFF00B6F0);", f"static const Color idColor = Color({ACCENT_ALT});"),
        ("static const Color button = Color(0xFF2C8CFF);", f"static const Color button = Color({ACCENT});"),
        ("String getWindowName({WindowType? overrideType}) {\n  final name = bind.mainGetAppNameSync();",
         f"String getWindowName({{WindowType? overrideType}}) {{\n  final name = '{DISPLAY}';"),
    ])


# ----------------------------------------------------------------- Android
def android():
    patch("flutter/android/app/src/main/AndroidManifest.xml", [
        ('android:label="RustDesk Input"', f'android:label="{DISPLAY} Input"'),
        ('android:label="RustDesk"', f'android:label="{DISPLAY}"'),
    ])
    patch("flutter/android/app/src/main/res/values/strings.xml", [
        ('<string name="app_name">RustDesk</string>', f'<string name="app_name">{DISPLAY}</string>'),
        ("when RustDesk screen sharing", f"when {DISPLAY} screen sharing"),
        ("Keeps the RustDesk remote desktop host", f"Keeps the {DISPLAY} remote desktop host"),
    ])
    patch("flutter/android/app/build.gradle", [
        ('applicationId "com.carriez.flutter_hbb"', f'applicationId "{BUNDLE_ID}"'),
    ])


# ----------------------------------------------------------------- macOS
def macos():
    patch("flutter/macos/Runner/Configs/AppInfo.xcconfig", [
        ("PRODUCT_NAME = RustDesk", f"PRODUCT_NAME = {APP}"),
        ("PRODUCT_BUNDLE_IDENTIFIER = com.carriez.flutterHbb", f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID}"),
        ("PRODUCT_COPYRIGHT = Copyright © 2026 Purslane Tech Pte. Ltd. All rights reserved.",
         f"PRODUCT_COPYRIGHT = {COPYRIGHT}"),
    ])
    patch("flutter/macos/Runner/Info.plist", [
        ("\t<key>CFBundleName</key>\n\t<string>$(PRODUCT_NAME)</string>",
         f"\t<key>CFBundleName</key>\n\t<string>$(PRODUCT_NAME)</string>\n\t<key>CFBundleDisplayName</key>\n\t<string>{DISPLAY}</string>"),
    ])
    patch("flutter/macos/Runner.xcodeproj/project.pbxproj", [("RustDesk.app", f"{APP}.app")])
    patch("flutter/macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme", [("RustDesk.app", f"{APP}.app")])
    patch("build.py", [
        ("./build/macos/Build/Products/Release/RustDesk.app/Contents/MacOS/')",
         f"./build/macos/Build/Products/Release/{APP}.app/Contents/MacOS/')"),
    ])


# ----------------------------------------------------------------- GitHub Actions
DISABLED_JOBS = [
    # validate-update-metadata-keys NO: casi todos los jobs dependen de el (sus pasos ya se saltan solos)
    "generate-sbom", "build-for-windows-sciter", "build-rustdesk-ios",
    "publish-signed-update-metadata", "build-rustdesk-linux", "build-rustdesk-linux-drm",
    "build-rustdesk-linux-sciter", "build-appimage", "build-flatpak", "build-rustdesk-web", "publish_unsigned",
]
DISABLED_STEPS = ["Build pre-built MSI template", "Upload unsigned msi template"]


def split_jobs(text):
    """Devuelve [(nombre_job, inicio, fin)] segun las claves de 2 espacios bajo 'jobs:'."""
    jobs_at = text.index("\njobs:\n")
    marks = [(m.group(1), m.start()) for m in re.finditer(r"^  ([A-Za-z0-9_-]+):\s*$", text, re.M) if m.start() > jobs_at]
    out = []
    for i, (name, start) in enumerate(marks):
        end = marks[i + 1][1] if i + 1 < len(marks) else len(text)
        out.append((name, start, end))
    return out


def set_job_if(block, cond):
    lines = block.split("\n")
    for i, line in enumerate(lines[1:], 1):
        if re.match(r"^    if:", line):
            lines[i] = f"    if: {cond}"
            return "\n".join(lines)
        if re.match(r"^    steps:", line):
            break
    lines.insert(1, f"    if: {cond}")
    return "\n".join(lines)


def disable_step(block, step_name):
    m = re.search(r"^([ ]+)- name: " + re.escape(step_name) + r"[ ]*$", block, re.M)
    if not m:
        errors.append(f"flutter-build.yml: paso no encontrado {step_name!r}")
        return block
    indent = m.group(1) + "  "
    start = m.end()
    nxt = re.search(r"^" + re.escape(m.group(1)) + r"- name:", block[start:], re.M)
    end = start + nxt.start() if nxt else len(block)
    body = block[start:end]
    if re.search(r"^" + indent + r"if:", body, re.M):
        body = re.sub(r"^" + indent + r"if:.*$", indent + "if: false", body, count=1, flags=re.M)
    else:
        body = "\n" + indent + "if: false" + body
    return block[:start] + body + block[end:]


def workflows():
    rel = ".github/workflows/flutter-build.yml"
    path = os.path.join(ROOT, rel)
    with open(path, "r", encoding="utf-8", newline="") as f:
        text = f.read()
    orig = text
    parts, last = [], 0
    for name, start, end in split_jobs(text):
        parts.append(text[last:start])
        block = text[start:end]
        if name in DISABLED_JOBS:
            block = set_job_if(block, "false")
        elif name == "build-for-windows-flutter":
            if f"mv ./rustdesk/rustdesk.exe ./rustdesk/{APP}.exe" not in block:
                block = block.replace(
                    "./rustdesk\n",
                    f"./rustdesk\n          if (Test-Path ./rustdesk/rustdesk.exe) {{ mv ./rustdesk/rustdesk.exe ./rustdesk/{APP}.exe }}\n", 1)
            block = block.replace("-e ../../rustdesk/rustdesk.exe", f"-e ../../rustdesk/{APP}.exe")
            block = block.replace("python preprocess.py --arp -d ../../rustdesk\n",
                                  f"python preprocess.py --arp -d ../../rustdesk --app-name {APP}\n")
            block = block.replace("SignOutput/rustdesk-", f"SignOutput/{APP}-")
            # v3: fabricante del MSI (por defecto preprocess.py pone Purslane)
            block = block.replace("preprocess.py --arp -d ../../rustdesk --app-name",
                                  f"preprocess.py --arp --manufacturer {PUBLISHER} -d ../../rustdesk --app-name")
            # Copia "soporte rapido" (atendido): el nombre con -qs- activa ese modo en RustDesk
            qs_src = f"mv ./target/release/rustdesk-portable-packer.exe ./SignOutput/{APP}-${{{{ env.VERSION }}}}-${{{{ matrix.job.arch }}}}.exe\n"
            qs_add = f"          cp ./SignOutput/{APP}-${{{{ env.VERSION }}}}-${{{{ matrix.job.arch }}}}.exe ./SignOutput/{APP}-qs-${{{{ matrix.job.arch }}}}.exe\n"
            if qs_add not in block:
                block = block.replace(qs_src, qs_src + qs_add, 1)
            for s in DISABLED_STEPS:
                block = disable_step(block, s)
        elif name == "build-for-macOS":
            block = block.replace("RustDesk.app", f"{APP}.app")
            block = block.replace("/Contents/MacOS/RustDesk ", f"/Contents/MacOS/{APP} ")
            block = block.replace("rustdesk-${{ env.VERSION }}", f"{APP}-${{{{ env.VERSION }}}}")
            block = block.replace("rustdesk-${VERSION}", f"{APP}-${{VERSION}}")
            block = block.replace("rustdesk*-${{ matrix.job.arch }}.dmg", f"{APP}*-${{{{ matrix.job.arch }}}}.dmg")
        elif name in ("build-rustdesk-android", "build-rustdesk-android-universal"):
            block = block.replace("rustdesk-${{ env.VERSION }}", f"{APP}-${{{{ env.VERSION }}}}")
        parts.append(block)
        last = end
    parts.append(text[last:])
    text = "".join(parts)
    for check in (f"{APP}-qs-${{{{ matrix.job.arch }}}}.exe", f"./rustdesk/{APP}.exe", f"-e ../../rustdesk/{APP}.exe", f"--app-name {APP}\n", f"{APP}.app", f"SignOutput/{APP}-"):
        if check not in text:
            errors.append(f"{rel}: falta tras el parche {check!r}")
    if text != orig:
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        print("  modificado:", rel)

    # Repos nuevos dan al GITHUB_TOKEN solo lectura: la compilacion necesita publicar la Release
    patch(".github/workflows/flutter-tag.yml", [
        ("  run-flutter-tag-build:\n    uses: ./.github/workflows/flutter-build.yml\n",
         "  run-flutter-tag-build:\n    permissions:\n      contents: write\n    uses: ./.github/workflows/flutter-build.yml\n"),
    ])

    # Workflows de RustDesk que no necesitamos (CI, nightly programado, F-Droid...)
    keep = {"flutter-build.yml", "flutter-tag.yml", "bridge.yml", "third-party-RustDeskTempTopMostWindow.yml"}
    wdir = os.path.join(ROOT, ".github", "workflows")
    for fname in os.listdir(wdir):
        if fname not in keep:
            os.remove(os.path.join(wdir, fname))
            print("  eliminado workflow:", fname)


# ----------------------------------------------------------------- v4: tres programas
# 1) Soporte rapido (-rapido / -qs-): ventana estrecha, sin "Instalar", sin lapiz ni menu.
# 2) Equipo y 3) Tecnico: ejecutables generados por cliente con generar_instalador.ps1
#    (contrasena y contrasena de configuracion dentro, ver microgalia/codigo/microgalia.rs).
# Configuracion protegida con contrasena al entrar en Ajustes (estilo Supremo).
def modos_v4():
    import shutil
    shutil.copyfile(os.path.join(ROOT, "microgalia", "codigo", "microgalia.rs"),
                    os.path.join(ROOT, "src", "microgalia.rs"))
    patch("src/lib.rs", [
        ("pub mod core_main;\n", "pub mod core_main;\n#[cfg(windows)]\npub mod microgalia;\n"),
    ])
    qs_old = 'exe.contains("-qs-") || exe.contains("-qs.exe") || exe.contains("_qs.exe")'
    qs_new = qs_old + ' || exe.contains("-rapido")'
    patch("src/core_main.rs", [
        (qs_old, qs_new),
        ("""        i += 1;
    }
    #[cfg(any(target_os = "linux", target_os = "windows"))]
    if args.is_empty() {""", """        i += 1;
    }
    #[cfg(windows)]
    if crate::microgalia::gestionar(&args) {
        return None;
    }
    #[cfg(any(target_os = "linux", target_os = "windows"))]
    if args.is_empty() {"""),
        # Instalado en modo "equipo": ventana estrecha de solo ID y contrasena.
        ("""                || (!click_setup && crate::platform::is_elevated(None).unwrap_or(false)));
""", """                || (!click_setup && crate::platform::is_elevated(None).unwrap_or(false)));
        if crate::microgalia::modo_instalado() == "equipo" {
            config::HARD_SETTINGS
                .write()
                .unwrap()
                .insert("conn-type".to_owned(), "incoming".to_owned());
        }
"""),
    ])
    patch("libs/portable/src/main.rs", [
        (qs_old, qs_new),
        ("    cmd.env(APPNAME_RUNTIME_ENV_KEY, exe_name);\n",
         "    cmd.env(APPNAME_RUNTIME_ENV_KEY, exe_name);\n"
         "    // Microgalia: ruta del ejecutable original, para leer la configuracion incluida.\n"
         "    cmd.env(\"MICROGALIA_EXE\", &exe);\n"),
    ])
    # Contrasena de configuracion: minimo 8 caracteres (RustDesk: 4).
    patch("src/ipc.rs", [
        ("    let min_len = 4;\n    let max_len = crate::ui_interface::max_encrypt_len();",
         "    let min_len = 8;\n    let max_len = crate::ui_interface::max_encrypt_len();"),
    ])
    home = "flutter/lib/desktop/pages/desktop_home_page.dart"
    patch(home, [
        ("    if (isWindows && !bind.isDisableInstallation()) {\n      if (!bind.mainIsInstalled()) {",
         "    if (isWindows && !bind.isDisableInstallation() && !bind.isIncomingOnly()) {\n      if (!bind.mainIsInstalled()) {"),
        ("                        buildPopupMenu(context)\n",
         "                        if (!microgaliaRapido()) buildPopupMenu(context)\n"),
        ("                      if (!bind.isDisableSettings())\n                        InkWell(\n                          child: Tooltip(\n                            message: translate('Change Password'),",
         "                      if (!bind.isDisableSettings() && !microgaliaRapido())\n                        InkWell(\n                          child: Tooltip(\n                            message: translate('Change Password'),"),
    ])
    path = os.path.join(ROOT, home)
    with open(path, "r", encoding="utf-8", newline="") as f:
        text = f.read()
    if "bool microgaliaRapido()" not in text:
        with open(path, "a", encoding="utf-8", newline="") as f:
            f.write("\n/// Microgalia: soporte rapido (sin instalar, solo entrante): sin ajustes.\n"
                    "bool microgaliaRapido() =>\n"
                    "    bind.isIncomingOnly() && !bind.mainIsInstalled();\n")
        print("  modificado:", home)
    patch("flutter/lib/desktop/pages/desktop_tab_page.dart", [
        ("import 'package:flutter_hbb/common.dart';",
         "import 'package:flutter_hbb/common.dart';\nimport 'package:flutter_hbb/common/widgets/dialog.dart';"),
        ("""  static void onAddSetting(
      {SettingsTabKey initialPage = SettingsTabKey.general}) {
    try {""", """  static void onAddSetting(
      {SettingsTabKey initialPage = SettingsTabKey.general}) {
    // Microgalia: la configuracion pide su contrasena al entrar (estilo Supremo).
    try {
      final tc = Get.find<DesktopTabController>();
      final abierta =
          tc.state.value.tabs.any((t) => t.key == kTabLabelSettingPage);
      final clave = bind.mainGetUnlockPin();
      if (!abierta &&
          bind.mainIsInstalled() &&
          clave.isNotEmpty &&
          !isUnlockPinDisabled()) {
        checkUnlockPinDialog(clave, () {
          microgaliaConfigDesbloqueada = true;
          _abrirAjustes(initialPage);
        });
        return;
      }
    } catch (e) {
      debugPrintStack(label: '$e');
    }
    _abrirAjustes(initialPage);
  }

  static void _abrirAjustes(SettingsTabKey initialPage) {
    try {"""),
    ])
    patch("flutter/lib/desktop/pages/desktop_setting_page.dart", [
        ("class DesktopSettingPage extends StatefulWidget {",
         "/// Microgalia: true tras introducir la contrasena de configuracion al abrir Ajustes.\n"
         "bool microgaliaConfigDesbloqueada = false;\n\n"
         "class DesktopSettingPage extends StatefulWidget {"),
        ("  bool locked = bind.mainIsInstalled();",
         "  bool locked = bind.mainIsInstalled() && !microgaliaConfigDesbloqueada;"),
        ("  bool locked = !isWeb && bind.mainIsInstalled();",
         "  bool locked =\n      !isWeb && bind.mainIsInstalled() && !microgaliaConfigDesbloqueada;"),
        ("translate('Unlock with PIN')", "translate('Proteger la configuración con contraseña')"),
    ])
    patch("flutter/lib/common/widgets/dialog.dart", [
        ('title: Text(translate("Set PIN")),',
         'title: Text(translate("Contraseña de configuración")),'),
        ("errorText = translate('Wrong PIN');", "errorText = translate('Contraseña incorrecta');"),
        ("            title: 'PIN',", "            title: 'Contraseña',"),
    ])


def directorio_v5():
    """Revision 5: Directorio como arbol de carpetas cliente / sede / equipos."""
    ab = "flutter/lib/common/widgets/address_book.dart"
    marca = "// ===== Microgalia: arbol de carpetas del Directorio"
    path = os.path.join(ROOT, ab)
    with open(path, "r", encoding="utf-8", newline="") as f:
        text = f.read()
    if marca not in text:
        with open(os.path.join(ROOT, "microgalia", "codigo", "arbol_clientes.dart"),
                  "r", encoding="utf-8") as f:
            extra = f.read()
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text.rstrip("\n") + "\n" + extra)
        print("  modificado:", ab, "(arbol de carpetas)")
    patch(ab, [
        ("import 'dart:math';\n",
         "import 'dart:async';\nimport 'dart:math';\n\nimport 'package:flutter_hbb/models/peer_model.dart';\n"),
        # panel izquierdo (escritorio): mas ancho y con el arbol en lugar de las etiquetas
        ("""              child: Container(
                width: 200,
                height: double.infinity,""",
         """              child: Container(
                width: 300,
                height: double.infinity,"""),
        ("""                      child: Container(
                        width: double.infinity,
                        height: double.infinity,
                        child: _buildTags(),
                      ),""",
         """                      child: Container(
                        width: double.infinity,
                        height: double.infinity,
                        child: const MgArbolClientes(),
                      ),"""),
        # menu: crear carpeta de cliente (un solo nombre, admite espacios)
        ('getEntry(translate("Add Tag"), abAddTag),',
         'getEntry(translate("Add Tag"), mgNuevoCliente),'),
        ("      filterMenuItem(),\n", "      // filterMenuItem(), // Microgalia: no aplica al arbol\n"),
        # "Anadir equipo aqui" desde el arbol abre este mismo formulario
        ("  Widget _buildAddressBookLandscape() {\n",
         "  Widget _buildAddressBookLandscape() {\n    mgAbrirAltaEquipo = addIdToCurrentAb;\n"),
        # formulario de alta: carpeta propuesta + selector con buscador
        ("    var selectedTag = List<dynamic>.empty(growable: true).obs;",
         "    var selectedTag = List<dynamic>.from(mgTomarCarpetaInicial()).obs;"),
        ("""                if (gFFI.abModel.currentAbTags.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      translate('Tags'),""",
         """                Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      translate('Tags'),"""),
        ("""                if (gFFI.abModel.currentAbTags.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      children: tags
                          .map((e) => AddressBookTag(
                              name: e,
                              tags: selectedTag,
                              onTap: () {
                                if (selectedTag.contains(e)) {
                                  selectedTag.remove(e);
                                } else {
                                  selectedTag.add(e);
                                }
                              },
                              showActionMenu: false))
                          .toList(growable: false),
                    ),
                  ),""",
         """                Align(
                    alignment: Alignment.centerLeft,
                    child: MgSelectorCarpeta(seleccion: selectedTag),
                  ),"""),
    ])
    patch("flutter/lib/common/widgets/dialog.dart", [
        ("""            child: Wrap(
              children: tags
                  .map((e) => AddressBookTag(
                      name: e,
                      tags: selectedTag,
                      onTap: () {
                        if (selectedTag.contains(e)) {
                          selectedTag.remove(e);
                        } else {
                          selectedTag.add(e);
                        }
                      },
                      showActionMenu: false))
                  .toList(growable: false),
            ),""",
         """            child: MgSelectorCarpeta(seleccion: selectedTag),"""),
    ])
    # filtro: al elegir un cliente se ven tambien los equipos de sus sedes
    patch("flutter/lib/common/widgets/peers_view.dart", [
        ("        if (!idents.contains(tag)) {",
         "        if (!idents.any((i) => i == tag || i.toString().startsWith('$tag/'))) {"),
        ("        if (idents.contains(tag)) {",
         "        if (idents.any((i) => i == tag || i.toString().startsWith('$tag/'))) {"),
    ])
    patch("src/lang/es.rs", [
        ('("Tags", "Tags"),', '("Tags", "Carpetas"),'),
        ('("Add Tag", "Agregar tag"),', '("Add Tag", "Nueva carpeta de cliente"),'),
        ('("Unselect all tags", "Deseleccionar todos los tags"),',
         '("Unselect all tags", "Ver todos los equipos"),'),
        ('("Edit Tag", "Editar tag"),', '("Edit Tag", "Cambiar carpeta"),'),
        ('("Sort tags", "Ordenar etiquetas"),', '("Sort tags", "Ordenar carpetas"),'),
        ('("Toggle Tags", "Alternar Etiquetas"),', '("Toggle Tags", "Mostrar u ocultar carpetas"),'),
        ('("Untagged", "Sin itiquetar"),', '("Untagged", "Sin cliente"),'),
    ])


def columna_v5():
    """Revision 5: columna izquierda (logo vertical, textos e ID grandes, boton Configuracion)
    y contrasena de un solo uso de 8 caracteres como minimo."""
    patch("libs/hbb_common/src/password_security.rs", [
        ("        6 // default\n", "        8 // Microgalia: minimo 8 caracteres\n"),
    ])
    h = "flutter/lib/desktop/pages/desktop_home_page.dart"
    patch(h, [
        # logo vertical centrado (isotipo + MICROGALIA + Soporte remoto)
        ("""      Align(
        alignment: Alignment.center,
        child: loadLogo(),
      ),""",
         """      Align(
        alignment: Alignment.center,
        child: Image.asset(
            Theme.of(context).brightness == Brightness.dark
                ? 'assets/logo_vertical_dark.png'
                : 'assets/logo_vertical.png',
            width: 150,
            fit: BoxFit.contain),
      ).marginOnly(top: 18, bottom: 2),"""),
        # columna algo mas ancha en la app de tecnico
        ("        width: isIncomingOnly ? 280.0 : 200.0,",
         "        width: isIncomingOnly ? 280.0 : 250.0,"),
        # boton Configuracion abajo (tecnico)
        ("""                Expanded(child: Container())
              ],""",
         """                Expanded(child: Container()),
                if (!isIncomingOnly &&
                    !isOutgoingOnly &&
                    !bind.isDisableSettings())
                  mgBotonConfiguracion(context),
              ],"""),
        # boton Configuracion abajo (equipo instalado; no en soporte rapido)
        ("""    if (isIncomingOnly) {
      children.addAll([
        Divider(),""",
         """    if (isIncomingOnly) {
      children.addAll([
        if (!microgaliaRapido() && !bind.isDisableSettings())
          mgBotonConfiguracion(context),
        Divider(),"""),
        # quitar los tres puntos junto al ID (pasan a ser el boton de abajo)
        ("                        if (!microgaliaRapido()) buildPopupMenu(context)\n",
         # se deja comentada (asi el parche v4 sigue viendo su texto y no falla)
         "//                        if (!microgaliaRapido()) buildPopupMenu(context)\n"),
        # ID mas grande
        ("""      margin: const EdgeInsets.only(left: 20, right: 11),
      height: 57,""",
         """      margin: const EdgeInsets.only(left: 20, right: 11),
      height: 72,"""),
        ("""                        Text(
                          translate("ID"),
                          style: TextStyle(
                              fontSize: 14,""",
         """                        Text(
                          translate("ID"),
                          style: TextStyle(
                              fontSize: 15,"""),
        ("""                        style: TextStyle(
                          fontSize: 22,
                        ),""",
         """                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                        ),"""),
        # contrasena mas grande
        ("""                    translate("One-time Password"),
                    style: TextStyle(
                        fontSize: 14, color: textColor?.withOpacity(0.5)),""",
         """                    translate("One-time Password"),
                    style: TextStyle(
                        fontSize: 15, color: textColor?.withOpacity(0.5)),"""),
        ("                            style: TextStyle(fontSize: 15),\n",
         "                            style: TextStyle(\n                                fontSize: 22, fontWeight: FontWeight.w600),\n"),
        # textos de "Tu escritorio" mas grandes
        ("""                  child: Text(
                    translate("Your Desktop"),
                    style: Theme.of(context).textTheme.titleLarge,""",
         """                  child: Text(
                    translate("Your Desktop"),
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontSize: 21),"""),
        ("""              translate("desk_tip"),
              overflow: TextOverflow.clip,
              style: Theme.of(context).textTheme.bodySmall,""",
         """              translate("desk_tip"),
              overflow: TextOverflow.clip,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontSize: 14),"""),
    ])
    path = os.path.join(ROOT, h)
    with open(path, "r", encoding="utf-8", newline="") as f:
        text = f.read()
    if "Widget mgBotonConfiguracion(" not in text:
        text = text.rstrip("\n") + """

// Microgalia: boton grande de Configuracion al pie de la columna izquierda.
Widget mgBotonConfiguracion(BuildContext context) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
    child: SizedBox(
      width: double.infinity,
      height: 46,
      child: OutlinedButton.icon(
        onPressed: () => DesktopTabPage.onAddSetting(),
        icon: const Icon(Icons.settings, size: 28),
        label: const Text('Configuración', style: TextStyle(fontSize: 16)),
        style: OutlinedButton.styleFrom(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ),
  );
}
"""
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        print("  modificado:", h, "(boton Configuracion)")


def pantallas_v6():
    """Revision 6: pantallas del Soporte rapido (estrecha) y del Equipo (ancha), boton
    "Instalar acceso desatendido", columna del Tecnico, Seguridad estilo Supremo, bloqueo
    de la configuracion al cerrarla y a los 5 minutos, boton "Archivos" y
    "Guardar en el Directorio" desde la sesion remota."""
    import shutil
    shutil.copyfile(os.path.join(ROOT, "microgalia", "codigo", "microgalia_v6.dart"),
                    os.path.join(ROOT, "flutter", "lib", "desktop", "pages", "microgalia_v6.dart"))
    imp_tab = "import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';\n"
    imp_v6 = imp_tab + "import 'package:flutter_hbb/desktop/pages/microgalia_v6.dart';\n"
    h = "flutter/lib/desktop/pages/desktop_home_page.dart"
    patch(h, [
        (imp_tab, imp_v6),
        ("""    final isIncomingOnly = bind.isIncomingOnly();
    return _buildBlock(
        child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildLeftPane(context),
""", """    final isIncomingOnly = bind.isIncomingOnly();
    if (microgaliaRapido()) {
      return _buildBlock(child: const MgPantallaRapido());
    }
    if (microgaliaEquipo()) {
      return _buildBlock(child: const MgPantallaEquipo());
    }
    return _buildBlock(
        child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        bind.isOutgoingOnly()
            ? buildLeftPane(context)
            : mgTemaTecnico(context, buildLeftPane),
"""),
        ("""  _updateWindowSize() {
    RenderObject? renderObject = _childKey.currentContext?.findRenderObject();
""", """  _updateWindowSize() {
    final fijo = mgTamanoFijo();
    if (fijo != null) {
      if (fijo != imcomingOnlyHomeSize) {
        imcomingOnlyHomeSize = fijo;
        windowManager.setSize(getIncomingOnlyHomeSize());
      }
      return;
    }
    RenderObject? renderObject = _childKey.currentContext?.findRenderObject();
"""),
        ("""      buildTip(context),
      if (!isOutgoingOnly) buildIDBoard(context),
""", """      if (!isIncomingOnly && !isOutgoingOnly) mgInsigniaTecnico(),
      if (isIncomingOnly || isOutgoingOnly) buildTip(context),
      if (!isOutgoingOnly) buildIDBoard(context),
"""),
        ("""      if (call.method == kWindowMainWindowOnTop) {
        windowOnTop(null);
      } else if (call.method == kWindowRefreshCurrentUser) {""",
         """      if (call.method == 'mg_guardar_equipo' ||
          call.method == 'mg_sesion_cerrada') {
        mgRecibirEquipo(call.method, call.arguments);
      } else if (call.method == kWindowMainWindowOnTop) {
        windowOnTop(null);
      } else if (call.method == kWindowRefreshCurrentUser) {"""),
    ])
    sp = "flutter/lib/desktop/pages/desktop_setting_page.dart"
    patch(sp, [
        (imp_tab, imp_v6),
        ("""                password(context),
                _Card(title: '2FA', children: [tfa()]),""",
         """                MgSeguridadSupremo(enabled: !locked),
                _Card(title: '2FA', children: [tfa()]),"""),
        ("      if (bind.mainIsInstalled() && !isUnlockPinDisabled()) unlockPin()\n",
         "      // Microgalia: la proteccion se pone en \"Contrasenas y acceso\".\n"
         "      // if (bind.mainIsInstalled() && !isUnlockPinDisabled()) unlockPin()\n"),
        ("""    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _videoConnTimer =""", """    super.initState();
    WidgetsBinding.instance.addObserver(this);
    mgVigilarConfig();
    _videoConnTimer ="""),
        ("""    _videoConnTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    Get.delete<PageController>(tag: _kSettingPageControllerTag);""",
         """    _videoConnTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    mgDejarDeVigilarConfig();
    Get.delete<PageController>(tag: _kSettingPageControllerTag);"""),
    ])
    patch("flutter/lib/desktop/pages/desktop_tab_page.dart", [
        ("""      DesktopTabController tabController = Get.find<DesktopTabController>();
      tabController.add(TabInfo(
          key: kTabLabelSettingPage,""", """      DesktopTabController tabController = Get.find<DesktopTabController>();
      // Sin contrasena de configuracion: se abre sin pedir nada (equipo sin proteger).
      if (bind.mainGetUnlockPin().isEmpty) microgaliaConfigDesbloqueada = true;
      tabController.add(TabInfo(
          key: kTabLabelSettingPage,"""),
    ])
    patch("flutter/lib/common/widgets/dialog.dart", [
        ("""    return CustomAlertDialog(
      content: Row(
        children: [
          Expanded(
              child: PasswordWidget(
            title: 'Contraseña',
            controller: controller,
            errorText: errorText,
            hintText: '',
          ))
        ],
      ).marginOnly(bottom: 12),
      actions: [
        dialogButton(translate("Cancel"), onPressed: close, isOutline: true),
        dialogButton(translate("OK"), onPressed: submit),""",
         """    return CustomAlertDialog(
      title: const Text('Requiere la contraseña de acceso'),
      content: Row(
        children: [
          Expanded(
              child: PasswordWidget(
            title: 'Insertar la contraseña',
            controller: controller,
            errorText: errorText,
            hintText: '',
          ))
        ],
      ).marginOnly(bottom: 12),
      actions: [
        dialogButton(translate("Cancel"), onPressed: close, isOutline: true),
        dialogButton('Desbloquear', onPressed: submit),"""),
    ])
    patch("flutter/lib/desktop/pages/connection_page.dart", [
        ("""                    child: Text(translate("Connect")),
                  ),
                ),
                const SizedBox(width: 8),
""", """                    child: Text(translate("Connect")),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 28.0,
                  child: OutlinedButton.icon(
                    onPressed: () => onConnect(isFileTransfer: true),
                    icon: const Icon(Icons.folder_copy_outlined, size: 16),
                    label: const Text('Archivos'),
                  ),
                ),
                const SizedBox(width: 8),
"""),
    ])
    patch("src/lang/es.rs", [
        ('("Control Remote Desktop", "Controlar escritorio remoto"),',
         '("Control Remote Desktop", "Conectar a un equipo"),'),
    ])
    m = "flutter/lib/models/model.dart"
    patch(m, [
        ("""  void login(String osUsername, String osPassword, SessionID sessionId,
      String password, bool remember) {
    bind.sessionLogin(""", """  void login(String osUsername, String osPassword, SessionID sessionId,
      String password, bool remember) {
    if (password.isNotEmpty) mgContrasenaSesion[sessionId.toString()] = password;
    bind.sessionLogin("""),
    ])
    _anadir(m, "final Map<String, String> mgContrasenaSesion",
            "\n// Microgalia v6: contrasena escrita en cada sesion (solo en memoria de la ventana\n"
            "// remota) para proponerla al guardar el equipo en el Directorio.\n"
            "final Map<String, String> mgContrasenaSesion = {};\n")
    rt = "flutter/lib/desktop/widgets/remote_toolbar.dart"
    patch(rt, [
        ("import '../../common.dart';\n",
         "import '../../common.dart';\nimport 'package:flutter_hbb/utils/multi_window_manager.dart';\n"),
        ("""    final List<Widget> toolbarItems = [];
    toolbarItems.add(_PinMenu(state: widget.state));""",
         """    final List<Widget> toolbarItems = [];
    mgRecordarSesion(widget.id, widget.ffi);
    toolbarItems.add(_PinMenu(state: widget.state));"""),
        ("    toolbarItems.add(_CloseMenu(id: widget.id, ffi: widget.ffi));\n",
         "    toolbarItems.add(_MgGuardarMenu(id: widget.id, ffi: widget.ffi));\n"
         "    toolbarItems.add(_CloseMenu(id: widget.id, ffi: widget.ffi));\n"),
    ])
    _anadir(rt, "class _MgGuardarMenu", r"""
// Microgalia v6: "Guardar en el Directorio" desde la sesion remota. El dialogo se abre
// en la ventana principal, que es la que tiene cargado el Directorio.
final Map<String, Map<String, String>> mgDatosSesion = {};

void mgRecordarSesion(String id, FFI ffi) {
  final h = ffi.ffiModel.pi.hostname;
  if (h.isEmpty) return; // todavia sin conectar
  final d = mgDatosSesion.putIfAbsent(id, () => {});
  d['alias'] = h;
  final p = mgContrasenaSesion[ffi.sessionId.toString()];
  if (p != null && p.isNotEmpty) d['password'] = p;
}

void mgEnviarEquipo(String metodo, String id) {
  final d = mgDatosSesion[id] ?? {};
  rustDeskWinManager.call(
      WindowType.Main,
      metodo,
      jsonEncode({
        'id': id,
        'alias': d['alias'] ?? '',
        'password': d['password'] ?? '',
      }));
}

/// Al cerrar la sesion: si el equipo no esta en el Directorio, se ofrece guardarlo.
void mgSesionCerrada(String id) {
  if (!mgDatosSesion.containsKey(id)) return;
  mgEnviarEquipo('mg_sesion_cerrada', id);
  mgDatosSesion.remove(id);
}

class _MgGuardarMenu extends StatelessWidget {
  final String id;
  final FFI ffi;
  const _MgGuardarMenu({Key? key, required this.id, required this.ffi})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return _IconMenuButton(
      icon: const SizedBox(
        width: _ToolbarTheme.buttonSize,
        height: _ToolbarTheme.buttonSize,
        child: Center(
            child: Icon(Icons.star_border, color: Colors.white, size: 20)),
      ),
      tooltip: 'Guardar en el Directorio',
      onPressed: () {
        mgRecordarSesion(id, ffi);
        if (!mgDatosSesion.containsKey(id)) {
          mgDatosSesion[id] = {};
        }
        mgEnviarEquipo('mg_guardar_equipo', id);
      },
      color: _ToolbarTheme.blueColor,
      hoverColor: _ToolbarTheme.hoverBlueColor,
    );
  }
}
""")
    patch("flutter/lib/desktop/pages/remote_tab_page.dart", [
        ("""  void onRemoveId(String id) async {
    if (tabController.state.value.tabs.isEmpty) {""",
         """  void onRemoveId(String id) async {
    mgSesionCerrada(id);
    if (tabController.state.value.tabs.isEmpty) {"""),
    ])


def _anadir(rel, marca, codigo):
    """Anade codigo al final del archivo si todavia no contiene la marca."""
    path = os.path.join(ROOT, rel)
    with open(path, "r", encoding="utf-8", newline="") as f:
        text = f.read()
    if marca in text:
        return
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(text.rstrip("\n") + "\n" + codigo)
    print("  modificado:", rel, "(anadido)")


def revision_v7():
    """Revision 7/8: inicio de sesion dentro del Directorio, nombre del tecnico (cerrar sesion
    en Configuracion > Cuenta), sin lapiz, servicio que se rearranca solo junto a la contrasena, version visible y libreta compartida
    por defecto."""
    import shutil
    shutil.copyfile(os.path.join(ROOT, "microgalia", "codigo", "microgalia_comun.dart"),
                    os.path.join(ROOT, "flutter", "lib", "common", "widgets", "microgalia_comun.dart"))
    imp_comun = "import 'package:flutter_hbb/common/widgets/microgalia_comun.dart';\n"
    # Directorio: recuadro de inicio de sesion
    patch("flutter/lib/common/widgets/address_book.dart", [
        ("import 'login.dart';\n", "import 'login.dart';\n" + imp_comun),
        ("""          return Center(
              child: ElevatedButton(
                  onPressed: loginDialog, child: Text(translate("Login"))));""",
         """          return const MgLoginDirectorio();"""),
    ])
    # Libreta compartida por defecto al arrancar o iniciar sesion
    patch("flutter/lib/models/ab_model.dart", [
        ("""          listInitialized = true;
          trySetCurrentToLast();
        }""",
         """          listInitialized = true;
          trySetCurrentToLast();
          // Microgalia: abrir siempre la libreta compartida
          if (addressbooks.containsKey('Clientes Microgalia')) {
            await setCurrentName('Clientes Microgalia');
          }
        }"""),
    ])
    imp_v6 = "import 'package:flutter_hbb/desktop/pages/microgalia_v6.dart';\n"
    h = "flutter/lib/desktop/pages/desktop_home_page.dart"
    patch(h, [
        (imp_v6, imp_v6 + imp_comun),
        # sin lapiz (se anade una condicion delante; el parche v4 sigue viendo su texto)
        ("                      if (!bind.isDisableSettings() && !microgaliaRapido())\n                        InkWell(",
         "                      if (kMgMostrarLapiz)\n                      if (!bind.isDisableSettings() && !microgaliaRapido())\n                        InkWell("),
        # servicio detenido desde la bandeja: se vuelve a arrancar al abrir la aplicacion
        ("    Get.put<RxBool>(svcStopped, tag: 'stop-service');\n",
         "    Get.put<RxBool>(svcStopped, tag: 'stop-service');\n    mgArrancarServicioSiParado();\n"),
    ])
    # version a la derecha, a la altura del estado "Listo" (tecnico)
    patch("flutter/lib/desktop/pages/connection_page.dart", [
        ("import '../../common.dart';\n", "import '../../common.dart';\n" + imp_comun),
        ("        if (!isOutgoingOnly) OnlineStatusWidget()\n",
         "        if (!isOutgoingOnly)\n          Row(children: [\n            Expanded(child: OnlineStatusWidget()),\n            mgTextoVersion().marginOnly(right: 16),\n          ])\n"),
    ])
    # Nombre que ve el cliente: el servidor del Directorio no envia el nombre visible, asi
    # que se usa el usuario del tecnico seguido de " · Microgalia" (p. ej. "Kike · Microgalia").
    patch("src/client.rs", [
        ("""                            .or_else(|| x.get("name").and_then(|x| x.as_str()))
                            .map(|x| x.to_owned())""",
         """                            .map(|x| x.to_owned())
                            .or_else(|| {
                                x.get("name")
                                    .and_then(|x| x.as_str())
                                    .filter(|x| !x.trim().is_empty())
                                    .map(|n| format!("{} \\u{b7} Microgalia", n.trim()))
                            })"""),
    ])
    # version en "Acerca de"
    patch("flutter/lib/desktop/pages/desktop_setting_page.dart", [
        (imp_v6, imp_v6 + imp_comun),
        ("Text('${translate('Version')}: $version')",
         "Text('${translate('Version')}: $kMgVersion')"),
    ])


def revision_v8():
    """Revision 8: servicio siempre activo (Reiniciar en vez de Detener, vigilancia cada
    10 s, recuperacion automatica) y contrasena del tecnico para desinstalar."""
    # bandeja: "Reiniciar servicio" en lugar de "Detener servicio" + vigilancia del servicio
    patch("src/tray.rs", [
        ("""        Some(MenuItem::new(translate("Stop service".to_owned()), true, None))""",
         """        Some(MenuItem::new(
            if cfg!(windows) {
                "Reiniciar servicio".to_owned()
            } else {
                translate("Stop service".to_owned())
            },
            true,
            None,
        ))"""),
        ("""                if event.id == quit_i.id() {
                    /* failed in windows""",
         """                if event.id == quit_i.id() && cfg!(windows) {
                    #[cfg(windows)]
                    crate::microgalia::reiniciar_servicio();
                } else if event.id == quit_i.id() {
                    /* failed in windows"""),
        ("""    #[cfg(target_os = "linux")]
    crate::server::check_zombie();

    allow_err!(make_tray());""",
         """    #[cfg(target_os = "linux")]
    crate::server::check_zombie();

    #[cfg(windows)]
    crate::microgalia::vigilar_servicio();
    allow_err!(make_tray());"""),
    ])
    # servicio: reinicio automatico a los 10 s si falla y permiso de inicio/parada para los
    # usuarios (el icono de la bandeja lo rearranca sin pedir administrador)
    patch("src/platform/windows.rs", [
        ("""sc create {app_name} binpath= \\"\\\\\\"{exe}\\\\\\" --service\\" start= auto DisplayName= \\"{app_name} Service\\"
sc start {app_name}
""",
         """sc create {app_name} binpath= \\"\\\\\\"{exe}\\\\\\" --service\\" start= auto DisplayName= \\"{app_name} Service\\"
sc failure {app_name} reset= 86400 actions= restart/10000/restart/10000/restart/10000
sc sdset {app_name} D:(A;;CCLCSWRPWPDTLOCRRC;;;SY)(A;;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;BA)(A;;CCLCSWLOCRRC;;;IU)(A;;CCLCSWLOCRRC;;;SU)(A;;CCLCSWRPWPLOCRRC;;;AU)
sc start {app_name}
"""),
    ])
    # Configuracion > General: sin boton "Detener" (solo "Iniciar" si estuviera parado)
    patch("flutter/lib/desktop/pages/desktop_setting_page.dart", [
        ("""    final hideStopService =
        bind.mainGetBuildinOption(key: kOptionHideStopService) == 'Y';
""",
         """    // Microgalia: el servicio no se puede detener (siempre activo)
    final hideStopService = true ||
        bind.mainGetBuildinOption(key: kOptionHideStopService) == 'Y';
"""),
    ])
    # Sin acceso directo en Inicio de Windows (se podia desactivar desde ahi): en su lugar el
    # propio servicio abre el icono de la bandeja al iniciar sesion. Si el acceso directo
    # existia de una version anterior, se borra.
    startup = '\\"%PROGRAMDATA%\\\\Microsoft\\\\Windows\\\\Start Menu\\\\Programs\\\\Startup\\\\'
    borrar = 'if exist ' + startup + '{app_name} Tray.lnk\\" del /f /q ' + startup + '{app_name} Tray.lnk\\"'
    patch("src/platform/windows.rs", [
        ('copy /Y \\"{tmp_path}\\\\{app_name} Tray.lnk\\" ' + startup + '\\"', borrar + "\nrem microgalia-sin-inicio-1"),
        ('copy /Y \\"%RUSTDESK_OUTPUT_DIR%\\\\{app_name} Tray.lnk\\" ' + startup + '\\"', borrar + "\nrem microgalia-sin-inicio-2"),
    ])
    patch("src/core_main.rs", [
        ("""            #[cfg(windows)]
            crate::privacy_mode::restore_reg_connectivity(true, false);
""",
         """            #[cfg(windows)]
            crate::privacy_mode::restore_reg_connectivity(true, false);
            // Microgalia: el servicio abre el icono de la bandeja (no hay acceso directo en Inicio)
            #[cfg(windows)]
            std::thread::spawn(|| {
                std::thread::sleep(std::time::Duration::from_secs(5));
                if !crate::check_process("--tray", false) {
                    crate::platform::run_as_user(vec!["--tray"]).ok();
                }
            });
            // Microgalia: contrasena permanente gestionada desde el panel (modo Equipo)
            #[cfg(windows)]
            crate::microgalia::sincronizar_clave();
"""),
    ])
    # Configuracion: menu seleccionado en azul claro (el marino no se veia) y boton
    # sol/luna en la cabecera para cambiar entre tema claro y oscuro
    patch("flutter/lib/desktop/pages/desktop_setting_page.dart", [
        ("const Color _accentColor = MyTheme.accent;\n",
         "// Microgalia: azul claro para el menu seleccionado (el azul marino no se ve bien)\n"
         "Color get _accentColor => MyTheme.currentThemeMode() == ThemeMode.dark\n"
         "    ? const Color(0xFF8CC0FF)\n"
         "    : const Color(0xFF2F80ED);\n"),
        ("""      style: const TextStyle(
        color: _accentColor,
        fontSize: _kTitleFontSize,""",
         """      style: TextStyle(
        color: _accentColor,
        fontSize: _kTitleFontSize,"""),
        ("""            child: settingsText,
          ).marginOnly(left: 20, top: 10),
        const Spacer(),
""",
         """            child: settingsText,
          ).marginOnly(left: 20, top: 10),
        const Spacer(),
        if (!isWeb)
          Tooltip(
            message: MyTheme.currentThemeMode() == ThemeMode.dark
                ? 'Ver en claro'
                : 'Ver en oscuro',
            child: IconButton(
              icon: Icon(
                  MyTheme.currentThemeMode() == ThemeMode.dark
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                  color: _accentColor),
              onPressed: () async {
                await MyTheme.changeDarkMode(
                    MyTheme.currentThemeMode() == ThemeMode.dark
                        ? ThemeMode.light
                        : ThemeMode.dark);
                setState(() {});
              },
            ),
          ).marginOnly(right: 8, top: 10),
"""),
    ])
    # desinstalacion ordenada desde el panel: comandos de desinstalacion accesibles
    patch("src/platform/windows.rs", [
        ("pub fn uninstall_me(kill_self: bool) -> ResultType<()> {\n",
         "/// Microgalia: comandos de desinstalacion (orden del panel, ejecutados como SYSTEM).\n"
         "pub fn microgalia_comandos_desinstalar() -> ResultType<String> {\n"
         "    get_uninstall(true, true)\n"
         "}\n\n"
         "pub fn uninstall_me(kill_self: bool) -> ResultType<()> {\n"),
    ])
    # desinstalar desde Windows: pide la contrasena del tecnico (contrasena de configuracion)
    patch("src/core_main.rs", [
        ("""            if args[0] == "--uninstall" {
                if let Err(err) = platform::uninstall_me(true) {""",
         """            if args[0] == "--uninstall" {
                if !crate::microgalia::confirmar_desinstalacion() {
                    return None;
                }
                if let Err(err) = platform::uninstall_me(true) {"""),
    ])


def revision_v9():
    """Revision 9: icono blanco en la bandeja, abrir la ventana existente con doble clic,
    Soporte rapido arranca aunque quedara "servicio detenido" de una instalacion anterior,
    y la desinstalacion borra la configuracion y las contrasenas de todos los usuarios."""
    # Bandeja: en Windows se usa tray-icon.ico (circulo blanco), no el logo de la app.
    patch("src/tray.rs", [
        ("""        let image = load_icon_from_asset()
            .unwrap_or(image::load_from_memory(icon).context("Failed to open icon path")?)
            .into_rgba8();""",
         """        #[cfg(windows)]
        let image = image::load_from_memory(icon).context("Failed to open icon path")?;
        #[cfg(not(windows))]
        let image = load_icon_from_asset()
            .unwrap_or(image::load_from_memory(icon).context("Failed to open icon path")?);
        let image = image.into_rgba8();"""),
    ])
    # La ventana se titula "Microgalia Soporte" (con espacio) y el runner la buscaba por el
    # nombre interno: cada doble clic abria otra copia. Solo para la app instalada.
    patch("flutter/windows/runner/main.cpp", [
        ("""  HWND hwnd = ::FindWindowW(getWindowClassName(), app_name.c_str());
  if (hwnd != NULL) {""",
         """  HWND hwnd = ::FindWindowW(getWindowClassName(), app_name.c_str());
  if (hwnd == NULL) {
    wchar_t mg_exe[MAX_PATH] = {0};
    ::GetModuleFileNameW(NULL, mg_exe, MAX_PATH);
    if (wcsstr(mg_exe, L"\\\\Program Files") != NULL) {
      hwnd = ::FindWindowW(getWindowClassName(), L"Microgalia Soporte");
    }
  }
  if (hwnd != NULL) {"""),
    ])
    # Soporte rapido: ver mgArrancarServicioSiParado en codigo/microgalia_comun.dart
    # Soporte rapido (sin instalar): no se registra en el panel (ni equipo ni registros de
    # conexion). Solo los equipos con acceso desatendido quedan guardados en el servidor.
    patch("src/hbbs_http/sync.rs", [
        ("""                if config::option2bool("stop-service", &Config::get_option("stop-service")) {
                    continue;
                }
                let conns = Connection::alive_conns();""",
         """                if config::option2bool("stop-service", &Config::get_option("stop-service")) {
                    continue;
                }
                #[cfg(windows)]
                if !crate::platform::is_installed() {
                    continue;
                }
                let conns = Connection::alive_conns();"""),
    ])
    patch("src/common.rs", [
        ("""pub fn get_audit_server(api: String, custom: String, typ: String) -> String {
    let url = get_api_server(api, custom);""",
         """pub fn get_audit_server(api: String, custom: String, typ: String) -> String {
    #[cfg(windows)]
    if !crate::platform::is_installed() {
        return "".to_owned();
    }
    let url = get_api_server(api, custom);"""),
    ])
    # Desinstalar: borrar configuracion (ID, claves, contrasenas, registros) de todos los
    # usuarios y del servicio. Vale para Windows, para --uninstall y para la orden del panel.
    reemplazar_si("src/platform/windows.rs", V9_INTERMEDIO, V9_DESINSTALAR)
    patch("src/platform/windows.rs", [
        ("""Startup\\\\{app_name} Tray.lnk\\"
    ",
        before_uninstall=get_before_uninstall(kill_self)?,""",
         V9_DESINSTALAR),
    ])

def revision_v10():
    """Revision 10: el hbbs OSS no hace el intercambio de claves por TCP. Con un tecnico que
    ha iniciado sesion en el panel (hay access_token) el cliente lo esperaba y fallaba con
    "Failed to secure tcp: deadline has elapsed". El hbbs OSS ignora el token, asi que no se
    envia: se conecta igual que sin sesion y el token no viaja sin cifrar."""
    patch("src/client.rs", [
        ("""    )> {
        if config::is_incoming_only() && !is_switch_sides_back(conn_type, &interface).await {""",
         """    )> {
        // microgalia: el hbbs OSS no usa el token ni hace el intercambio de claves.
        let token = "";
        if config::is_incoming_only() && !is_switch_sides_back(conn_type, &interface).await {"""),
        # La conexion directa entre dos NAT asimetricos esperaba 18 s antes de pasar al
        # relay. Si va a funcionar lo hace en 1-2 s: se espera como mucho 4 s.
        ("""            if connect_timeout < MIN {
                connect_timeout = MIN;
            }
        }
        log::info!("peer address: {}, timeout: {}", peer, connect_timeout);""",
         """            if connect_timeout < MIN {
                connect_timeout = MIN;
            }
            // microgalia: no esperar 18 s a la conexion directa antes de usar el relay.
            if connect_timeout > 4000 {
                connect_timeout = 4000;
            }
        }
        log::info!("peer address: {}, timeout: {}", peer, connect_timeout);"""),
    ])
    # Sin ventana de aviso en el equipo del cliente (estilo Supremo): el cliente ya da
    # acceso al comunicar ID y contrasena. Solo aparece si el tecnico abre el chat.
    patch("libs/hbb_common/src/password_security.rs", [
        ("""pub fn hide_cm() -> bool {
    approve_mode() == ApproveMode::Password""",
         """#[allow(unreachable_code)]
pub fn hide_cm() -> bool {
    // microgalia: nunca se muestra la ventana de conexiones en el equipo controlado.
    return true;
    approve_mode() == ApproveMode::Password"""),
    ])
    # Al minimizar la ventana principal (instalado: Tecnico o Equipo) se oculta y queda solo
    # el icono junto al reloj; en la barra de tareas solo quedan las conexiones remotas.
    patch("flutter/lib/desktop/widgets/tabbar_widget.dart", [
        ("""  void onWindowMinimize() {
    stateGlobal.setMinimized(true);
    stateGlobal.setMaximized(false);
    super.onWindowMinimize();
  }""",
         """  void onWindowMinimize() {
    stateGlobal.setMinimized(true);
    stateGlobal.setMaximized(false);
    super.onWindowMinimize();
    // microgalia: la ventana principal minimizada pasa a la bandeja (junto al reloj).
    if (isWindows && isMainWindow && bind.mainIsInstalled()) {
      windowManager.hide();
    }
  }"""),
    ])
    # Bandeja: se leia un solo evento por vuelta (cada 100 ms) y los de mover el raton sobre
    # el icono retrasaban o perdian el clic. Se vacia la cola entera: un clic abre al momento.
    patch("src/tray.rs", [
        ("""        if let Ok(_event) = tray_channel.try_recv() {
            #[cfg(target_os = "windows")]
            match _event {
                TrayEvent::Click {
                    button,
                    button_state,
                    ..
                } => {
                    if button == tray_icon::MouseButton::Left
                        && button_state == tray_icon::MouseButtonState::Up
                    {
                        if last_click.elapsed() < std::time::Duration::from_secs(1) {
                            return;
                        }""",
         """        // microgalia: vaciar la cola de eventos de la bandeja en cada vuelta.
        while let Ok(_event) = tray_channel.try_recv() {
            #[cfg(target_os = "windows")]
            match _event {
                TrayEvent::Click {
                    button,
                    button_state,
                    ..
                } => {
                    if button == tray_icon::MouseButton::Left
                        && button_state == tray_icon::MouseButtonState::Up
                    {
                        if last_click.elapsed() < std::time::Duration::from_secs(1) {
                            continue;
                        }"""),
    ])
    # Instalar el acceso desatendido desde el rapido cierra la sesion: el Tecnico reintenta.
    patch("src/server/connection.rs", [
        ("""        let mut misc = Misc::new();
        if reason.is_empty() {
            misc.set_close_reason("Closed manually by the peer".to_string());""",
         """        let mut misc = Misc::new();
        #[cfg(windows)]
        let reason = match crate::microgalia::motivo_cierre() {
            Some(r) if reason.is_empty() => r,
            _ => reason.to_owned(),
        };
        if reason.is_empty() {
            misc.set_close_reason("Closed manually by the peer".to_string());"""),
    ])

def revision_v11():
    """Revision 11: al volver a la pestana Inicio se cierra la de Configuracion (y la
    proxima vez vuelve a pedir la contrasena de configuracion)."""
    patch("flutter/lib/desktop/pages/desktop_tab_page.dart", [
        ("""          windowManager.setSize(getIncomingOnlySettingsSize());
          setResizable(true);
        }
      };
    }
  }""",
         """          windowManager.setSize(getIncomingOnlySettingsSize());
          setResizable(true);
        }
      };
    }
    // microgalia: al volver a Inicio se cierra la pestana de configuracion.
    if (!bind.isIncomingOnly()) {
      tabController.onSelected = (key) {
        if (key != kTabLabelHomePage) return;
        Future.delayed(const Duration(milliseconds: 150), () {
          final i = tabController.state.value.tabs
              .indexWhere((t) => t.key == kTabLabelSettingPage);
          if (i >= 0) tabController.remove(i);
        });
      };
    }
  }"""),
    ])


def revision_v13():
    """Revision 13: boton Guardar al pie de la columna izquierda de Configuracion.
    Nada se da por bueno hasta pulsarlo (si se sale sin guardar se deshace, tambien al
    arrancar tras un cierre). La ventana principal ya no muestra pestanas."""
    sp = "flutter/lib/desktop/pages/desktop_setting_page.dart"
    reemplazar_si(sp, """                if (!isWeb && !bind.isIncomingOnly())
""", """                if (!isWeb) // microgalia v15: tambien en el Equipo
""")
    patch(sp, [
        ("""                Flexible(child: _listView(tabs: _settingTabs())),
""",
         """                Flexible(child: _listView(tabs: _settingTabs())),
                // microgalia: Salir (sin guardar) y Guardar; los dos vuelven a Inicio.
                if (!isWeb) // microgalia v15: tambien en el Equipo
                  Row(children: [
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: OutlinedButton(
                          // Deshace lo cambiado (si algo) y vuelve a Inicio.
                          onPressed: mgSalirConfig,
                          child: const Text('Salir'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: ElevatedButton(
                          // Aplica las contrasenas, da por buenos los cambios y vuelve a Inicio.
                          onPressed: mgGuardarConfig,
                          child: const Text('Guardar'),
                        ),
                      ),
                    ),
                  ]).marginOnly(left: 12, right: 12, bottom: 16, top: 8),
"""),
    ])
    # Las conexiones se abren por defecto en "Escala adaptativa" (la imagen se ajusta a
    # la ventana). Si se cambia en una conexion o en los ajustes, se respeta.
    patch("libs/hbb_common/src/config.rs", [
        ("""            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            keys::OPTION_VIEW_STYLE => self.get_string(key, "original", vec!["adaptive"]),""",
         """            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            keys::OPTION_VIEW_STYLE => self.get_string(key, "adaptive", vec!["original"]),"""),
    ])
    # Boton "Instalar acceso desatendido" en la barra de la sesion del Tecnico (solo si el
    # equipo remoto es Windows sin instalar, es decir, un Soporte rapido). Durante la
    # conexion la ventana del rapido queda oscurecida y no se puede pulsar su boton.
    patch("src/server/connection.rs", [
        ("""                    Some(misc::Union::ChatMessage(c)) => {
                        self.send_to_cm(ipc::Data::ChatMessage { text: c.text });
                        self.chat_unanswered = true;
                        self.update_auto_disconnect_timer();
                    }""",
         """                    Some(misc::Union::ChatMessage(c)) => {
                        // microgalia: orden del tecnico para instalar el acceso desatendido.
                        #[cfg(windows)]
                        let es_orden = crate::microgalia::orden_remota(&c.text, self.keyboard);
                        #[cfg(not(windows))]
                        let es_orden = false;
                        if !es_orden {
                            self.send_to_cm(ipc::Data::ChatMessage { text: c.text });
                            self.chat_unanswered = true;
                            self.update_auto_disconnect_timer();
                        }
                    }"""),
    ])
    rt = "flutter/lib/desktop/widgets/remote_toolbar.dart"
    patch(rt, [
        ("""    toolbarItems.add(_MgGuardarMenu(id: widget.id, ffi: widget.ffi));
""",
         """    toolbarItems.add(_MgDesatendidoMenu(ffi: widget.ffi));
    toolbarItems.add(_MgGuardarMenu(id: widget.id, ffi: widget.ffi));
"""),
    ])
    _anadir(rt, "class _MgDesatendidoMenu", r"""
// Microgalia v13: instalar el acceso desatendido en un Soporte rapido desde la sesion.
const String kMgOrdenDesatendido = '\u0001microgalia:instalar-desatendido';

class _MgDesatendidoMenu extends StatelessWidget {
  final FFI ffi;
  const _MgDesatendidoMenu({Key? key, required this.ffi}) : super(key: key);

  void _confirmar() {
    ffi.dialogManager.show((setState, close, context) {
      submit() {
        close();
        bind.sessionSendChat(sessionId: ffi.sessionId, text: kMgOrdenDesatendido);
        showToast('Instalando el acceso desatendido…');
      }

      return CustomAlertDialog(
        title: const Text('Instalar acceso desatendido'),
        content: const SizedBox(
          width: 400,
          child: Text('Se instalará el acceso desatendido en este equipo. La '
              'contraseña actual quedará como permanente (se cambia después desde '
              'el panel).\n\nLa conexión se cortará unos segundos y se volverá a '
              'conectar sola. Si Windows pide permiso de administrador, la pantalla '
              'se verá negra: el cliente tiene que pulsar "Sí".'),
        ),
        actions: [
          dialogButton('Cancelar', onPressed: close, isOutline: true),
          dialogButton('Instalar', onPressed: submit),
        ],
        onSubmit: submit,
        onCancel: close,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final pi = ffi.ffiModel.pi;
      // Solo en equipos Windows sin instalar (Soporte rapido).
      if (!pi.isSet.value || pi.isInstalled) return const Offstage();
      return _IconMenuButton(
        icon: const SizedBox(
          width: _ToolbarTheme.buttonSize,
          height: _ToolbarTheme.buttonSize,
          child: Center(
              child: Icon(Icons.install_desktop, color: Colors.white, size: 20)),
        ),
        tooltip: 'Instalar acceso desatendido',
        onPressed: _confirmar,
        color: _ToolbarTheme.blueColor,
        hoverColor: _ToolbarTheme.hoverBlueColor,
      );
    });
  }
}
""")
    # Barra de la sesion remota al estilo Supremo: blanca, iconos con texto, siempre fija
    # (sin chincheta) y botones: Gestor de archivos, Chat, Control, Pantalla completa,
    # Monitores, Visualizacion, Teclado, Directorio, Desatendido, Desconectar.
    patch(rt, [
        ("""    _pin = RxBool(false);
    final s = bind.getLocalFlutterOption(k: kOptionRemoteMenubarState);""",
         """    _pin = RxBool(true); // microgalia: barra siempre fija
    final s = bind.getLocalFlutterOption(k: kOptionRemoteMenubarState);"""),
        ("""        _pin = RxBool(m['pin'] ?? false);""",
         """        _pin = RxBool(true); // microgalia: sin chincheta, siempre fija"""),
        ("""    return Obx(
      () => _IconMenuButton(
        assetName: state.pin ? "assets/pinned.svg" : "assets/unpinned.svg",""",
         """    if (kMgChatDirecto) return const Offstage(); // microgalia: sin chincheta
    return Obx(
      () => _IconMenuButton(
        assetName: state.pin ? "assets/pinned.svg" : "assets/unpinned.svg","""),
        ("""    mgRecordarSesion(widget.id, widget.ffi);
    toolbarItems.add(_PinMenu(state: widget.state));
""",
         """    mgRecordarSesion(widget.id, widget.ffi);
    toolbarItems.add(_PinMenu(state: widget.state));
    // microgalia: estilo Supremo (sin chincheta); primero archivos y chat.
    if (widget.ffi.connType == ConnType.defaultConn) {
      toolbarItems.add(_MgArchivosMenu(id: widget.id, ffi: widget.ffi));
    }
    toolbarItems.add(_ChatMenu(id: widget.id, ffi: widget.ffi));
"""),
        ("""    if (!isWebDesktop) {
      toolbarItems.add(_MobileActionMenu(ffi: widget.ffi));
    }
""", """    // microgalia: sin acciones de movil.
"""),
        ("""    toolbarItems
        .add(_ControlMenu(id: widget.id, ffi: widget.ffi, state: widget.state));
    toolbarItems.add(_DisplayMenu(""",
         """    toolbarItems
        .add(_ControlMenu(id: widget.id, ffi: widget.ffi, state: widget.state));
    toolbarItems.add(_MgPantallaCompletaMenu(setFullscreen: _setFullscreen));
    toolbarItems.add(_DisplayMenu("""),
        ("""    toolbarItems.add(_ChatMenu(id: widget.id, ffi: widget.ffi));
    if (!isWeb) {
      toolbarItems.add(_VoiceCallMenu(id: widget.id, ffi: widget.ffi));
    }
    if (!isWeb) toolbarItems.add(_RecordMenu());
""", """    // microgalia: sin llamada de voz ni grabacion; el chat va al principio.
"""),
        ("""      color: Theme.of(context)
          .menuBarTheme
          .style
          ?.backgroundColor
          ?.resolve(MaterialState.values.toSet()),
      child: SingleChildScrollView(
        scrollDirection: innerAxis,""",
         """      color: Colors.white, // microgalia: barra blanca estilo Supremo
      child: SingleChildScrollView(
        scrollDirection: innerAxis,"""),
        # Chat directo (sin submenu de llamada de voz)
        ("""    if (isWeb) {
      return buildTextChatButton();
    } else {
      return _IconSubmenuButton(
          tooltip: 'Chat',""",
         """    if (isWeb || kMgChatDirecto) {
      return buildTextChatButton();
    } else {
      return _IconSubmenuButton(
          tooltip: 'Chat',"""),
        # Botones con texto al lado del icono
        ("""    var button = SizedBox(
      width: widget.width ?? _ToolbarTheme.buttonSize,
      height: _ToolbarTheme.buttonSize,
      child: MenuItemButton(""",
         """    final etiqueta = mgEtiquetaBarra(widget.tooltip);
    var button = SizedBox(
      width: etiqueta != null ? null : (widget.width ?? _ToolbarTheme.buttonSize),
      height: _ToolbarTheme.buttonSize,
      child: MenuItemButton("""),
        ("""                    decoration: BoxDecoration(
                      borderRadius:
                          BorderRadius.circular(_ToolbarTheme.iconRadius),
                      color: hover ? widget.hoverColor : widget.color,
                    ),
                    child: icon)),
          )),
    ).marginSymmetric(
        horizontal: widget.hMargin ?? _ToolbarTheme.buttonHMargin,""",
         """                    decoration: BoxDecoration(
                      borderRadius:
                          BorderRadius.circular(_ToolbarTheme.iconRadius),
                      color: etiqueta != null
                          ? (hover ? kMgBarraHover : Colors.transparent)
                          : (hover ? widget.hoverColor : widget.color),
                    ),
                    child: etiqueta != null
                        ? mgBotonConTexto(icon, etiqueta, widget.tooltip)
                        : icon)),
          )),
    ).marginSymmetric(
        horizontal: widget.hMargin ?? _ToolbarTheme.buttonHMargin,"""),
        ("""    final button = SizedBox(
        width: widget.width ?? _ToolbarTheme.buttonSize,
        height: _ToolbarTheme.buttonSize,
        child: SubmenuButton(""",
         """    final etiqueta = mgEtiquetaBarra(widget.tooltip);
    final button = SizedBox(
        width: etiqueta != null ? null : (widget.width ?? _ToolbarTheme.buttonSize),
        height: _ToolbarTheme.buttonSize,
        child: SubmenuButton("""),
        ("""                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(_ToolbarTheme.iconRadius),
                          color: hover ? widget.hoverColor : widget.color,
                        ),
                        child: icon))),
            menuChildren: widget""",
         """                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(_ToolbarTheme.iconRadius),
                          color: etiqueta != null
                              ? (hover ? kMgBarraHover : Colors.transparent)
                              : (hover ? widget.hoverColor : widget.color),
                        ),
                        child: etiqueta != null
                            ? mgBotonConTexto(icon, etiqueta, widget.tooltip)
                            : icon))),
            menuChildren: widget"""),
    ])
    _anadir(rt, "class _MgArchivosMenu", r"""
// Microgalia v13: barra de la sesion al estilo Supremo (iconos con texto).
const bool kMgChatDirecto = true;
const Color kMgBarraTexto = Color(0xFF1F2A44);
const Color kMgBarraHover = Color(0x14000000);

String? mgEtiquetaBarra(String tooltip) => const {
      'Gestor de archivos': 'Gestor de archivos',
      'Text chat': 'Chat',
      'Control Actions': 'Control',
      'Pantalla completa': 'Pantalla completa',
      'Salir de pantalla completa': 'Salir de pantalla completa',
      'Select Monitor': 'Monitores',
      'Display Settings': 'Visualización',
      'Keyboard Settings': 'Teclado',
      'Guardar en el Directorio': 'Directorio',
      'Instalar acceso desatendido': 'Desatendido',
      'Close': 'Desconectar',
    }[tooltip];

Widget mgBotonConTexto(Widget icono, String etiqueta, String tooltip) {
  final color = tooltip == 'Close' ? Colors.red : kMgBarraTexto;
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
          width: 22,
          height: 22,
          child: ColorFiltered(
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
              child: icono)),
      const SizedBox(width: 6),
      Text(etiqueta,
          style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w500, color: color)),
    ]),
  );
}

class _MgArchivosMenu extends StatelessWidget {
  final String id;
  final FFI ffi;
  const _MgArchivosMenu({Key? key, required this.id, required this.ffi})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return _IconMenuButton(
      icon: const Icon(Icons.folder_outlined, color: Colors.white, size: 20),
      tooltip: 'Gestor de archivos',
      onPressed: () => connect(context, id,
          isFileTransfer: true,
          connToken: bind.sessionGetConnToken(sessionId: ffi.sessionId),
          loginMethod: bind.sessionGetCommonSync(
                  sessionId: ffi.sessionId, key: 'login_method', param: '') ??
              ''),
      color: _ToolbarTheme.blueColor,
      hoverColor: _ToolbarTheme.hoverBlueColor,
    );
  }
}

class _MgPantallaCompletaMenu extends StatelessWidget {
  final Function(bool) setFullscreen;
  const _MgPantallaCompletaMenu({Key? key, required this.setFullscreen})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final completa = stateGlobal.fullscreen.isTrue;
      return _IconMenuButton(
        icon: Icon(completa ? Icons.fullscreen_exit : Icons.open_in_full,
            color: Colors.white, size: 20),
        tooltip: completa ? 'Salir de pantalla completa' : 'Pantalla completa',
        onPressed: () => setFullscreen(!completa),
        color: _ToolbarTheme.blueColor,
        hoverColor: _ToolbarTheme.hoverBlueColor,
      );
    });
  }
}
""")
    # Soporte rapido: (1) al entrar el tecnico se piden los permisos elevados (servicio
    # portable, como "Solicitar elevacion") y se quedan puestos mientras este abierto;
    # (2) se recuerda la contrasena temporal con la que entro (RustDesk la cambia al
    # entrar); (3) si el cliente cierra el rapido, el Tecnico recibe un aviso y no reintenta.
    patch("src/server/connection.rs", [
        ("""        password::update_temporary_password();
        // Releases the budget `check_id_whitelist` charges against this address""",
         """        // microgalia: la contrasena con la que entro el tecnico (queda como permanente
        // si instala el acceso desatendido).
        #[cfg(windows)]
        crate::microgalia::recordar_temporal(&password::temporary_password());
        password::update_temporary_password();
        // microgalia: Soporte rapido con permisos elevados desde la primera conexion.
        #[cfg(windows)]
        if self.file_transfer.is_none()
            && !self.is_port_forward()
            && !self.view_camera
            && !self.terminal
            && !crate::platform::is_installed()
            && !portable_client::running()
            && !crate::platform::is_elevated(None).unwrap_or(false)
        {
            std::thread::spawn(|| {
                if let Err(e) =
                    portable_client::start_portable_service(portable_client::StartPara::Direct)
                {
                    log::warn!("microgalia: sin permisos elevados: {:?}", e);
                }
            });
        }
        // Releases the budget `check_id_whitelist` charges against this address"""),
        ("""                        ipc::Data::CmErr(e) => {
                            if e != "expected" {
                                // cm closed before connection""",
         """                        ipc::Data::CmErr(e) => {
                            if e != "expected" {
                                // microgalia: el cliente ha cerrado el Soporte rapido: aviso
                                // sin reintentos (salvo si se esta instalando el desatendido).
                                #[cfg(windows)]
                                if !crate::platform::is_installed() {
                                    let motivo = crate::microgalia::motivo_cierre()
                                        .unwrap_or_else(|| crate::microgalia::CIERRE_RAPIDO.to_owned());
                                    conn.send_close_reason_no_retry(&motivo).await;
                                }
                                // cm closed before connection"""),
    ])
    patch("src/client.rs", [
        ("""                && !text.to_lowercase().contains("manually")
                && !text.to_lowercase().contains("restricted")""",
         """                && !text.to_lowercase().contains("manually")
                && !text.to_lowercase().contains("ha cerrado el soporte")
                && !text.to_lowercase().contains("restricted")"""),
    ])
    # Funcion para que la interfaz deje las contrasenas cifradas para el panel.
    patch("src/flutter_ffi.rs", [
        ("""pub fn main_set_unlock_pin(pin: String) -> SyncReturn<String> {
    SyncReturn(set_unlock_pin(pin))
}
""",
         """pub fn main_set_unlock_pin(pin: String) -> SyncReturn<String> {
    SyncReturn(set_unlock_pin(pin))
}

// microgalia: contrasenas guardadas en la configuracion, cifradas para el panel.
pub fn main_microgalia_informar(acceso: String, config: String) -> SyncReturn<bool> {
    #[cfg(windows)]
    return SyncReturn(crate::microgalia::informar_claves(&acceso, &config));
    #[cfg(not(windows))]
    {
        let _ = (acceso, config);
        SyncReturn(false)
    }
}
"""),
    ])
    # Al arrancar: deshacer una configuracion que quedo abierta sin guardar.
    patch("flutter/lib/desktop/pages/desktop_tab_page.dart", [
        ("""import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
""",
         """import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/microgalia_v6.dart';
"""),
        ("""  void initState() {
    super.initState();
    // HardwareKeyboard.instance.addHandler(_handleKeyEvent);""",
         """  void initState() {
    super.initState();
    // microgalia: deshacer una configuracion que quedo abierta sin pulsar Guardar.
    mgRestaurarAjustesPendientes();
    // HardwareKeyboard.instance.addHandler(_handleKeyEvent);"""),
    ])
    # Sin pestanas en la ventana principal (solo la barra con el logo y los botones de
    # ventana); las ventanas de conexion remota conservan las suyas.
    patch("flutter/lib/desktop/widgets/tabbar_widget.dart", [
        ("""                            child: _ListView(
                              controller: controller,""",
         """                            // microgalia: la ventana principal no muestra pestanas.
                            child: controller.tabType == DesktopTabType.main
                                ? const SizedBox.shrink()
                                : _ListView(
                              controller: controller,"""),
    ])


def revision_v14():
    """Revision 14: (1) el borrado de datos de la v9 pasa a microgalia_borrar_datos() y solo
    se usa al desinstalar. (2) Ventana del Tecnico de al menos 1000x720 (cabe el inicio de
    sesion del Directorio). (3) Columna de Configuracion mas ancha (Guardar en una linea).
    (4) Barra de la sesion blanca tambien con el tema oscuro (el MenuBar pintaba el fondo
    del tema encima)."""
    _anadir("src/platform/windows.rs", "fn microgalia_borrar_datos()", """
/// Microgalia: borra la configuracion de todos los usuarios (solo al desinstalar).
fn microgalia_borrar_datos() -> String {
    let app_name = crate::get_app_name();
    format!(
        "rem microgalia-borrar-datos
    for /d %%U in (\\"%SystemDrive%\\\\Users\\\\*\\") do if exist \\"%%U\\\\AppData\\\\Roaming\\\\{app_name}\\" rd /s /q \\"%%U\\\\AppData\\\\Roaming\\\\{app_name}\\"
    if exist \\"%WINDIR%\\\\System32\\\\config\\\\systemprofile\\\\AppData\\\\Roaming\\\\{app_name}\\" rd /s /q \\"%WINDIR%\\\\System32\\\\config\\\\systemprofile\\\\AppData\\\\Roaming\\\\{app_name}\\"
    if exist \\"%WINDIR%\\\\ServiceProfiles\\\\LocalService\\\\AppData\\\\Roaming\\\\{app_name}\\" rd /s /q \\"%WINDIR%\\\\ServiceProfiles\\\\LocalService\\\\AppData\\\\Roaming\\\\{app_name}\\""
    )
}
""")
    patch("flutter/lib/main.dart", [
        ("""    await restoreWindowPosition(WindowType.Main);
""",
         """    await restoreWindowPosition(WindowType.Main);
    // microgalia v14: la ventana del Tecnico no baja de 1000x720 (cabe el Directorio).
    if (!bind.isIncomingOnly()) {
      const minimo = Size(1000, 720);
      await windowManager.setMinimumSize(minimo);
      final actual = await windowManager.getSize();
      if (actual.width < minimo.width || actual.height < minimo.height) {
        await windowManager.setSize(Size(
            actual.width < minimo.width ? minimo.width : actual.width,
            actual.height < minimo.height ? minimo.height : actual.height));
        await windowManager.center();
      }
    }
"""),
    ])
    patch("flutter/lib/desktop/pages/desktop_setting_page.dart", [
        ("const double _kTabWidth = 200;",
         "const double _kTabWidth = 240; // microgalia v14: caben Salir y Guardar"),
    ])
    patch("flutter/lib/desktop/widgets/remote_toolbar.dart", [
        ("""              backgroundColor:
                  Theme.of(context).menuBarTheme.style?.backgroundColor)),""",
         """              // microgalia v14: blanco tambien con el tema oscuro.
              backgroundColor: const MaterialStatePropertyAll(Colors.white))),"""),
    ])


def revision_v15():
    """Revision 15: (1) la contrasena temporal que queda como permanente al instalar el
    desatendido se anota cuando el tecnico entra CON ella (validate_password), no tras
    cualquier entrada: las ventanas de Chat o Archivos entran por la sesion ya abierta y la
    v13 anotaba entonces la temporal ya cambiada ("Contrasena incorrecta" al reconectar).
    (2) Boton Ctrl+Alt+Supr en la barra (equipos Windows, con teclado). (3) Guardar y
    Salir tambien en la configuracion del Equipo (en la revision 13, que es donde estan):
    desde la v13 la seccion Seguridad no tiene Guardar propio y el Equipo no podia guardar."""
    patch("src/server/connection.rs", [
        ("""            if self.validate_password_plain(&password) {
                self.set_conn_audit_primary_auth(ConnAuditPrimaryAuth::TemporaryPassword);
""",
         """            if self.validate_password_plain(&password) {
                // microgalia v15: es la que queda como permanente si se instala el desatendido.
                #[cfg(windows)]
                crate::microgalia::temporal_aceptada(&password);
                self.set_conn_audit_primary_auth(ConnAuditPrimaryAuth::TemporaryPassword);
"""),
    ])
    tb = "flutter/lib/desktop/widgets/remote_toolbar.dart"
    patch(tb, [
        ("""    toolbarItems
        .add(_ControlMenu(id: widget.id, ffi: widget.ffi, state: widget.state));
    toolbarItems.add(_MgPantallaCompletaMenu""",
         """    toolbarItems.add(_MgCtrlAltSuprMenu(ffi: widget.ffi)); // microgalia v15
    toolbarItems
        .add(_ControlMenu(id: widget.id, ffi: widget.ffi, state: widget.state));
    toolbarItems.add(_MgPantallaCompletaMenu"""),
        ("""      'Close': 'Desconectar',
    }[tooltip];""",
         """      'Ctrl + Alt + Supr': 'Ctrl+Alt+Supr',
      'Close': 'Desconectar',
    }[tooltip];"""),
    ])
    _anadir(tb, "class _MgCtrlAltSuprMenu", """
// Microgalia v15: Ctrl+Alt+Supr a la vista (inicio de sesion en Windows / Windows Server).
class _MgCtrlAltSuprMenu extends StatelessWidget {
  final FFI ffi;
  const _MgCtrlAltSuprMenu({Key? key, required this.ffi}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final pi = ffi.ffiModel.pi;
      if (!pi.isSet.value ||
          pi.platform != kPeerPlatformWindows ||
          ffi.ffiModel.viewOnly ||
          !ffi.ffiModel.keyboard) {
        return const Offstage();
      }
      return _IconMenuButton(
        icon: const SizedBox(
          width: _ToolbarTheme.buttonSize,
          height: _ToolbarTheme.buttonSize,
          child: Center(
              child: Icon(Icons.keyboard_alt_outlined,
                  color: Colors.white, size: 20)),
        ),
        tooltip: 'Ctrl + Alt + Supr',
        onPressed: () => bind.sessionCtrlAltDel(sessionId: ffi.sessionId),
        color: _ToolbarTheme.blueColor,
        hoverColor: _ToolbarTheme.hoverBlueColor,
      );
    });
  }
}
""")


def main():
    print("Aplicando marca", DISPLAY)
    core()
    windows()
    flutter_ui()
    android()
    macos()
    modos_v4()
    directorio_v5()
    columna_v5()
    pantallas_v6()
    revision_v7()
    revision_v8()
    revision_v9()
    revision_v10()
    revision_v11()
    revision_v13()
    revision_v14()
    revision_v15()
    workflows()
    if errors:
        print("\nERRORES (revisar, posible cambio de version de RustDesk):")
        for e in errors:
            print(" -", e)
        sys.exit(1)
    print("Marca aplicada correctamente.")


if __name__ == "__main__":
    main()
