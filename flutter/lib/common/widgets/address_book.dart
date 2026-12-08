import 'dart:async';
import 'dart:math';

import 'package:flutter_hbb/models/peer_model.dart';

import 'package:bot_toast/bot_toast.dart';
import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:dynamic_layouts/dynamic_layouts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/hbbs/hbbs.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/popup_menu.dart';
import 'package:flutter_hbb/models/ab_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:url_launcher/url_launcher_string.dart';
import '../../desktop/widgets/material_mod_popup_menu.dart' as mod_menu;
import 'package:get/get.dart';
import 'package:flex_color_picker/flex_color_picker.dart';

import '../../common.dart';
import 'dialog.dart';
import 'login.dart';

final hideAbTagsPanel = false.obs;

class AddressBook extends StatefulWidget {
  final EdgeInsets? menuPadding;
  const AddressBook({Key? key, this.menuPadding}) : super(key: key);

  @override
  State<StatefulWidget> createState() {
    return _AddressBookState();
  }
}

class _AddressBookState extends State<AddressBook> {
  var menuPos = RelativeRect.fill;

  @override
  Widget build(BuildContext context) => Obx(() {
        if (!gFFI.userModel.isLogin) {
          return Center(
              child: ElevatedButton(
                  onPressed: loginDialog, child: Text(translate("Login"))));
        } else if (gFFI.userModel.networkError.isNotEmpty) {
          return netWorkErrorWidget();
        } else {
          return Column(
            children: [
              // NOT use Offstage to wrap LinearProgressIndicator
              if (gFFI.abModel.currentAbLoading.value &&
                  gFFI.abModel.currentAbEmpty)
                const LinearProgressIndicator(),
              buildErrorBanner(context,
                  loading: gFFI.abModel.currentAbLoading,
                  err: gFFI.abModel.abPullError,
                  retry: null,
                  close: gFFI.abModel.clearPullErrors),
              buildErrorBanner(context,
                  loading: gFFI.abModel.currentAbLoading,
                  err: gFFI.abModel.currentAbPushError,
                  retry: null, // remove retry
                  close: () => gFFI.abModel.currentAbPushError.value = ''),
              Expanded(
                child: Obx(() => stateGlobal.isPortrait.isTrue
                    ? _buildAddressBookPortrait()
                    : _buildAddressBookLandscape()),
              ),
            ],
          );
        }
      });

