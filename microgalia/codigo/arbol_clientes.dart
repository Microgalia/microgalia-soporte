
// ===== Microgalia: arbol de carpetas del Directorio (cliente / sede / equipos) =====
// Cada carpeta es una etiqueta de la libreta. Las sedes son etiquetas "Cliente/Sede".
// Codigo anadido por microgalia/aplicar_marca.py al final de address_book.dart.

const String kMgSep = '/';

String mgEtiquetaEquipo(Peer p) {
  if (p.alias.isNotEmpty) return p.alias;
  if (p.hostname.isNotEmpty) return '${formatID(p.id)} (${p.hostname})';
  return formatID(p.id);
}

List<String> _mgTags(Peer p) => p.tags.map((e) => e.toString()).toList();

bool _mgMismasListas(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void mgPedirNombre(
    String titulo, String inicial, Future<void> Function(String) alAceptar) {
  final ctrl = TextEditingController(text: inicial);
  String? error;
  gFFI.dialogManager.show((setState, close, context) {
    submit() async {
      final v = ctrl.text.trim();
      String? e;
      if (v.isEmpty) {
        e = 'No puede estar vacío';
      } else if (v.contains(kMgSep)) {
        e = 'No puede contener "/"';
      } else if (v == kUntagged || v == translate(kUntagged)) {
        e = 'Nombre reservado';
      }
      if (e != null) {
        setState(() => error = e);
        return;
      }
      close();
      await alAceptar(v);
    }

    return CustomAlertDialog(
      title: Text(titulo),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(errorText: error),
          onSubmitted: (_) => submit(),
        ),
      ),
      actions: [
        dialogButton("Cancel", onPressed: close, isOutline: true),
        dialogButton("OK", onPressed: submit),
      ],
      onSubmit: submit,
      onCancel: close,
    );
  });
}

void mgConfirmar(String titulo, String texto, Future<void> Function() alAceptar) {
  gFFI.dialogManager.show((setState, close, context) {
    submit() async {
      close();
      await alAceptar();
    }

    return CustomAlertDialog(
      title: Text(titulo),
      content: SizedBox(width: 380, child: Text(texto)),
      actions: [
        dialogButton("Cancel", onPressed: close, isOutline: true),
        dialogButton("OK", onPressed: submit),
      ],
      onSubmit: submit,
      onCancel: close,
    );
  });
}

void mgNuevoCliente() {
  mgPedirNombre('Nueva carpeta de cliente', '', (nombre) async {
    final ab = gFFI.abModel;
    if (ab.currentAbTags.contains(nombre)) {
      BotToast.showText(contentColor: Colors.red, text: 'Ya existe "$nombre"');
      return;
    }
    await ab.addTags([nombre]);
  });
}

Future<void> mgNuevaSede(String cliente) async {
  mgPedirNombre('Nueva sede de $cliente', '', (nombre) async {
    final ab = gFFI.abModel;
    final ruta = '$cliente$kMgSep$nombre';
    if (ab.currentAbTags.contains(ruta)) {
      BotToast.showText(contentColor: Colors.red, text: 'Ya existe "$nombre"');
      return;
    }
    final nuevas = <String>[if (!ab.currentAbTags.contains(cliente)) cliente, ruta];
    await ab.addTags(nuevas);
  });
}

// Renombra una carpeta (y, si es un cliente, todas sus sedes) y actualiza
// los equipos: el servidor no cambia las etiquetas de los equipos al renombrar.
Future<void> mgRenombrarRuta(String vieja, String nueva) async {
  final ab = gFFI.abModel;
  String mapa(String t) {
    if (t == vieja) return nueva;
    if (t.startsWith('$vieja$kMgSep')) return nueva + t.substring(vieja.length);
    return t;
  }

  final existentes = ab.currentAbTags.map((e) => e.toString()).toList();
  for (final t in existentes) {
    final n = mapa(t);
    if (n != t) {
      if (existentes.contains(n)) {
        BotToast.showText(contentColor: Colors.red, text: 'Ya existe "$n"');
        return;
      }
    }
  }
  for (final t in existentes) {
    final n = mapa(t);
    if (n != t) await ab.renameTag(t, n);
  }
  for (final p in ab.currentAbPeers.toList()) {
    final antes = _mgTags(p);
    final despues = antes.map(mapa).toSet().toList();
    if (!_mgMismasListas(antes, despues)) {
      await ab.changeTagForPeers([p.id], despues);
    }
  }
  ab.selectedTags.clear();
}

