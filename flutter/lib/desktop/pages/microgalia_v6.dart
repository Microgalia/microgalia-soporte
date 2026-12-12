// Microgalia Soporte - revision 6 (ampliado en la 7).
// Pantallas propias del Soporte rapido (atendido, estrecho) y del Equipo de mantenimiento
// (desatendido, ancho), columna del Tecnico, pantalla de Seguridad estilo Supremo,
// bloqueo de la configuracion por inactividad y "Guardar en el Directorio".
// Lo copia microgalia/aplicar_marca.py a flutter/lib/desktop/pages/microgalia_v6.dart.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/address_book.dart';
import 'package:flutter_hbb/common/widgets/microgalia_comun.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

const Color kMgNavy = Color(0xFF0D2B52);
const Color kMgCian = Color(0xFF00A0DC);
const Color kMgVerde = Color(0xFF1E8C50);
const Color kMgNaranja = Color(0xFFD67814);
const Color kMgMorado = Color(0xFF6E3CAA);
const String kMgLibreta = 'Clientes Microgalia';
const String kMgArgDesatendido = '--microgalia-desatendido';

/// Equipo de mantenimiento: instalado y "solo entrante".
bool microgaliaEquipo() => bind.isIncomingOnly() && bind.mainIsInstalled();

/// Tamano fijo de la ventana principal (solo entrante). null = tamano normal.
Size? mgTamanoFijo() {
  if (!bind.isIncomingOnly()) return null;
  return microgaliaRapido() ? const Size(340, 590) : const Size(680, 520);
}

// ------------------------------------------------------------------ piezas comunes
Widget _mgInsignia(String texto, Color fondo, Color color, {double tam = 13}) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
          color: fondo, borderRadius: BorderRadius.circular(14)),
      child: Text(texto,
          style: TextStyle(
              fontSize: tam,
              fontWeight: FontWeight.bold,
              color: color,
              letterSpacing: 0.3)),
    );

void _mgCopiar(String texto) {
  Clipboard.setData(ClipboardData(text: texto.replaceAll(' ', '')));
  showToast(translate('Copied'));
}

bool _mgMostrarTemporal(ServerModel m) =>
    m.approveMode != 'click' && m.verificationMethod != kUsePermanentPassword;

Widget _mgValor(TextEditingController c, TextStyle estilo, {bool oculto = false}) =>
    ValueListenableBuilder<TextEditingValue>(
      valueListenable: c,
      builder: (_, v, __) => Text(oculto ? '-' : v.text,
          style: estilo, maxLines: 1, overflow: TextOverflow.ellipsis),
    );

/// Campo de la pantalla estrecha: etiqueta encima y capsula con el valor.
Widget _mgCampoEstrecho(BuildContext context,
    {required String etiqueta,
    required TextEditingController ctrl,
    required Color color,
    required IconData icono,
    required String ayuda,
    required VoidCallback? accion,
    bool oculto = false}) {
  final borde = Theme.of(context).dividerColor;
  return Padding(
    padding: const EdgeInsets.fromLTRB(26, 0, 26, 10),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(etiqueta, style: TextStyle(fontSize: 14, color: color))
          .marginOnly(left: 4, bottom: 4),
      Container(
        height: 46,
        padding: const EdgeInsets.only(left: 20, right: 8),
        decoration: BoxDecoration(
            border: Border.all(color: borde, width: 1.5),
            borderRadius: BorderRadius.circular(23)),
        child: Row(children: [
          Expanded(
              child: _mgValor(ctrl,
                  const TextStyle(fontSize: 23, fontWeight: FontWeight.w600),
                  oculto: oculto)),
          if (accion != null)
            IconButton(
                tooltip: ayuda,
                onPressed: accion,
                icon: Icon(icono, size: 20, color: Colors.grey)),
        ]),
      ),
    ]),
  );
}