  Widget _buildAddressBookLandscape() {
    mgAbrirAltaEquipo = addIdToCurrentAb;
    return Row(
      children: [
        Offstage(
            offstage: hideAbTagsPanel.value,
            child: Container(
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: Theme.of(context).colorScheme.background)),
              child: Container(
                width: 300,
                height: double.infinity,
                child: Column(
                  children: [
                    _buildAbDropdown(),
                    _buildTagHeader().marginOnly(
                        left: 8.0,
                        right: gFFI.abModel.legacyMode.value ? 8.0 : 0,
                        top: gFFI.abModel.legacyMode.value ? 8.0 : 0),
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        height: double.infinity,
                        child: const MgArbolClientes(),
                      ),
                    ),
                    _buildAbPermission(),
                  ],
                ),
              ),
            ).marginOnly(right: 12.0)),
        _buildPeersViews()
      ],
    );
  }

  Widget _buildAddressBookPortrait() {
    const padding = 8.0;
    return Column(
      children: [
        Offstage(
            offstage: hideAbTagsPanel.value,
            child: Container(
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: Theme.of(context).colorScheme.background)),
              child: Container(
                padding:
                    const EdgeInsets.fromLTRB(padding, 0, padding, padding),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildAbDropdown(),
                    _buildTagHeader().marginOnly(left: 8.0, right: 0),
                    Container(
                      width: double.infinity,
                      child: _buildTags(),
                    ),
                  ],
                ),
              ),
            ).marginOnly(bottom: 12.0)),
        _buildPeersViews()
      ],
    );
  }

  Widget _buildAbPermission() {
    icon(IconData data, String tooltip) {
      return Tooltip(
          message: translate(tooltip),
          waitDuration: Duration.zero,
          child: Icon(data, size: 12.0).marginSymmetric(horizontal: 2.0));
    }

    return Obx(() {
      if (gFFI.abModel.legacyMode.value) return Offstage();
      if (gFFI.abModel.current.isPersonal()) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            icon(Icons.cloud_off, "Personal"),
          ],
        );
      } else {
        List<Widget> children = [];
        final rule = gFFI.abModel.current.sharedProfile()?.rule;
        if (rule == ShareRule.read.value) {
          children.add(
              icon(Icons.visibility, ShareRule.desc(ShareRule.read.value)));
        } else if (rule == ShareRule.readWrite.value) {
          children
              .add(icon(Icons.edit, ShareRule.desc(ShareRule.readWrite.value)));
        } else if (rule == ShareRule.fullControl.value) {
          children.add(icon(
              Icons.security, ShareRule.desc(ShareRule.fullControl.value)));
        }
        final owner = gFFI.abModel.current.sharedProfile()?.owner;
        if (owner != null) {
          children.add(icon(Icons.person, "${translate("Owner")}: $owner"));
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: children,
        );
      }
    });
  }

  Widget _buildAbDropdown() {
    if (gFFI.abModel.legacyMode.value) {
      return Offstage();
    }
    final names = gFFI.abModel.addressBookNames();
    if (!names.contains(gFFI.abModel.currentName.value)) {
      return Offstage();
    }
    // order: personal, divider, character order
    // https://pub.dev/packages/dropdown_button2#3-dropdownbutton2-with-items-of-different-heights-like-dividers
    final personalAddressBookName = gFFI.abModel.personalAddressBookName();
    bool contains = names.remove(personalAddressBookName);
    names.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (contains) {
      names.insert(0, personalAddressBookName);
    }

    Row buildItem(String e, {bool button = false}) {
      return Row(
        children: [
          Expanded(
            child: Tooltip(
                waitDuration: Duration(milliseconds: 500),
                message: gFFI.abModel.translatedName(e),
                child: Text(
                  gFFI.abModel.translatedName(e),
                  style: button ? null : TextStyle(fontSize: 14.0),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: button ? TextAlign.center : null,
                )),
          ),
        ],
      );
    }

    final items = names
        .map((e) => DropdownMenuItem(value: e, child: buildItem(e)))
        .toList();
    var menuItemStyleData = MenuItemStyleData(height: 36);
    if (contains && items.length > 1) {
      items.insert(1, DropdownMenuItem(enabled: false, child: Divider()));
      List<double> customHeights = List.filled(items.length, 36);
      customHeights[1] = 4;
      menuItemStyleData = MenuItemStyleData(customHeights: customHeights);
    }
    final TextEditingController textEditingController = TextEditingController();

    final isOptFixed = isOptionFixed(kOptionCurrentAbName);
    return DropdownButton2<String>(
      value: gFFI.abModel.currentName.value,
      onChanged: isOptFixed
          ? null
          : (value) {
              if (value != null) {
                gFFI.abModel.setCurrentName(value);
                bind.setLocalFlutterOption(k: kOptionCurrentAbName, v: value);
              }
            },
      customButton: Obx(() => Container(
            height: stateGlobal.isPortrait.isFalse ? 48 : 40,
            child: Row(children: [
              Expanded(
                  child:
                      buildItem(gFFI.abModel.currentName.value, button: true)),
              Icon(Icons.arrow_drop_down),
            ]),
          )),
      underline: Container(
        height: 0.7,
        color: Theme.of(context).dividerColor.withOpacity(0.1),
      ),
      menuItemStyleData: menuItemStyleData,
      items: items,
      isExpanded: true,
      isDense: true,
      dropdownSearchData: DropdownSearchData(
        searchController: textEditingController,
        searchInnerWidgetHeight: 50,
        searchInnerWidget: Container(
          height: 50,
          padding: const EdgeInsets.only(
            top: 8,
            bottom: 4,
            right: 8,
            left: 8,
          ),
          child: TextFormField(
            expands: true,
            maxLines: null,
            controller: textEditingController,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              hintText: translate('Search'),
              hintStyle: const TextStyle(fontSize: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ).workaroundFreezeLinuxMint(),
        ),
        searchMatchFn: (item, searchValue) {
          return item.value
              .toString()
              .toLowerCase()
              .contains(searchValue.toLowerCase());
        },
      ),
    );
  }

  Widget _buildTagHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(translate('Tags')),
        Listener(
            onPointerDown: (e) {
              final x = e.position.dx;
              final y = e.position.dy;
              menuPos = RelativeRect.fromLTRB(x, y, x, y);
            },
            onPointerUp: (_) => _showMenu(menuPos),
            child: build_more(context, invert: true)),
      ],
    );
  }

  Widget _buildTags() {
    return Obx(() {
      List tags;
      if (gFFI.abModel.sortTags.value) {
        tags = gFFI.abModel.currentAbTags.toList();
        tags.sort();
      } else {
        tags = gFFI.abModel.currentAbTags.toList();
      }
      tags = [kUntagged, ...tags].toList();
      final editPermission = gFFI.abModel.current.canWrite();
      tagBuilder(String e) {
        return AddressBookTag(
            name: e,
            tags: gFFI.abModel.selectedTags,
            onTap: () {
              if (gFFI.abModel.selectedTags.contains(e)) {
                gFFI.abModel.selectedTags.remove(e);
              } else {
                gFFI.abModel.selectedTags.add(e);
              }
            },
            showActionMenu: editPermission);
      }

      gridView(bool isPortrait) => DynamicGridView.builder(
          shrinkWrap: isPortrait,
          gridDelegate: SliverGridDelegateWithWrapping(),
          itemCount: tags.length,
          itemBuilder: (BuildContext context, int index) {
            final e = tags[index];
            return tagBuilder(e);
          });
      final maxHeight = max(MediaQuery.of(context).size.height / 6, 100.0);
      return Obx(() => stateGlobal.isPortrait.isFalse
          ? gridView(false)
          : LimitedBox(maxHeight: maxHeight, child: gridView(true)));
    });
  }

  Widget _buildPeersViews() {
    return Expanded(
      child: Align(
          alignment: Alignment.topLeft,
          child: AddressBookPeersView(
            menuPadding: widget.menuPadding,
          )),
    );
  }

  @protected
  MenuEntryBase<String> syncMenuItem() {
    final isOptFixed = isOptionFixed(syncAbOption);
    return MenuEntrySwitch<String>(
      switchType: SwitchType.scheckbox,
      text: translate('Sync with recent sessions'),
      getter: () async {
        return shouldSyncAb();
      },
      setter: (bool v) async {
        gFFI.abModel.setShouldAsync(v);
      },
      dismissOnClicked: true,
      enabled: (!isOptFixed).obs,
    );
  }

  @protected
  MenuEntryBase<String> sortMenuItem() {
    final isOptFixed = isOptionFixed(sortAbTagsOption);
    return MenuEntrySwitch<String>(
      switchType: SwitchType.scheckbox,
      text: translate('Sort tags'),
      getter: () async {
        return shouldSortTags();
      },
      setter: (bool v) async {
        bind.mainSetLocalOption(
            key: sortAbTagsOption, value: v ? 'Y' : defaultOptionNo);
        gFFI.abModel.sortTags.value = v;
      },
      dismissOnClicked: true,
      enabled: (!isOptFixed).obs,
    );
  }

  @protected
  MenuEntryBase<String> filterMenuItem() {
    final isOptFixed = isOptionFixed(filterAbTagOption);
    return MenuEntrySwitch<String>(
      switchType: SwitchType.scheckbox,
      text: translate('Filter by intersection'),
      getter: () async {
        return filterAbTagByIntersection();
      },
      setter: (bool v) async {
        bind.mainSetLocalOption(
            key: filterAbTagOption, value: v ? 'Y' : defaultOptionNo);
        gFFI.abModel.filterByIntersection.value = v;
      },
      dismissOnClicked: true,
      enabled: (!isOptFixed).obs,
    );
  }

  void _showMenu(RelativeRect pos) {
    final canWrite = gFFI.abModel.current.canWrite();
    final items = [
      if (canWrite) getEntry(translate("Add ID"), addIdToCurrentAb),
      if (canWrite) getEntry(translate("Add Tag"), mgNuevoCliente),
      getEntry(translate("Unselect all tags"), gFFI.abModel.unsetSelectedTags),
      if (gFFI.abModel.legacyMode.value)
        sortMenuItem(), // It's already sorted after pulling down
      if (canWrite) syncMenuItem(),
      // filterMenuItem(), // Microgalia: no aplica al arbol
      if (!gFFI.abModel.legacyMode.value && canWrite)
        MenuEntryDivider<String>(),
      if (!gFFI.abModel.legacyMode.value && canWrite)
        getEntry(translate("ab_web_console_tip"), () async {
          final url = await bind.mainGetApiServer();
          if (await canLaunchUrlString(url)) {
            launchUrlString(url);
          }
        }),
    ];

    mod_menu.showMenu(
      context: context,
      position: pos,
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

  void addIdToCurrentAb() async {
    if (gFFI.abModel.isCurrentAbFull(true)) {
      return;
    }
    var isInProgress = false;
    var passwordVisible = false;
    IDTextEditingController idController = IDTextEditingController(text: '');
    TextEditingController aliasController = TextEditingController(text: '');
    TextEditingController passwordController = TextEditingController(text: '');
    TextEditingController noteController = TextEditingController(text: '');
    final tags = List.of(gFFI.abModel.currentAbTags);
    var selectedTag = List<dynamic>.from(mgTomarCarpetaInicial()).obs;
    final style = TextStyle(fontSize: 14.0);
    String? errorMsg;
    final isCurrentAbShared = !gFFI.abModel.current.isPersonal();

    gFFI.dialogManager.show((setState, close, context) {
      submit() async {
        setState(() {
          isInProgress = true;
          errorMsg = null;
        });
        String id = idController.id;
        if (id.isEmpty) {
          // pass
        } else {
          if (gFFI.abModel.idContainByCurrent(id)) {
            setState(() {
              isInProgress = false;
              errorMsg = translate('ID already exists');
            });
            return;
          }
          var password = '';
          if (isCurrentAbShared) {
            password = passwordController.text;
          }
          String? errMsg2 = await gFFI.abModel.addIdToCurrent(
              id,
              aliasController.text.trim(),
              password,
              selectedTag,
              noteController.text);
          if (errMsg2 != null) {
            setState(() {
              isInProgress = false;
              errorMsg = errMsg2;
            });
            return;
          }
          // final currentPeers
        }
        close();
      }

      double marginBottom = 4;

      row({required Widget label, required Widget input}) {
        makeChild(bool isPortrait) => Row(
              children: [
                !isPortrait
                    ? ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 100),
                        child: label.marginOnly(right: 10))
                    : SizedBox.shrink(),
                Expanded(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 200),
                      child: input),
                ),
              ],
            ).marginOnly(bottom: !isPortrait ? 8 : 0);
        return Obx(() => makeChild(stateGlobal.isPortrait.isTrue));
      }

      return CustomAlertDialog(
        title: Text(translate("Add ID")),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                row(
                    label: Row(
                      children: [
                        Text(
                          '*',
                          style: TextStyle(color: Colors.red, fontSize: 14),
                        ),
                        Text(
                          'ID',
                          style: style,
                        ),
                      ],
                    ),
                    input: Obx(() => TextField(
                          controller: idController,
                          inputFormatters: [IDTextInputFormatter()],
                          decoration: InputDecoration(
                              labelText: stateGlobal.isPortrait.isFalse
                                  ? null
                                  : translate('ID'),
                              errorText: errorMsg,
                              errorMaxLines: 5),
                        ).workaroundFreezeLinuxMint())),
                row(
                  label: Text(
                    translate('Alias'),
                    style: style,
                  ),
                  input: Obx(() => TextField(
                        controller: aliasController,
                        decoration: InputDecoration(
                          labelText: stateGlobal.isPortrait.isFalse
                              ? null
                              : translate('Alias'),
                        ),
                      ).workaroundFreezeLinuxMint()),
                ),
                if (isCurrentAbShared)
                  row(
                      label: Text(
                        translate('Password'),
                        style: style,
                      ),
                      input: Obx(
                        () => TextField(
                          controller: passwordController,
                          obscureText: !passwordVisible,
                          decoration: InputDecoration(
                            labelText: stateGlobal.isPortrait.isFalse
                                ? null
                                : translate('Password'),
                            suffixIcon: IconButton(
                              icon: Icon(
                                  passwordVisible
                                      ? Icons.visibility
                                      : Icons.visibility_off,
                                  color: MyTheme.lightTheme.primaryColor),
                              onPressed: () {
                                setState(() {
                                  passwordVisible = !passwordVisible;
                                });
                              },
                            ),
                          ),
                        ).workaroundFreezeLinuxMint(),
                      )),
                row(
                    label: Text(
                      translate('Note'),
                      style: style,
                    ),
                    input: Obx(
                      () => TextField(
                        controller: noteController,
                        maxLines: 3,
                        minLines: 1,
                        maxLength: 300,
                        decoration: InputDecoration(
                          labelText: stateGlobal.isPortrait.isFalse
                              ? null
                              : translate('Note'),
                        ),
                      ).workaroundFreezeLinuxMint(),
                    )),
                if (gFFI.abModel.currentAbTags.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      translate('Tags'),
                      style: style,
                    ),
                  ).marginOnly(top: 8, bottom: marginBottom),
                Align(
                    alignment: Alignment.centerLeft,
                    child: MgSelectorCarpeta(seleccion: selectedTag),
                  ),
              ],
            ),
            const SizedBox(
              height: 4.0,
            ),
            if (!gFFI.abModel.current.isPersonal())
              Row(children: [
                Icon(Icons.info, color: Colors.amber).marginOnly(right: 4),
                Text(
                  translate('share_warning_tip'),
                  style: TextStyle(fontSize: 12),
                )
              ]).marginSymmetric(vertical: 10),
            // NOT use Offstage to wrap LinearProgressIndicator
            if (isInProgress) const LinearProgressIndicator(),
          ],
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

  void abAddTag() async {
    var field = "";
    var msg = "";
    var isInProgress = false;
    TextEditingController controller = TextEditingController(text: field);
    gFFI.dialogManager.show((setState, close, context) {
      submit() async {
        setState(() {
          msg = "";
          isInProgress = true;
        });
        field = controller.text.trim();
        if (field.isEmpty) {
          // pass
        } else {
          final tags = field.trim().split(RegExp(r"[\s,;\n]+"));
          field = tags.join(',');
          for (var t in [kUntagged, translate(kUntagged)]) {
            if (tags.contains(t)) {
              BotToast.showText(
                  contentColor: Colors.red, text: 'Tag name cannot be "$t"');
              isInProgress = false;
              return;
            }
          }
          gFFI.abModel.addTags(tags);
          // final currentPeers
        }
        close();
      }

      return CustomAlertDialog(
        title: Text(translate("Add Tag")),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(translate("whitelist_sep")),
            const SizedBox(
              height: 8.0,
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    maxLines: null,
                    decoration: InputDecoration(
                      errorText: msg.isEmpty ? null : translate(msg),
                    ),
                    controller: controller,
                    autofocus: true,
                  ).workaroundFreezeLinuxMint(),
                ),
              ],
            ),
            const SizedBox(
              height: 4.0,
            ),
            // NOT use Offstage to wrap LinearProgressIndicator
            if (isInProgress) const LinearProgressIndicator(),
          ],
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
}

