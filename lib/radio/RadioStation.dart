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

class RadioStation
{
    final int id;
    String name;
    String url;
    String logo;

    RadioStation(this.id, this.name, this.url, [this.logo = ""]);

    Map<String, dynamic> toJson()
    => {"id": id, "name": name, "url": url, "logo": logo};

    static RadioStation? fromJson(final dynamic o)
    {
        if (o is Map && o["id"] is int && o["name"] is String && o["url"] is String)
        {
            return RadioStation(o["id"] as int, o["name"] as String, o["url"] as String,
                (o["logo"] is String) ? o["logo"] as String : "");
        }
        return null;
    }

    /// Stream addresses are compared without trailing ';' and '/' and ignoring the case
    static String normalizeUrl(final String? url)
    {
        String s = (url ?? "").trim();
        while (s.endsWith(";") || s.endsWith("/"))
        {
            s = s.substring(0, s.length - 1);
        }
        return s.toLowerCase();
    }

    @override
    String toString()
    => "RadioStation[" + id.toString() + ", " + name + ", " + url + "]";
}