/// Campo de la pantalla ancha: capsula con etiqueta y valor, accion a la derecha.
Widget _mgCampoAncho(BuildContext context,
    {required String etiqueta,
    required TextEditingController ctrl,
    required Color color,
    required IconData icono,
    required String ayuda,
    required VoidCallback? accion,
    bool oculto = false}) {
  final borde = Theme.of(context).dividerColor;
  return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
    const SizedBox(width: 44),
    Container(
      width: 320,
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
          border: Border.all(color: borde, width: 1.5),
          borderRadius: BorderRadius.circular(23)),
      child: Row(children: [
        Text(etiqueta, style: TextStyle(fontSize: 17, color: color)),
        const Spacer(),
        _mgValor(ctrl, const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
            oculto: oculto),
      ]),
    ),
    SizedBox(
      width: 44,
      child: accion == null
          ? null
          : IconButton(
              tooltip: ayuda,
              onPressed: accion,
              icon: Icon(icono, size: 20, color: Colors.grey)),
    ),
  ]).marginOnly(bottom: 10);
}

// ------------------------------------------------------------------ Soporte rapido
class MgPantallaRapido extends StatelessWidget {
  const MgPantallaRapido({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final sub = Theme.of(context).textTheme.bodyMedium?.color?.withOpacity(0.65);
    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Consumer<ServerModel>(builder: (context, model, _) {
        final temporal = _mgMostrarTemporal(model);
        return Container(
          width: 340,
          height: 590,
          color: Theme.of(context).colorScheme.background,
          child: Column(children: [
            Container(height: 6, color: kMgCian),
            const SizedBox(height: 14),
            Image.asset(
                oscuro
                    ? 'assets/logo_vertical_dark.png'
                    : 'assets/logo_vertical.png',
                width: 150),
            const SizedBox(height: 8),
            _mgInsignia('SOPORTE PUNTUAL', kMgCian.withOpacity(0.13), kMgCian),
            const SizedBox(height: 14),
            Text('Permitir el acceso remoto',
                style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: oscuro ? Colors.white : kMgNavy)),
            const SizedBox(height: 6),
            Text('Comunica tu ID y contraseña\nal técnico de Microgalia',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: sub)),
            const SizedBox(height: 12),
            _mgCampoEstrecho(context,
                etiqueta: 'Tu ID',
                ctrl: model.serverId,
                color: kMgCian,
                icono: Icons.copy,
                ayuda: 'Copiar',
                accion: () => _mgCopiar(model.serverId.text)),
            _mgCampoEstrecho(context,
                etiqueta: 'Contraseña',
                ctrl: model.serverPasswd,
                color: kMgCian,
                icono: Icons.refresh,
                ayuda: translate('Refresh Password'),
                oculto: !temporal,
                accion: temporal ? () => bind.mainUpdateTemporaryPassword() : null),
            const SizedBox(height: 8),
            // v13: el acceso desatendido lo instala el tecnico desde la barra de la sesion.
            const Spacer(),
            Row(children: [
              const Expanded(child: MgEstadoRapido()),
              mgTextoVersion(color: sub),
            ]),
          ]),
        );
      }),
    );
  }
}