// Borra la carpeta (y sus sedes). Los equipos NO se borran: pasan a "Sin cliente"
// o se quedan en las demas carpetas que tengan.
Future<void> mgEliminarRuta(String ruta) async {
  final ab = gFFI.abModel;
  bool afecta(String t) => t == ruta || t.startsWith('$ruta$kMgSep');
  for (final t
      in ab.currentAbTags.map((e) => e.toString()).where(afecta).toList()) {
    await ab.deleteTag(t);
  }
  for (final p in ab.currentAbPeers.toList()) {
    final antes = _mgTags(p);
    final despues = antes.where((t) => !afecta(t)).toList();
    if (despues.length != antes.length) {
      await ab.changeTagForPeers([p.id], despues);
    }
  }
  ab.selectedTags.clear();
}

class _MgArrastre {
  final String id;
  final String origen;
  const _MgArrastre(this.id, this.origen);
}

// Mueve un equipo: quita la carpeta de origen y pone la de destino.
// Destino "Sin cliente" = solo se quita la de origen.
Future<void> mgMoverEquipo(String id, String origen, String destino) async {
  final ab = gFFI.abModel;
  final encontrados = ab.currentAbPeers.where((e) => e.id == id).toList();
  if (encontrados.isEmpty) return;
  final p = encontrados.first;
  final nuevas = _mgTags(p).where((t) => t != origen).toList();
  if (destino != kUntagged && !nuevas.contains(destino)) {
    if (!ab.currentAbTags.contains(destino)) await ab.addTags([destino]);
    nuevas.add(destino);
  }
  await ab.changeTagForPeers([id], nuevas);
}

class _MgNodo {
  final String ruta;
  final String nombre;
  final List<_MgNodo> sedes = [];
  final List<Peer> equipos = [];
  _MgNodo(this.ruta, this.nombre);

  int get total {
    final ids = <String>{...equipos.map((e) => e.id)};
    for (final s in sedes) {
      ids.addAll(s.equipos.map((e) => e.id));
    }
    return ids.length;
  }
}

class MgArbolClientes extends StatefulWidget {
  const MgArbolClientes({Key? key}) : super(key: key);

  @override
  State<MgArbolClientes> createState() => _MgArbolClientesState();
}

class _MgArbolClientesState extends State<MgArbolClientes> {
  final Set<String> _abiertos = {};
  final TextEditingController _buscar = TextEditingController();
  String _filtro = '';
  Timer? _timer;
  var _pos = RelativeRect.fill;

