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
import "dart:io";

/// Station logos: the address is either entered by the user or found in the radio-browser.info directory
class RadioLogos
{
    static const List<String> API_SERVERS = ["de1", "de2", "nl1", "at1"];
    static const Duration TIMEOUT = Duration(seconds: 8);

    static Future<String> findLogo(final String name, final String streamUrl) async
    {
        String logo = _firstFavicon(await _queryApi("byurl?url=" + Uri.encodeQueryComponent(streamUrl)), null);
        if (logo.isEmpty)
        {
            logo = _firstFavicon(await _queryApi(
                "search?limit=10&hidebroken=true&order=votes&reverse=true&name=" + Uri.encodeQueryComponent(name)), name);
        }
        return logo;
    }

    static Future<List<dynamic>> _queryApi(final String path) async
    {
        for (String server in API_SERVERS)
        {
            try
            {
                final String body = await _get("https://" + server + ".api.radio-browser.info/json/stations/" + path);
                final dynamic json = jsonDecode(body);
                if (json is List)
                {
                    return json;
                }
            }
            catch (e)
            {
                // try the next server
            }
        }
        return [];
    }

    static String _firstFavicon(final List<dynamic> items, final String? preferredName)
    {
        String fallback = "";
        for (dynamic item in items)
        {
            if (item is! Map)
            {
                continue;
            }
            final String favicon = (item["favicon"] is String) ? (item["favicon"] as String).trim() : "";
            if (!favicon.toLowerCase().startsWith("http"))
            {
                continue;
            }
            final String itemName = (item["name"] is String) ? (item["name"] as String).trim() : "";
            if (preferredName == null || preferredName.toLowerCase() == itemName.toLowerCase())
            {
                return favicon;
            }
            if (fallback.isEmpty)
            {
                fallback = favicon;
            }
        }
        return fallback;
    }

    static Future<String> _get(final String url) async
    {
        final HttpClient client = HttpClient();
        client.connectionTimeout = TIMEOUT;
        client.userAgent = "onpc-radio/1.0";
        try
        {
            final HttpClientRequest request = await client.getUrl(Uri.parse(url));
            final HttpClientResponse response = await request.close().timeout(TIMEOUT);
            if (response.statusCode != 200)
            {
                throw HttpException("HTTP " + response.statusCode.toString());
            }
            final List<int> bytes = await response.fold<List<int>>(<int>[], (List<int> a, List<int> b)
            {
                a.addAll(b);
                return a;
            }).timeout(TIMEOUT);
            return utf8.decode(bytes, allowMalformed: true);
        }
        finally
        {
            client.close(force: true);
        }
    }
}