void mgInstalarDesatendido() {
  gFFI.dialogManager.show((setState, close, context) {
    submit() async {
      close();
      try {
        await bind.mainSetOption(
            key: 'microgalia-instalando',
            value: '${DateTime.now().millisecondsSinceEpoch ~/ 1000}');
        // La contrasena temporal que ya tiene el tecnico sigue valiendo tras instalar.
        final temporal = await bind.mainGetTemporaryPassword();
        await Process.start(Platform.resolvedExecutable,
            [kMgArgDesatendido, if (temporal.isNotEmpty) temporal],
            mode: ProcessStartMode.detached);
        showToast('Instalando el acceso desatendido…');
      } catch (e) {
        debugPrint('microgalia: $e');
        showToast('No se ha podido iniciar la instalación');
      }
    }

    return CustomAlertDialog(
      title: const Text('Instalar acceso desatendido'),
      content: const SizedBox(
        width: 380,
        child: Text(
            'Microgalia podrá conectarse a este equipo sin que tenga que '
            'aceptar cada vez.\n\nWindows le pedirá permiso de administrador. '
            'Puede desinstalarlo cuando quiera desde "Agregar o quitar programas".'),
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

// ------------------------------------------------------------------ Equipo
class MgPantallaEquipo extends StatefulWidget {
  const MgPantallaEquipo({Key? key}) : super(key: key);

  @override
  State<MgPantallaEquipo> createState() => _MgPantallaEquipoState();
}

class _MgPantallaEquipoState extends State<MgPantallaEquipo> {
  Timer? _t;
  bool _protegida = false;

  @override
  void initState() {
    super.initState();
    _leer();
    _t = Timer.periodic(const Duration(seconds: 3), (_) => _leer());
  }

  void _leer() {
    final p = bind.mainGetUnlockPin().isNotEmpty;
    if (p != _protegida && mounted) setState(() => _protegida = p);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final sub = Theme.of(context).textTheme.bodyMedium?.color?.withOpacity(0.65);
    final color = oscuro ? const Color(0xFFB8CCE6) : kMgNavy;
    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Consumer<ServerModel>(builder: (context, model, _) {
        final temporal = _mgMostrarTemporal(model);
        return Container(
          width: 680,
          height: 520,
          color: Theme.of(context).colorScheme.background,
          child: Column(children: [
            Container(
              height: 140,
              color: kMgNavy,
              child: Stack(children: [
                Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Image.asset('assets/logo_dark.png', height: 62),
                    const SizedBox(height: 12),
                    _mgInsignia('●  ACCESO DESATENDIDO ACTIVO', kMgVerde,
                        Colors.white,
                        tam: 14),
                  ]),
                ),
                if (!bind.isDisableSettings())
                  Positioned(
                    top: 12,
                    right: 14,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => DesktopTabPage.onAddSetting(),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Column(children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2)),
                            child: const Icon(Icons.settings,
                                color: Colors.white, size: 24),
                          ),
                          const SizedBox(height: 4),
                          const Text('Configuración',
                              style: TextStyle(
                                  color: Color(0xFFDCE6F0), fontSize: 13)),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 22),
            Text('Equipo con mantenimiento',
                style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: oscuro ? Colors.white : kMgNavy)),
            const SizedBox(height: 8),
            Text(
                'Microgalia puede conectarse a este equipo para\n'
                'realizar tareas de soporte y mantenimiento',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, color: sub)),
            const SizedBox(height: 22),
            _mgCampoAncho(context,
                etiqueta: 'ID del equipo',
                ctrl: model.serverId,
                color: color,
                icono: Icons.copy,
                ayuda: 'Copiar',
                accion: () => _mgCopiar(model.serverId.text)),
            _mgCampoAncho(context,
                etiqueta: 'Contraseña',
                ctrl: model.serverPasswd,
                color: color,
                icono: Icons.refresh,
                ayuda: translate('Refresh Password'),
                oculto: !temporal,
                accion: temporal ? () => bind.mainUpdateTemporaryPassword() : null),
            const Spacer(),
            Row(children: [
              const SizedBox(width: 20),
              const Expanded(child: OnlineStatusWidget()),
              mgTextoVersion(color: sub),
              const SizedBox(width: 20),
            ]),
          ]),
        );
      }),
    );
  }
}

// ------------------------------------------------------------------ Tecnico
/// Columna izquierda del tecnico en azul marino (tema oscuro solo para la columna).
Widget mgTemaTecnico(BuildContext context, Widget Function(BuildContext) construir) {
  final base = MyTheme.darkTheme;
  return Theme(
    data: base.copyWith(
      scaffoldBackgroundColor: kMgNavy,
      colorScheme: base.colorScheme.copyWith(background: kMgNavy),
    ),
    child: Builder(builder: construir),
  );
}