  @override
  void initState() {
    super.initState();
    // refresca el punto verde/gris de conexion de los equipos
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  int _cmp(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

  List<_MgNodo> _construir(List<Peer> peers, List<String> tags) {
    final rutas = <String>{...tags};
    for (final p in peers) {
      rutas.addAll(_mgTags(p));
    }
    rutas.remove(kUntagged);
    rutas.removeWhere((r) => r.trim().isEmpty);
    final clientes = <String, _MgNodo>{};
    final sedes = <String, _MgNodo>{};
    _MgNodo cliente(String n) => clientes.putIfAbsent(n, () => _MgNodo(n, n));
    for (final r in rutas) {
      final i = r.indexOf(kMgSep);
      if (i < 0) {
        cliente(r);
      } else if (!sedes.containsKey(r)) {
        final s = _MgNodo(r, r.substring(i + 1));
        sedes[r] = s;
        cliente(r.substring(0, i)).sedes.add(s);
      }
    }
    for (final p in peers) {
      for (final t in _mgTags(p).toSet()) {
        final destino = sedes[t] ?? clientes[t];
        if (destino != null && !destino.equipos.contains(p)) {
          destino.equipos.add(p);
        }
      }
    }
    final lista = clientes.values.toList()..sort((a, b) => _cmp(a.nombre, b.nombre));
    for (final c in lista) {
      c.sedes.sort((a, b) => _cmp(a.nombre, b.nombre));
      c.equipos.sort((a, b) => _cmp(mgEtiquetaEquipo(a), mgEtiquetaEquipo(b)));
      for (final s in c.sedes) {
        s.equipos.sort((a, b) => _cmp(mgEtiquetaEquipo(a), mgEtiquetaEquipo(b)));
      }
    }
    return lista;
  }

  void _guardarPos(TapDownDetails e) {
    final x = e.globalPosition.dx;
    final y = e.globalPosition.dy;
    _pos = RelativeRect.fromLTRB(x, y, x, y);
  }

  void _menu(List<MenuEntryBase<String>> items) {
    if (items.isEmpty) return;
    mod_menu.showMenu(
      context: context,
      position: _pos,
      items: items
          .map((e) => e.build(
              context,
              MenuConfig(
                  commonColor: CustomPopupMenuTheme.commonColor,
                  height: CustomPopupMenuTheme.height,
                  dividerHeight: CustomPopupMenuTheme.dividerHeight)))
          .expand((i) => i)
          .toList(),
      elevation: 8,
    );
  }

  void _seleccionar(String ruta) {
    final ab = gFFI.abModel;
    if (ab.selectedTags.length == 1 && ab.selectedTags.first == ruta) {
      ab.selectedTags.clear();
    } else {
      ab.selectedTags.value = [ruta];
    }
  }

  void _alternar(String ruta) {
    setState(() {
      if (!_abiertos.remove(ruta)) _abiertos.add(ruta);
    });
  }

  void _menuCarpeta(_MgNodo n, bool esCliente, bool puedeEscribir) {
    if (!puedeEscribir) return;
    final tipo = esCliente ? 'cliente' : 'sede';
    _menu([
      getEntry('Añadir equipo aquí', () {
        mgCarpetaPendiente = n.ruta;
        mgAbrirAltaEquipo?.call();
      }),
      if (esCliente)
        getEntry('Nueva sede', () {
          _abiertos.add(n.ruta);
          mgNuevaSede(n.ruta);
        }),
      getEntry('Renombrar $tipo', () {
        mgPedirNombre('Renombrar $tipo', n.nombre, (nuevo) async {
          if (nuevo == n.nombre) return;
          final base = esCliente ? '' : n.ruta.substring(0, n.ruta.indexOf(kMgSep) + 1);
          await mgRenombrarRuta(n.ruta, '$base$nuevo');
        });
      }),
      getEntry('Cambiar color', () async {
        final model = gFFI.abModel;
        final oldColor = model.getCurrentAbTagColor(n.ruta);
        final newColor = await showColorPickerDialog(
          context,
          oldColor,
          pickersEnabled: {
            ColorPickerType.accent: false,
            ColorPickerType.wheel: true,
          },
          actionButtons: ColorPickerActionButtons(
              dialogOkButtonLabel: translate("OK"),
              dialogCancelButtonLabel: translate("Cancel")),
          showColorCode: true,
        );
        if (oldColor != newColor) {
          if (!model.currentAbTags.contains(n.ruta)) {
            await model.addTags([n.ruta]);
          }
          model.setTagColor(n.ruta, newColor);
        }
      }),
      getEntry('Eliminar $tipo', () {
        final extra = esCliente && n.sedes.isNotEmpty
            ? ' y sus ${n.sedes.length} sede(s)'
            : '';
        mgConfirmar(
            'Eliminar $tipo',
            '¿Eliminar la carpeta "${n.nombre}"$extra?\n\n'
                'Los equipos NO se borran del directorio: los que no estén en otra carpeta pasarán a "Sin cliente".',
            () => mgEliminarRuta(n.ruta));
      }),
    ]);
  }

  void _menuEquipo(Peer p, bool puedeEscribir) {
    _menu([
      getEntry(translate('Connect'), () => connect(context, p.id)),
      getEntry(translate('Transfer file'),
          () => connect(context, p.id, isFileTransfer: true)),
      if (puedeEscribir)
        getEntry('Cambiar carpeta', () {
          editAbTagDialog(List<dynamic>.from(_mgTags(p)), (sel) async {
            await gFFI.abModel.changeTagForPeers([p.id], sel);
          });
        }),
    ]);
  }

  Widget _fila({
    required int nivel,
    required Widget icono,
    required String texto,
    String? cuenta,
    bool seleccionado = false,
    bool? abierto,
    bool negrita = false,
    VoidCallback? onTap,
    VoidCallback? onDoble,
    VoidCallback? onMenu,
    String? ayuda,
  }) {
    final theme = Theme.of(context);
    Widget fila = Container(
      decoration: BoxDecoration(
        color: seleccionado ? theme.colorScheme.primary.withOpacity(0.22) : null,
        borderRadius: BorderRadius.circular(4),
      ),
      padding: EdgeInsets.only(
          left: 2.0 + nivel * 16.0, right: 6, top: 3, bottom: 3),
      child: Row(children: [
        SizedBox(
            width: 18,
            child: abierto == null
                ? null
                : Icon(abierto ? Icons.expand_more : Icons.chevron_right,
                    size: 18)),
        icono,
        const SizedBox(width: 6),
        Expanded(
          child: Text(texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: negrita ? FontWeight.w600 : FontWeight.normal)),
        ),
        if (cuenta != null)
          Text(cuenta,
              style: TextStyle(fontSize: 12, color: theme.hintColor)),
      ]),
    );
    fila = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onDoubleTap: onDoble,
        onSecondaryTapDown: onMenu == null ? null : _guardarPos,
        onSecondaryTap: onMenu,
        onLongPressStart: onMenu == null
            ? null
            : (d) {
                _pos = RelativeRect.fromLTRB(d.globalPosition.dx,
                    d.globalPosition.dy, d.globalPosition.dx, d.globalPosition.dy);
                onMenu();
              },
        child: fila,
      ),
    );
    if (ayuda != null) {
      fila = Tooltip(
          message: ayuda,
          waitDuration: const Duration(milliseconds: 700),
          child: fila);
    }
    return fila;
  }

  Widget _filaEquipo(Peer p, int nivel, bool puedeEscribir, String origen) {
    final fila = _fila(
      nivel: nivel,
      icono: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.online ? Colors.green : Colors.grey),
        ),
        const SizedBox(width: 5),
        const Icon(Icons.computer, size: 16),
      ]),
      texto: mgEtiquetaEquipo(p),
      ayuda: '${formatID(p.id)}  ·  doble clic para conectar',
      onDoble: () => connect(context, p.id),
      onMenu: () => _menuEquipo(p, puedeEscribir),
    );
    if (!puedeEscribir) return fila;
    final theme = Theme.of(context);
    return Draggable<_MgArrastre>(
      data: _MgArrastre(p.id, origen),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(6),
        color: theme.colorScheme.primary,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.computer, size: 16, color: Colors.white),
            const SizedBox(width: 6),
            Text(mgEtiquetaEquipo(p),
                style: const TextStyle(fontSize: 13, color: Colors.white)),
          ]),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: fila),
      child: fila,
    );
  }

  // Carpeta que acepta equipos arrastrados: los mueve desde su carpeta de origen.
  Widget _destino(String ruta, bool puedeEscribir, Widget fila) {
    if (!puedeEscribir) return fila;
    return DragTarget<_MgArrastre>(
      onWillAcceptWithDetails: (d) => d.data.origen != ruta,
      onAcceptWithDetails: (d) =>
          mgMoverEquipo(d.data.id, d.data.origen, ruta),
      builder: (context, candidatos, rechazados) {
        if (candidatos.isEmpty) return fila;
        return Container(
          decoration: BoxDecoration(
            border: Border.all(
                color: Theme.of(context).colorScheme.primary, width: 2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: fila,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final ab = gFFI.abModel;
      ab.currentName.value;
      final peers = ab.currentAbPeers.toList();
      final tags = ab.currentAbTags.map((e) => e.toString()).toList();
      final selTags = ab.selectedTags.toList();
      final puedeEscribir = ab.current.canWrite();
      final sel = selTags.length == 1 ? selTags.first : null;
      final f = _filtro;
      bool m(String s) => f.isEmpty || s.toLowerCase().contains(f);

      final filas = <Widget>[];
      for (final c in _construir(peers, tags)) {
        final cMatch = m(c.nombre);
        final sedesVis = c.sedes
            .where((s) =>
                cMatch || m(s.nombre) || s.equipos.any((p) => m(mgEtiquetaEquipo(p)) || m(p.id)))
            .toList();
        final eqVis = c.equipos
            .where((p) => cMatch || m(mgEtiquetaEquipo(p)) || m(p.id))
            .toList();
        if (!cMatch && sedesVis.isEmpty && eqVis.isEmpty) continue;
        final abierto = f.isNotEmpty || _abiertos.contains(c.ruta);
        filas.add(_destino(c.ruta, puedeEscribir, _fila(
          nivel: 0,
          icono: Icon(abierto ? Icons.folder_open : Icons.folder,
              size: 18, color: ab.getCurrentAbTagColor(c.ruta)),
          texto: c.nombre,
          negrita: true,
          cuenta: '(${c.total})',
          abierto: abierto,
          seleccionado: sel == c.ruta,
          onTap: () {
            _alternar(c.ruta);
            _seleccionar(c.ruta);
          },
          onMenu: () => _menuCarpeta(c, true, puedeEscribir),
        )));
        if (!abierto) continue;
        for (final s in sedesVis) {
          final sAbierta = f.isNotEmpty || _abiertos.contains(s.ruta);
          filas.add(_destino(s.ruta, puedeEscribir, _fila(
            nivel: 1,
            icono: Icon(sAbierta ? Icons.folder_open : Icons.folder,
                size: 17, color: ab.getCurrentAbTagColor(s.ruta)),
            texto: s.nombre,
            cuenta: '(${s.equipos.length})',
            abierto: sAbierta,
            seleccionado: sel == s.ruta,
            onTap: () {
              _alternar(s.ruta);
              _seleccionar(s.ruta);
            },
            onMenu: () => _menuCarpeta(s, false, puedeEscribir),
          )));
          if (!sAbierta) continue;
          final sMatch = cMatch || m(s.nombre);
          for (final p in s.equipos) {
            if (sMatch || m(mgEtiquetaEquipo(p)) || m(p.id)) {
              filas.add(_filaEquipo(p, 2, puedeEscribir, s.ruta));
            }
          }
        }
        for (final p in eqVis) {
          filas.add(_filaEquipo(p, 1, puedeEscribir, c.ruta));
        }
      }

      // Equipos sin carpeta
      final sueltos = peers.where((p) => _mgTags(p).isEmpty).toList()
        ..sort((a, b) => _cmp(mgEtiquetaEquipo(a), mgEtiquetaEquipo(b)));
      final sueltosVis =
          sueltos.where((p) => m(mgEtiquetaEquipo(p)) || m(p.id)).toList();
      if (f.isEmpty || sueltosVis.isNotEmpty) {
        final abierto = f.isNotEmpty || _abiertos.contains(kUntagged);
        filas.add(_destino(kUntagged, puedeEscribir, _fila(
          nivel: 0,
          icono: Icon(abierto ? Icons.folder_open : Icons.folder_outlined,
              size: 18, color: Theme.of(context).hintColor),
          texto: translate(kUntagged),
          cuenta: '(${sueltos.length})',
          abierto: abierto,
          seleccionado: sel == kUntagged,
          onTap: () {
            _alternar(kUntagged);
            _seleccionar(kUntagged);
          },
        )));
        if (abierto) {
          for (final p in sueltosVis) {
            filas.add(_filaEquipo(p, 1, puedeEscribir, kUntagged));
          }
        }
      }

      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
          child: SizedBox(
            height: 32,
            child: TextField(
              controller: _buscar,
              onChanged: (v) => setState(() => _filtro = v.trim().toLowerCase()),
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 16),
                prefixIconConstraints: const BoxConstraints(minWidth: 28),
                hintText: 'Buscar cliente, sede o equipo',
                hintStyle: const TextStyle(fontSize: 12),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              ),
            ),
          ),
        ),
        Expanded(
          child: filas.isEmpty
              ? Center(
                  child: Text(
                      puedeEscribir
                          ? 'Sin carpetas.\nCrea una en ⋮ → Nueva carpeta de cliente'
                          : 'Sin carpetas',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12, color: Theme.of(context).hintColor)))
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  children: filas),
        ),
      ]);
    });
  }
}

