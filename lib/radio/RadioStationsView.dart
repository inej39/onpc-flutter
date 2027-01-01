/*
 * Enhanced Music Controller
 * Radio stations extension: internet radio stations played by the receiver itself via UPnP/DLNA.
 *
 * This program is free software: you can redistribute it and/or modify it under the terms of the GNU
 * General Public License as published by the Free Software Foundation, either version 3 of the License,
 * or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without
 * even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details. You should have received a copy of the GNU General
 * Public License along with this program.
 */
import "package:flutter/material.dart";
import "package:flutter/services.dart";

import "../constants/Dimens.dart";
import "../constants/Drawables.dart";
import "../constants/Strings.dart";
import "../dialogs/PopupManager.dart";
import "../iscp/StateManager.dart";
import "../utils/Pair.dart";
import "../views/UpdatableView.dart";
import "../widgets/ContextMenuListener.dart";
import "../widgets/CustomDialogEditField.dart";
import "../widgets/CustomDialogTitle.dart";
import "../widgets/CustomImageButton.dart";
import "../widgets/CustomScrollbar.dart";
import "../widgets/CustomTextLabel.dart";
import "../widgets/ReorderableItem.dart";
import "CfgRadioStations.dart";
import "RadioPlayer.dart";
import "RadioStation.dart";
import "RadioStrings.dart";

enum _RadioContextMenu
{
    EDIT,
    TO_SHORTCUTS,
    DELETE
}

/// List of internet radio stations: shown in the MEDIA tab when the "Shoutcast Radio" service is selected
class RadioStationsView extends StatefulWidget
{
    final ViewContext viewContext;
    final VoidCallback onClose;

    const RadioStationsView(this.viewContext, this.onClose, {Key? key}) : super(key: key);

    @override
    State<RadioStationsView> createState() => _RadioStationsViewState();
}

class _RadioStationsViewState extends State<RadioStationsView>
{
    CfgRadioStations get _cfg
    => widget.viewContext.configuration.radioStations;

    void _toast(final String message)
    {
        PopupManager.showToast(message, toastKey: widget.viewContext.toastKey);
    }

    @override
    Widget build(BuildContext context)
    {
        final ThemeData td = widget.viewContext.getThemeData();
        final Color? iconColor = td.textTheme.titleMedium!.color;
        final List<RadioStation> stations = _cfg.stations;

        final Widget header = Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(children: [
                IconButton(
                    icon: Icon(Icons.arrow_back, color: iconColor),
                    onPressed: widget.onClose),
                Expanded(child: CustomTextLabel.normal(RadioStrings.title)),
                IconButton(
                    icon: Icon(Icons.add, color: iconColor),
                    tooltip: RadioStrings.add,
                    onPressed: ()
                    => _showEditDialog(context, null)),
                IconButton(
                    icon: Icon(Icons.content_paste, color: iconColor),
                    tooltip: RadioStrings.importList,
                    onPressed: _import),
                IconButton(
                    icon: Icon(Icons.content_copy, color: iconColor),
                    tooltip: RadioStrings.exportList,
                    onPressed: _export),
            ]));