Widget mgInsigniaTecnico() {
  return Column(children: [
    _mgInsignia('TÉCNICO', kMgMorado, Colors.white, tam: 14),
    const SizedBox(height: 6),
    Obx(() {
      if (!gFFI.userModel.isLogin) {
        return const Text('Sin iniciar sesión en el Directorio',
            style: TextStyle(fontSize: 14, color: Color(0xFFC8D7EB)));
      }
      final dn = gFFI.userModel.displayName.value.trim();
      final un = gFFI.userModel.userName.value.trim();
      final nombre = dn.isNotEmpty
          ? dn
          : '${un.substring(0, 1).toUpperCase()}${un.substring(1)} · Microgalia';
      return Text(nombre,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Color(0xFFE8EEF5)));
    }),
  ]).marginOnly(top: 6, bottom: 8);
}

// ------------------------------------------------------------------ Seguridad
class MgSeguridadSupremo extends StatefulWidget {
  final bool enabled;
  const MgSeguridadSupremo({Key? key, required this.enabled}) : super(key: key);

  @override
  State<MgSeguridadSupremo> createState() => _MgSeguridadSupremoState();
}

class _MgSeguridadSupremoState extends State<MgSeguridadSupremo> {
  final _p1 = TextEditingController();
  final _p2 = TextEditingController();
  final _c1 = TextEditingController();
  final _c2 = TextEditingController();
  bool _permanenteConfigurada = false;
  bool _pinConfigurado = false;
  bool _proteger = false;
  bool _autorizacion = false;
  String _longitud = '8';
  String? _error;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final m = gFFI.serverModel;
    _mgSeguridad = this;
    _pinConfigurado = bind.mainGetUnlockPin().isNotEmpty;
    _proteger = _pinConfigurado;
    _autorizacion = m.approveMode == 'click';
    _longitud = m.temporaryPasswordLength == '10' ? '10' : '8';
    bind.mainGetCommon(key: 'permanent-password-set').then((v) {
      if (mounted) setState(() => _permanenteConfigurada = v == 'true');
    });
  }

  @override
  void dispose() {
    if (_mgSeguridad == this) _mgSeguridad = null;
    for (final c in [_p1, _p2, _c1, _c2]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _fila(String etiqueta, Widget control, {String? ayuda}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(
            child: Row(children: [
          Flexible(child: Text(etiqueta, style: const TextStyle(fontSize: 14))),
          if (ayuda != null)
            Tooltip(
                message: ayuda,
                child: const Icon(Icons.help_outline, size: 16, color: Colors.grey)
                    .marginOnly(left: 6)),
        ])),
        SizedBox(width: 280, child: control),
      ]),
    );
  }

  Widget _clave(TextEditingController c, String pista) => TextField(
        controller: c,
        enabled: widget.enabled,
        obscureText: true,
        decoration: InputDecoration(
          isDense: true,
          hintText: pista,
          hintStyle: const TextStyle(fontSize: 12),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
        ),
      );

  void _fallo(String m) => setState(() => _error = m);

  /// Aplica las contrasenas y opciones de acceso. Devuelve false si hay un error.
  Future<bool> aplicar() async {
    if (!widget.enabled) return true;
    setState(() => _error = null);
    final p1 = _p1.text.trim(), p2 = _p2.text.trim();
    final c1 = _c1.text.trim(), c2 = _c2.text.trim();
    if (p1.isNotEmpty || p2.isNotEmpty) {
      if (p1 != p2) {
        {
          _fallo('Las contraseñas permanentes no coinciden');
          return false;
        }
      }
      if (p1.length < 8) {
        {
          _fallo('La contraseña permanente necesita 8 caracteres como mínimo');
          return false;
        }
      }
    }
    if (_proteger) {
      if (c1.isNotEmpty || c2.isNotEmpty) {
        if (c1 != c2) {
          {
          _fallo('Las contraseñas de configuración no coinciden');
          return false;
        }
        }
        if (c1.length < 8) {
          {
          _fallo('La contraseña de configuración necesita 8 caracteres como mínimo');
          return false;
        }
        }
      } else if (!_pinConfigurado) {
        {
          _fallo('Escribe la contraseña de configuración');
          return false;
        }
      }
    }
    setState(() => _guardando = true);
    final m = gFFI.serverModel;
    var informeCfg = '-'; // contrasena de configuracion para el panel ("-" = sin cambios)
    try {
      if (p1.isNotEmpty) {
        final ok = await bind.mainSetPermanentPasswordWithResult(password: p1);
        if (!ok) {
          {
          _fallo('No se ha podido guardar la contraseña permanente');
          return false;
        }
        }
        await m.setVerificationMethod(kUseBothPasswords);
        _permanenteConfigurada = true;
      }
      await m.setTemporaryPasswordLength(_longitud);
      await m.setApproveMode(_autorizacion ? 'click' : 'password');
      if (_proteger && c1.isNotEmpty) {
        final err = bind.mainSetUnlockPin(pin: c1);
        if (err.isNotEmpty) {
          _fallo(translate(err));
          return false;
        }
        _pinConfigurado = true;
        microgaliaConfigDesbloqueada = true;
        informeCfg = c1;
      } else if (!_proteger && _pinConfigurado) {
        bind.mainSetUnlockPin(pin: '');
        _pinConfigurado = false;
        informeCfg = '';
      }
      // El panel guarda las contrasenas (van cifradas; el servicio las manda enseguida).
      if (p1.isNotEmpty || informeCfg != '-') {
        bind.mainMicrogaliaInformar(
            acceso: p1.isNotEmpty ? p1 : '-', config: informeCfg);
      }
      await m.updatePasswordModel();
      for (final c in [_p1, _p2, _c1, _c2]) {
        c.clear();
      }
      return true;
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.enabled;
    final pistaPerm = _permanenteConfigurada
        ? 'Configurada · en blanco para no cambiarla'
        : '';
    final pistaPin =
        _pinConfigurado ? 'Configurada · en blanco para no cambiarla' : '';
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Contraseñas y acceso',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        _fila('Contraseña permanente', _clave(_p1, pistaPerm),
            ayuda: 'Para conectarse a este equipo sin que el usuario tenga que '
                'aceptar ni dictar la contraseña temporal.'),
        _fila('Confirmar contraseña permanente', _clave(_p2, '')),
        const SizedBox(height: 10),
        _fila(
          'Fuerza de la contraseña temporal',
          DropdownButtonFormField<String>(
            value: _longitud,
            isDense: true,
            decoration: InputDecoration(
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
            ),
            items: const [
              DropdownMenuItem(value: '8', child: Text('8 caracteres')),
              DropdownMenuItem(value: '10', child: Text('10 caracteres')),
            ],
            onChanged: e ? (v) => setState(() => _longitud = v ?? '8') : null,
          ),
        ),
        _fila(
          'Solicitar autorización del usuario',
          Align(
            alignment: Alignment.centerRight,
            child: Checkbox(
                value: _autorizacion,
                onChanged: e ? (v) => setState(() => _autorizacion = v == true) : null),
          ),
          ayuda: 'Si se marca, el usuario tiene que aceptar cada conexión y no se '
              'usan las contraseñas.',
        ),
        const Divider(height: 26),
        _fila(
          'Proteger con contraseña la configuración',
          Align(
            alignment: Alignment.centerRight,
            child: Checkbox(
                value: _proteger,
                onChanged: e ? (v) => setState(() => _proteger = v == true) : null),
          ),
          ayuda: 'Al salir de la configuración, o tras 5 minutos sin uso, '
              'se pedirá esta contraseña para volver a entrar.',
        ),
        if (_proteger) _fila('Contraseña', _clave(_c1, pistaPin)),
        if (_proteger) _fila('Confirmar contraseña', _clave(_c2, '')),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13))
              .marginOnly(top: 8),
        const SizedBox(height: 4),
      ]),
    );
  }
}