// ----- Selector de carpeta con buscador (alta de equipo y "Cambiar carpeta") -----

String mgNombreVisible(String ruta) => ruta.split(kMgSep).join('  ›  ');

// Carpeta que se propone al abrir "Agregar ID": la elegida con "Añadir equipo aqui"
// o, si no, la carpeta seleccionada en el arbol.
String? mgCarpetaPendiente;
VoidCallback? mgAbrirAltaEquipo;

List<dynamic> mgTomarCarpetaInicial() {
  final p = mgCarpetaPendiente;
  mgCarpetaPendiente = null;
  if (p != null) return [p];
  final sel = gFFI.abModel.selectedTags;
  if (sel.length == 1 && sel.first != kUntagged) return [sel.first];
  return [];
}

class MgSelectorCarpeta extends StatefulWidget {
  final RxList<dynamic> seleccion;
  const MgSelectorCarpeta({Key? key, required this.seleccion}) : super(key: key);

  @override
  State<MgSelectorCarpeta> createState() => _MgSelectorCarpetaState();
}

class _MgSelectorCarpetaState extends State<MgSelectorCarpeta> {
  final TextEditingController _ctrl = TextEditingController();
  String _f = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _limpiar() {
    _ctrl.clear();
    setState(() => _f = '');
  }