        final Widget body;
        if (stations.isEmpty)
        {
            body = Center(child: Padding(
                padding: const EdgeInsets.all(16),
                child: CustomTextLabel.small(RadioStrings.howto, textAlign: TextAlign.center)));
        }
        else
        {
            final List<Widget> rows = [];
            for (int i = 0; i < stations.length; i++)
            {
                rows.add(_buildRow(context, i, stations[i]));
            }
            body = CustomScrollbar(
                child: ReorderableListView(
                    primary: true,
                    onReorderItem: (int oldIndex, int newIndex)
                    {
                        setState(()
                        {
                            _cfg.move(oldIndex, newIndex);
                        });
                    },
                    reverse: false,
                    scrollDirection: Axis.vertical,
                    children: rows
                )
            );
        }
        return Column(children: [header, Expanded(flex: 1, child: body)]);
    }

    Widget _buildRow(final BuildContext context, final int index, final RadioStation s)
    {
        final Widget w = ContextMenuListener<_RadioContextMenu>(
            child: Padding(padding: ListDimens.verticalPadding(widget.viewContext.configuration.appSettings.textSize), child:
                MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    removeBottom: true,
                    removeLeft: true,
                    removeRight: true,
                    child: ListTile(
                        contentPadding: EdgeInsets.symmetric(horizontal: ListDimens.horizontalPadding),
                        dense: true,
                        leading: CustomImageButton.normal(
                            Drawables.media_item_radio, null,
                            isEnabled: false,
                            padding: ActivityDimens.noPadding,
                        ),
                        title: CustomTextLabel.normal(s.name),
                        onTap: ()
                        => _play(s)
                    ),
                )
            ),
            menuName: s.name + ":",
            menuItems: [
                Pair(RadioStrings.edit, _RadioContextMenu.EDIT),
                Pair(RadioStrings.toShortcuts, _RadioContextMenu.TO_SHORTCUTS),
                Pair(RadioStrings.delete, _RadioContextMenu.DELETE)
            ],
            onItemSelected: (BuildContext c, _RadioContextMenu m)
            => _onContextItemSelected(context, m, s)
        );
        return ReorderableItem(key: Key(s.id.toString()), child: w);
    }

    void _play(final RadioStation s)
    {
        final StateManager sm = widget.viewContext.stateManager;
        RadioPlayer.instance.play(sm, s.name, s.url, logo: s.logo);
        if (widget.viewContext.configuration.autoSwitchMain)
        {
            sm.triggerStateEvent(RadioPlayer.OPEN_LISTEN_EVENT);
        }
    }

    void _onContextItemSelected(final BuildContext context, final _RadioContextMenu m, final RadioStation s)
    {
        switch (m)
        {
            case _RadioContextMenu.EDIT:
                _showEditDialog(context, s);
                break;
            case _RadioContextMenu.TO_SHORTCUTS:
                final StateManager sm = widget.viewContext.stateManager;
                final bool added = widget.viewContext.configuration.favoriteShortcuts.addRadioShortcut(
                    s.name, s.url, sm.protoType);
                _toast(added ? RadioStrings.shortcutAdded : RadioStrings.shortcutExists);
                if (added)
                {
                    sm.triggerStateEvent(StateManager.SHORTCUT_CHANGE_EVENT);
                }
                break;
            case _RadioContextMenu.DELETE:
                setState(()
                {
                    _cfg.delete(s);
                });
                break;
        }
    }

    void _import()
    {
        Clipboard.getData(Clipboard.kTextPlain).then((ClipboardData? data)
        {
            final int n = _cfg.importFromText(data?.text ?? "");
            _toast(RadioStrings.imported(n));
            if (mounted)
            {
                setState(()
                {
                });
            }
        });
    }

    void _export()
    {
        Clipboard.setData(ClipboardData(text: _cfg.exportToText()));
        _toast(RadioStrings.exported);
    }

    void _showEditDialog(final BuildContext context, final RadioStation? s)
    {
        final TextEditingController nameC = TextEditingController(text: s?.name ?? "");
        final TextEditingController urlC = TextEditingController(text: s?.url ?? "");
        final TextEditingController logoC = TextEditingController(text: s?.logo ?? "");

        final ThemeData td = widget.viewContext.getThemeData();
        final Widget dialog = AlertDialog(
            title: CustomDialogTitle(s == null ? RadioStrings.add : RadioStrings.edit, Drawables.drawer_edit_item),
            contentPadding: DialogDimens.contentPadding,
            content: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: ListBody(children: [
                    CustomDialogEditField(nameC, textLabel: RadioStrings.stationName, isFocused: true, autoCorrect: true),
                    CustomDialogEditField(urlC, textLabel: RadioStrings.stationUrl),
                    CustomDialogEditField(logoC, textLabel: RadioStrings.stationLogo),
                ])),
            actions: <Widget>[
                TextButton(
                    child: Text(Strings.action_cancel.toUpperCase(), style: td.textTheme.labelLarge),
                    onPressed: ()
                    {
                        Navigator.of(context, rootNavigator: true).pop();
                    }),
                TextButton(
                    child: Text(Strings.action_ok.toUpperCase(), style: td.textTheme.labelLarge),
                    onPressed: ()
                    {
                        final String url = urlC.text.trim();
                        final String logo = logoC.text.trim();
                        final String lowerUrl = url.toLowerCase();
                        final String lowerLogo = logo.toLowerCase();
                        if (!lowerUrl.startsWith("http://") && !lowerUrl.startsWith("https://"))
                        {
                            _toast(RadioStrings.invalidUrl);
                            return;
                        }
                        if (logo.isNotEmpty && !lowerLogo.startsWith("http://") && !lowerLogo.startsWith("https://"))
                        {
                            _toast(RadioStrings.invalidUrl);
                            return;
                        }
                        final String name = nameC.text.trim().isEmpty ? url : nameC.text.trim();
                        setState(()
                        {
                            if (s == null)
                            {
                                _cfg.add(name, url, logo);
                            }
                            else
                            {
                                _cfg.update(s, name, url, logo);
                                RadioPlayer.instance.invalidateLogo(s);
                            }
                        });
                        Navigator.of(context, rootNavigator: true).pop();
                    }),
            ]);
        widget.viewContext.showRootDialog(context, dialog);
    }
}
