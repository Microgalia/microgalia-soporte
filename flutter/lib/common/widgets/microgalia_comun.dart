// Microgalia Soporte - revision 7.
// Piezas comunes (escritorio y movil): version visible, inicio de sesion del Directorio
// dentro de la propia pestana y nombre de la libreta compartida por defecto.
// Lo copia microgalia/aplicar_marca.py a flutter/lib/common/widgets/microgalia_comun.dart.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/hbbs/hbbs.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/user_model.dart';

/// Version que se muestra en las pantallas y en "Acerca de". Se sube en cada compilacion.
const String kMgVersion = '1.5.3-12';

/// Libreta compartida que se abre por defecto al iniciar sesion.
const String kMgLibretaCompartida = 'Clientes Microgalia';

/// El lapiz junto a la contrasena de un solo uso (se cambia en Configuracion).
const bool kMgMostrarLapiz = false;

/// Si el servicio quedo detenido (bandeja o una desinstalacion anterior que deja
/// "stop-service" en la configuracion), se vuelve a arrancar al abrir la aplicacion.
/// Tambien en el Soporte rapido sin instalar, que si no se queda sin servicio.
Future<void> mgArrancarServicioSiParado() async {
  if (!isWindows) return;
  if (await mainGetBoolOption(kOptionStopService)) {
    await start_service(true);
  }
}

Widget mgTextoVersion({Color? color}) => Text('Microgalia Soporte $kMgVersion',
    style: TextStyle(fontSize: 11, color: color ?? const Color(0xFF8A9BB0)));

String _mgMensajeError(String causa) {
  final c = causa.toLowerCase();
  if (c.contains('captcha')) {
    return 'Demasiados intentos fallidos. Espera unos minutos y vuelve a intentarlo.';
  }
  if (c.contains('disab') || c.contains('desactiv') || c.contains('status')) {
    return 'Tu usuario está desactivado. Habla con el administrador.';
  }
  if (c.contains('password') ||
      c.contains('contrase') ||
      c.contains('user') ||
      c.contains('usuario')) {
    return 'Nombre de técnico o contraseña incorrectos.';
  }
  return causa.isEmpty ? 'No se ha podido iniciar sesión.' : causa;
}

/// Recuadro de inicio de sesion que sustituye al boton suelto "Iniciar sesion" del Directorio.
class MgLoginDirectorio extends StatefulWidget {
  const MgLoginDirectorio({Key? key}) : super(key: key);

  @override
  State<MgLoginDirectorio> createState() => _MgLoginDirectorioState();
}

class _MgLoginDirectorioState extends State<MgLoginDirectorio> {
  final _usuario = TextEditingController();
  final _clave = TextEditingController();
  final _focoClave = FocusNode();
  bool _verClave = false;
  bool _cargando = false;
  String _error = '';

  @override
  void dispose() {
    _usuario.dispose();
    _clave.dispose();
    _focoClave.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    final u = _usuario.text.trim();
    final p = _clave.text;
    if (u.isEmpty || p.isEmpty) {
      setState(() => _error = 'Escribe tu nombre de técnico y tu contraseña.');
      return;
    }
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final resp = await gFFI.userModel.login(LoginRequest(
          username: u,
          password: p,
          id: await bind.mainGetMyId(),
          uuid: await bind.mainGetUuid(),
          autoLogin: true,
          type: HttpType.kAuthReqTypeAccount));
      if (resp.type == HttpType.kAuthResTypeToken && resp.access_token != null) {
        await bind.mainSetLocalOption(
            key: 'access_token', value: resp.access_token!);
        await bind.mainSetLocalOption(
            key: 'user_info', value: jsonEncode(resp.user ?? {}));
        await UserModel.updateOtherModels();
        if (gFFI.abModel.addressbooks.containsKey(kMgLibretaCompartida)) {
          await gFFI.abModel.setCurrentName(kMgLibretaCompartida);
        }
      } else {
        // El servidor pide un paso extra (verificacion): se usa la ventana estandar.
        if (mounted) setState(() => _error = '');
        await loginDialog();
      }
    } on RequestException catch (e) {
      if (mounted) setState(() => _error = _mgMensajeError(e.cause));
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            'No se puede conectar con el Directorio. Comprueba la conexión a Internet.');
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = Theme.of(context).hintColor;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Container(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Image.asset('assets/icon.png', width: 64, height: 64),
                const SizedBox(height: 10),
                const Text('Directorio de clientes',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text('Inicia sesión con tu usuario de técnico',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: sub)),
                const SizedBox(height: 18),
                TextField(
                  controller: _usuario,
                  autofocus: true,
                  enabled: !_cargando,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _focoClave.requestFocus(),
                  decoration: const InputDecoration(
                      labelText: 'Nombre del técnico',
                      prefixIcon: Icon(Icons.person_outline)),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _clave,
                  focusNode: _focoClave,
                  enabled: !_cargando,
                  obscureText: !_verClave,
                  onSubmitted: (_) => _entrar(),
                  decoration: InputDecoration(
                    labelText: 'Contraseña',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _verClave ? 'Ocultar' : 'Mostrar',
                      icon: Icon(_verClave
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                      onPressed: () => setState(() => _verClave = !_verClave),
                    ),
                  ),
                ),
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_error,
                        style: const TextStyle(color: Colors.red, fontSize: 13)),
                  ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 42,
                  child: ElevatedButton(
                    onPressed: _cargando ? null : _entrar,
                    child: _cargando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Entrar', style: TextStyle(fontSize: 16)),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Si no recuerdas tu contraseña, pídela al administrador.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: sub)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
