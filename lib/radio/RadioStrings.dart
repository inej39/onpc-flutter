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

import "../constants/Strings.dart";

/// Strings of the radio extension (English and Russian, other languages use English)
class RadioStrings
{
    static String _t(final String en, final String ru)
    => (Strings.language == 1) ? ru : en;

    static String get title
    => "Shoutcast Radio";

    static String get add
    => _t("Add station", "Добавить станцию");

    static String get importList
    => _t("Import from clipboard", "Импорт из буфера обмена");

    static String get exportList
    => _t("Export to clipboard", "Экспорт в буфер обмена");

    static String get edit
    => _t("Edit", "Изменить");

    static String get delete
    => _t("Delete", "Удалить");

    static String get toShortcuts
    => _t("Add to Shortcuts", "Добавить в ярлыки");

    static String get shortcutAdded
    => _t("Added to Shortcuts", "Добавлено в ярлыки");

    static String get shortcutExists
    => _t("Already in Shortcuts", "Уже есть в ярлыках");

    static String get howto
    => _t("No stations yet. Use the buttons above to add a station (name and stream URL) "
        "or import a list of lines \"name | url\" from the clipboard.",
        "Станций пока нет. Кнопками сверху добавьте станцию (название и ссылку на поток) "
        "или вставьте из буфера обмена список строк «название | ссылка».");

    static String get stationName
    => _t("Station name", "Название станции");

    static String get stationUrl
    => _t("Stream URL (http://...)", "Ссылка на поток (http://...)");

    static String get stationLogo
    => _t("Logo URL (optional, found automatically if empty)", "Логотип, URL (необязательно, иначе найдётся сам)");

    static String get invalidUrl
    => _t("URL must start with http:// or https://", "Ссылка должна начинаться с http:// или https://");

    static String get notConnected
    => _t("Receiver is not connected", "Ресивер не подключён");

    static String playing(final String name)
    => _t("Playing: ", "Воспроизведение: ") + name;

    static String failed(final String reason)
    => _t("Playback failed: ", "Не удалось запустить: ") + reason;

    static String imported(final int n)
    => _t("Imported: ", "Импортировано: ") + n.toString();

    static String get exported
    => _t("List copied to clipboard", "Список скопирован в буфер обмена");

    static String get autoSwitch
    => _t("Switch to the Listen tab when playback starts", "Переходить на вкладку «Музыка» при начале воспроизведения");

    static String get sleepTimer
    => _t("Sleep timer", "Таймер сна");

    static String get off
    => _t("Off", "Выкл");

    static String get minutes
    => _t("min", "мин");

    static String get ok
    => "OK";

    static String get cancel
    => _t("Cancel", "Отмена");
}