  Widget _item(IconData icono, Color? color, String texto, int nivel,
      VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8.0 + nivel * 16.0, 5, 8, 5),
        child: Row(children: [
          Icon(icono, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
              child: Text(texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13))),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final ab = gFFI.abModel;
      final todas = <String>{...ab.currentAbTags.map((e) => e.toString())};
      for (final t in todas.toList()) {
        final i = t.indexOf(kMgSep);
        if (i > 0) todas.add(t.substring(0, i));
      }
      todas.remove(kUntagged);
      final lista = todas.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      final sel = widget.seleccion.map((e) => e.toString()).toList();
      final f = _f.toLowerCase();
      final res = lista
          .where((t) =>
              !sel.contains(t) &&
              (f.isEmpty || mgNombreVisible(t).toLowerCase().contains(f) ||
                  t.toLowerCase().contains(f)))
          .toList();
      final exacta = lista.any((t) => t.toLowerCase() == f);
      final theme = Theme.of(context);

      final opciones = <Widget>[
        for (final t in res)
          _item(
              Icons.folder,
              ab.getCurrentAbTagColor(t),
              t.contains(kMgSep) ? mgNombreVisible(t) : t,
              t.contains(kMgSep) ? 1 : 0, () {
            widget.seleccion.add(t);
            _limpiar();
          }),
        if (_f.isNotEmpty && !exacta)
          _item(Icons.create_new_folder, theme.colorScheme.primary,
              'Crear carpeta «${mgNombreVisible(_f)}»', 0, () async {
            final partes = _f
                .split(kMgSep)
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .take(2)
                .toList();
            if (partes.isEmpty) return;
            final ruta = partes.join(kMgSep);
            final nuevas = <String>[
              if (partes.length == 2 && !lista.contains(partes[0])) partes[0],
              ruta
            ];
            await ab.addTags(nuevas);
            widget.seleccion.add(ruta);
            _limpiar();
          }),
      ];

      return SizedBox(
        width: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (sel.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: sel
                    .map((t) => InputChip(
                          avatar: Icon(Icons.folder,
                              size: 16, color: ab.getCurrentAbTagColor(t)),
                          label: Text(mgNombreVisible(t),
                              style: const TextStyle(fontSize: 13)),
                          onDeleted: () => widget.seleccion.remove(t),
                          visualDensity: VisualDensity.compact,
                        ))
                    .toList(),
              ).marginOnly(bottom: 6),
            TextField(
              controller: _ctrl,
              onChanged: (v) => setState(() => _f = v.trim()),
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 16),
                prefixIconConstraints: const BoxConstraints(minWidth: 28),
                hintText: 'Escribe para buscar cliente o sede…',
                hintStyle: const TextStyle(fontSize: 12),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              ),
            ),
            Container(
              margin: const EdgeInsets.only(top: 4),
              constraints: const BoxConstraints(maxHeight: 160),
              decoration: BoxDecoration(
                border:
                    Border.all(color: theme.dividerColor.withOpacity(0.3)),
                borderRadius: BorderRadius.circular(6),
              ),
              child: opciones.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                          lista.isEmpty
                              ? 'Aún no hay carpetas: escribe un nombre para crearla'
                              : 'Sin resultados',
                          style: TextStyle(
                              fontSize: 12, color: theme.hintColor)))
                  : SingleChildScrollView(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: opciones)),
            ),
          ],
        ),
      );
    });
  }
}