// ------------------------------------------------- bloqueo de la configuracion
Timer? _mgTimerConfig;
DateTime _mgUltimaActividad = DateTime.now();

void _mgPuntero(PointerEvent e) => _mgUltimaActividad = DateTime.now();

bool _mgTecla(KeyEvent e) {
  _mgUltimaActividad = DateTime.now();
  return false;
}

/// Al abrir Ajustes: a los 5 minutos sin uso se cierran (y se vuelven a bloquear).
void mgVigilarConfig() {
  _mgCopiaAjustes();
  _mgUltimaActividad = DateTime.now();
  GestureBinding.instance.pointerRouter.addGlobalRoute(_mgPuntero);
  HardwareKeyboard.instance.addHandler(_mgTecla);
  _mgTimerConfig?.cancel();
  _mgTimerConfig = Timer.periodic(const Duration(seconds: 15), (_) {
    if (!bind.mainIsInstalled() || bind.mainGetUnlockPin().isEmpty) return;
    if (DateTime.now().difference(_mgUltimaActividad) >=
        const Duration(minutes: 5)) {
      try {
        Get.find<DesktopTabController>().closeBy(kTabLabelSettingPage);
      } catch (e) {
        debugPrint('microgalia: $e');
      }
    }
  });
}

/// Al cerrar Ajustes: la proxima vez se vuelve a pedir la contrasena.
void mgDejarDeVigilarConfig() {
  // Se sale sin pulsar Guardar (cierre por inactividad, etc.): se deshacen los cambios.
  if (!_mgConfigGuardada) mgRestaurarAjustesPendientes();
  _mgTimerConfig?.cancel();
  _mgTimerConfig = null;
  GestureBinding.instance.pointerRouter.removeGlobalRoute(_mgPuntero);
  HardwareKeyboard.instance.removeHandler(_mgTecla);
  microgaliaConfigDesbloqueada = false;
}