class AddressBookTag extends StatelessWidget {
  final String name;
  final RxList<dynamic> tags;
  final Function()? onTap;
  final bool showActionMenu;

  const AddressBookTag(
      {Key? key,
      required this.name,
      required this.tags,
      this.onTap,
      this.showActionMenu = true})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    var pos = RelativeRect.fill;

    void setPosition(TapDownDetails e) {
      final x = e.globalPosition.dx;
      final y = e.globalPosition.dy;
      pos = RelativeRect.fromLTRB(x, y, x, y);
    }

    const double radius = 8;
    final isUnTagged = name == kUntagged;
    final showAction = showActionMenu && !isUnTagged;
    return GestureDetector(
      onTap: onTap,
      onTapDown: showAction ? setPosition : null,
      onSecondaryTapDown: showAction ? setPosition : null,
      onSecondaryTap: showAction ? () => _showMenu(context, pos) : null,
      onLongPress: showAction ? () => _showMenu(context, pos) : null,
      child: Obx(() => Container(
            decoration: BoxDecoration(
                color: tags.contains(name)
                    ? gFFI.abModel.getCurrentAbTagColor(name)
                    : Theme.of(context).colorScheme.background,
                borderRadius: BorderRadius.circular(4)),
            margin: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 4.0),
            padding: const EdgeInsets.symmetric(vertical: 2.0, horizontal: 6.0),
            child: IntrinsicWidth(
              child: Row(
                children: [
                  if (!isUnTagged)
                    Container(
                      width: radius,
                      height: radius,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tags.contains(name)
                              ? Colors.white
                              : gFFI.abModel.getCurrentAbTagColor(name)),
                    ).marginOnly(right: radius / 2),
                  Expanded(
                    child: Text(isUnTagged ? translate(name) : name,
                        style: TextStyle(
                            overflow: TextOverflow.ellipsis,
                            color: tags.contains(name) ? Colors.white : null)),
                  ),
                ],
              ),
            ),
          )),
    );
  }

  void _showMenu(BuildContext context, RelativeRect pos) {
    final items = [
      getEntry(translate("Rename"), () {
        renameDialog(
            oldName: name,
            validator: (String? newName) {
              if (newName == null || newName.isEmpty) {
                return translate('Can not be empty');
              }
              if (newName != name &&
                  gFFI.abModel.currentAbTags.contains(newName)) {
                return translate('Already exists');
              }
              return null;
            },
            onSubmit: (String newName) {
              if (name != newName) {
                gFFI.abModel.renameTag(name, newName);
              }
              Future.delayed(Duration.zero, () => Get.back());
            },
            onCancel: () {
              Future.delayed(Duration.zero, () => Get.back());
            });
      }),
      getEntry(translate(translate('Change Color')), () async {
        final model = gFFI.abModel;
        Color oldColor = model.getCurrentAbTagColor(name);
        Color newColor = await showColorPickerDialog(
          context,
          oldColor,
          pickersEnabled: {
            ColorPickerType.accent: false,
            ColorPickerType.wheel: true,
          },
          pickerTypeLabels: {
            ColorPickerType.primary: translate("Primary Color"),
            ColorPickerType.wheel: translate("HSV Color"),
          },
          actionButtons: ColorPickerActionButtons(
              dialogOkButtonLabel: translate("OK"),
              dialogCancelButtonLabel: translate("Cancel")),
          showColorCode: true,
        );
        if (oldColor != newColor) {
          model.setTagColor(name, newColor);
        }
      }),
      getEntry(translate("Delete"), () {
        gFFI.abModel.deleteTag(name);
        Future.delayed(Duration.zero, () => Get.back());
      }),
    ];

    mod_menu.showMenu(
      context: context,
      position: pos,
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
}

MenuEntryButton<String> getEntry(String title, VoidCallback proc) {
  return MenuEntryButton<String>(
    childBuilder: (TextStyle? style) => Text(
      title,
      style: style,
    ),
    proc: proc,
    dismissOnClicked: true,
  );
}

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
