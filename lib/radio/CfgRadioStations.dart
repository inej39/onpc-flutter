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

import "dart:convert";

import "package:shared_preferences/shared_preferences.dart";

import "../config/CfgModule.dart";
import "../iscp/StateManager.dart";
import "../utils/Logging.dart";
import "../utils/Pair.dart";
import "RadioStation.dart";

class CfgRadioStations extends CfgModule
{
    static const Pair<String, String> RADIO_STATIONS = Pair<String, String>("radio_stations_json", "[]");

    final List<RadioStation> _stations = [];

    CfgRadioStations(SharedPreferences preferences) : super(preferences);

    List<RadioStation> get stations
    => _stations;

    @override
    void read()
    {
        _stations.clear();
        try
        {
            final dynamic json = jsonDecode(getString(RADIO_STATIONS));
            if (json is List)
            {
                for (dynamic o in json)
                {
                    final RadioStation? s = RadioStation.fromJson(o);
                    if (s != null)
                    {
                        _stations.add(s);
                    }
                }
            }
        }
        catch (e)
        {
            Logging.info(this, "Can not read radio stations: " + e.toString());
        }
    }

    @override
    void setReceiverInformation(StateManager stateManager)
    {
        // nothing to do
    }

    void _save()
    {
        saveStringParameter(RADIO_STATIONS, jsonEncode(_stations.map((s) => s.toJson()).toList()));
    }

    int _nextId()
    {
        int max = 0;
        for (RadioStation s in _stations)
        {
            if (s.id > max)
            {
                max = s.id;
            }
        }
        return max + 1;
    }

    RadioStation add(final String name, final String url, final String logo)
    {
        final RadioStation s = RadioStation(_nextId(), name, url, logo);
        _stations.add(s);
        _save();
        return s;
    }

    void update(final RadioStation s, final String name, final String url, final String logo)
    {
        s.name = name;
        s.url = url;
        s.logo = logo;
        _save();
    }

    void setLogo(final RadioStation s, final String logo)
    {
        s.logo = logo;
        _save();
    }

    void delete(final RadioStation s)
    {
        _stations.remove(s);
        _save();
    }

    void move(final int from, final int to)
    {
        if (from != to && from >= 0 && to >= 0 && from < _stations.length && to < _stations.length)
        {
            _stations.insert(to, _stations.removeAt(from));
            _save();
        }
    }

    RadioStation? findByUrl(final String? url)
    {
        if (url == null)
        {
            return null;
        }
        final String target = RadioStation.normalizeUrl(url);
        for (RadioStation s in _stations)
        {
            if (RadioStation.normalizeUrl(s.url) == target)
            {
                return s;
            }
        }
        return null;
    }

    /// One station per line: "name | url"
    String exportToText()
    {
        final StringBuffer sb = StringBuffer();
        for (RadioStation s in _stations)
        {
            sb.write(s.name + " | " + s.url + "\n");
        }
        return sb.toString();
    }

    /// Returns the number of imported stations, known addresses are skipped
    int importFromText(final String text)
    {
        int count = 0;
        for (String raw in text.split(RegExp(r"\r?\n")))
        {
            final String line = raw.trim();
            if (line.isEmpty || line.startsWith("#"))
            {
                continue;
            }
            String name;
            String url;
            final int sep = line.lastIndexOf("|");
            if (sep > 0)
            {
                name = line.substring(0, sep).trim();
                url = line.substring(sep + 1).trim();
            }
            else
            {
                url = line;
                name = line.replaceFirst(RegExp(r"^https?://"), "").replaceFirst(RegExp(r"[/:?;].*$"), "");
            }
            final String lower = url.toLowerCase();
            if (!lower.startsWith("http://") && !lower.startsWith("https://"))
            {
                continue;
            }
            if (findByUrl(url) != null)
            {
                continue;
            }
            _stations.add(RadioStation(_nextId(), name.isEmpty ? url : name, url, ""));
            count++;
        }
        if (count > 0)
        {
            _save();
        }
        return count;
    }
}