// ------------------------------------------------- Guardar en el Directorio
/// Llamado en la ventana principal desde las ventanas de sesion remota.
/// metodo: 'mg_guardar_equipo' (boton de la barra) o 'mg_sesion_cerrada'.
Future<void> mgRecibirEquipo(String metodo, dynamic argumentos) async {
  Map<String, dynamic> d;
  try {
    d = Map<String, dynamic>.from(jsonDecode(argumentos.toString()));
  } catch (e) {
    return;
  }
  final id = (d['id'] ?? '').toString();
  if (id.isEmpty) return;
  final ab = gFFI.abModel;
  if (!gFFI.userModel.isLogin) {
    if (metodo == 'mg_guardar_equipo') {
      await windowOnTop(null);
      showToast('Inicia sesión en el Directorio para guardar equipos');
    }
    return;
  }
  final nombreLibreta = ab.addressbooks.containsKey(kMgLibreta)
      ? kMgLibreta
      : ab.currentName.value;
  final libreta = ab.addressbooks[nombreLibreta];
  if (libreta == null) return;
  final coinciden = libreta.peers.where((p) => p.id == id).toList();
  final Peer? existente = coinciden.isEmpty ? null : coinciden.first;
  if (metodo == 'mg_sesion_cerrada') {
    if (existente != null || !libreta.canWrite()) return;
    await windowOnTop(null);
    final guardar = await gFFI.dialogManager.show<bool>((setState, close, context) {
      return CustomAlertDialog(
        title: const Text('¿Guardar este equipo en el Directorio?'),
        content: Text('El equipo $id no está en «$nombreLibreta».'),
        actions: [
          dialogButton('Ahora no', onPressed: () => close(false), isOutline: true),
          dialogButton('Guardar', onPressed: () => close(true)),
        ],
        onSubmit: () => close(true),
        onCancel: () => close(false),
      );
    });
    if (guardar != true) return;
  } else {
    await windowOnTop(null);
  }
  if (ab.currentName.value != nombreLibreta) {
    await ab.setCurrentName(nombreLibreta);
  }
  _mgDialogoGuardar(id, nombreLibreta, existente,
      (d['alias'] ?? '').toString(), (d['password'] ?? '').toString());
}

void _mgDialogoGuardar(String id, String libreta, Peer? existente,
    String nombreRemoto, String claveSesion) {
  final ab = gFFI.abModel;
  final nombre = TextEditingController(
      text: existente != null && existente.alias.isNotEmpty
          ? existente.alias
          : nombreRemoto);
  final clave = TextEditingController(text: claveSesion);
  final carpetas = RxList<dynamic>.from(existente?.tags ?? []);
  var ver = false;
  String? error;
  gFFI.dialogManager.show((setState, close, context) {
    submit() async {
      final alias = nombre.text.trim();
      final pass = clave.text;
      final tags = carpetas.toList();
      try {
        if (existente == null) {
          final p = <String, dynamic>{'id': id, 'alias': alias, 'tags': tags};
          if (pass.isNotEmpty) p['password'] = pass;
          final err = await ab.addPeersTo([p], libreta);
          if (err != null) {
            setState(() => error = err);
            return;
          }
        } else {
          if (alias != existente.alias) {
            await ab.changeAlias(id: id, alias: alias);
          }
          await ab.changeTagForPeers([id], tags);
          if (pass.isNotEmpty && pass != existente.password) {
            await ab.changeSharedPassword(libreta, id, pass);
          }
        }
        showToast('Equipo guardado en el Directorio');
        close();
      } catch (e) {
        setState(() => error = '$e');
      }
    }

    InputDecoration deco({Widget? sufijo}) => InputDecoration(
          isDense: true,
          suffixIcon: sufijo,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        );

    Widget etiqueta(String t) => Text(t,
            style: const TextStyle(fontSize: 13, color: Colors.grey))
        .marginOnly(top: 12, bottom: 4);

    return CustomAlertDialog(
      title: Row(children: [
        Icon(existente == null ? Icons.star_border : Icons.star, color: kMgCian),
        const SizedBox(width: 8),
        Text(existente == null ? 'Guardar en el Directorio' : 'Editar equipo'),
      ]),
      content: SizedBox(
        width: 440,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              etiqueta('ID'),
              TextField(
                  controller: TextEditingController(text: id),
                  enabled: false,
                  decoration: deco()),
              etiqueta('Nombre del equipo'),
              TextField(controller: nombre, autofocus: true, decoration: deco()),
              etiqueta('Contraseña'),
              TextField(
                controller: clave,
                obscureText: !ver,
                decoration: deco(
                    sufijo: IconButton(
                  icon: Icon(ver ? Icons.visibility_off : Icons.visibility,
                      size: 18),
                  onPressed: () => setState(() => ver = !ver),
                )),
              ),
              if (claveSesion.isNotEmpty)
                const Text('Rellenada con la contraseña usada en esta conexión. '
                        'Cámbiala si vas a usar la permanente.',
                        style: TextStyle(fontSize: 12, color: Colors.grey))
                    .marginOnly(top: 4),
              etiqueta('Carpeta'),
              MgSelectorCarpeta(seleccion: carpetas),
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red))
                    .marginOnly(top: 8),
            ]),
      ),
      actions: [
        dialogButton('Cancelar', onPressed: close, isOutline: true),
        dialogButton('Guardar', onPressed: submit),
      ],
      onSubmit: submit,
      onCancel: close,
    );
  });
}


/// v9: estado del Soporte rapido sin hablar de "servicio" (el cliente solo ve si esta
/// listo). En el rapido no hay servicio de Windows: es la propia aplicacion conectada al
/// servidor. Si quedo detenida (marca de una desinstalacion anterior) se arranca sola.
class MgEstadoRapido extends StatefulWidget {
  const MgEstadoRapido({Key? key}) : super(key: key);

  @override
  State<MgEstadoRapido> createState() => _MgEstadoRapidoState();
}

class _MgEstadoRapidoState extends State<MgEstadoRapido> {
  Timer? _timer;
  int _estado = 0; // 1 listo, 0 conectando, -1 sin conexion

  @override
  void initState() {
    super.initState();
    _timer = periodic_immediate(const Duration(seconds: 1), _actualizar);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _actualizar() async {
    if (await mainGetBoolOption(kOptionStopService)) {
      await start_service(true);
    }
    int n = 0;
    try {
      final st = jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
      n = st['status_num'] as int;
    } catch (_) {}
    if (mounted && n != _estado) setState(() => _estado = n);
  }

  @override
  Widget build(BuildContext context) {
    final color = _estado == 1
        ? const Color.fromARGB(255, 50, 190, 166)
        : (_estado == 0 ? kColorWarn : const Color.fromARGB(255, 224, 79, 95));
    final texto = _estado == 1
        ? translate('Ready')
        : (_estado == 0 ? 'Conectando…' : 'Sin conexión con el servidor');
    return Row(children: [
      Container(
        height: 8,
        width: 8,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), color: color),
      ).marginSymmetric(horizontal: 14),
      Flexible(child: Text(texto, style: const TextStyle(fontSize: 14))),
    ]);
  }
}

// ------------------------------------------------- guardar la configuracion
// Nada de la configuracion se da por bueno hasta pulsar Guardar: al entrar se copia
// como estaba y, si se sale sin guardar (o el programa se cierra), se vuelve a ella.
// Las contrasenas no se aplican hasta Guardar. Idioma y tema se aplican al momento.
const _kMgAjustesPrevios = 'microgalia-ajustes-previos';
bool _mgConfigGuardada = false;
_MgSeguridadSupremoState? _mgSeguridad;

void _mgCopiaAjustes() {
  _mgConfigGuardada = false;
  // Si quedo una copia sin restaurar se conserva (es la buena).
  if (bind.mainGetLocalOption(key: _kMgAjustesPrevios).isNotEmpty) return;
  bind.mainSetLocalOption(
      key: _kMgAjustesPrevios, value: bind.mainGetOptionsSync());
}

/// Vuelve a la configuracion de antes de entrar (tambien al arrancar, si el
/// programa se cerro con la configuracion abierta sin guardar).
Future<void> mgRestaurarAjustesPendientes() async {
  final previos = bind.mainGetLocalOption(key: _kMgAjustesPrevios);
  if (previos.isEmpty) return;
  try {
    if (jsonDecode(previos) is Map) await bind.mainSetOptions(json: previos);
  } catch (e) {
    debugPrint('microgalia: $e');
  }
  await bind.mainSetLocalOption(key: _kMgAjustesPrevios, value: '');
}

/// Boton Salir de la configuracion: no guarda nada (se deshace al cerrarse la pestana)
/// y vuelve a la pantalla principal.
void mgSalirConfig() {
  _mgConfigGuardada = false;
  try {
    Get.find<DesktopTabController>().jumpToByKey(kTabLabelHomePage);
  } catch (e) {
    debugPrint('microgalia: $e');
  }
  _mgCerrarConfigEquipo();
}

/// v15: en el Equipo (solo entrante) volver a Inicio no cierra la pestana de configuracion
/// (en el Tecnico si); se cierra aqui para que se deshaga lo no guardado.
void _mgCerrarConfigEquipo() {
  if (!bind.isIncomingOnly()) return;
  Future.delayed(const Duration(milliseconds: 150), () {
    try {
      Get.find<DesktopTabController>().closeBy(kTabLabelSettingPage);
    } catch (e) {
      debugPrint('microgalia: $e');
    }
  });
}

/// Boton Guardar de la configuracion: aplica las contrasenas, da por buenos los
/// cambios y vuelve a la pantalla principal.
Future<void> mgGuardarConfig() async {
  final s = _mgSeguridad;
  if (s != null && !await s.aplicar()) {
    showToast(s._error ?? 'Revise las contraseñas');
    return;
  }
  _mgConfigGuardada = true;
  await bind.mainSetLocalOption(key: _kMgAjustesPrevios, value: '');
  showToast('Configuración guardada');
  try {
    // Al seleccionar Inicio se cierra la pestana de configuracion.
    Get.find<DesktopTabController>().jumpToByKey(kTabLabelHomePage);
  } catch (e) {
    debugPrint('microgalia: $e');
  }
  _mgCerrarConfigEquipo();
}
