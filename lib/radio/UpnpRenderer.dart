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

import "dart:async";
import "dart:convert";
import "dart:io";

class UpnpException implements Exception
{
    final String message;

    UpnpException(this.message);

    @override
    String toString()
    => message;
}

/// Sends a stream URL to a UPnP MediaRenderer (AVTransport). The renderer pulls the stream itself,
/// this device is only used to send the command.
class UpnpRenderer
{
    static const String AVT_ST = "urn:schemas-upnp-org:service:AVTransport:1";
    static const int SSDP_PORT = 1900;
    static const Duration TIMEOUT = Duration(seconds: 5);

    // host -> AVTransport control URL
    static final Map<String, String> _controlUrls = {};

    static String escape(final String s)
    => s.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;")
        .replaceAll('"', "&quot;").replaceAll("'", "&apos;");

    static String unescape(final String s)
    => s.replaceAll("&lt;", "<").replaceAll("&gt;", ">").replaceAll("&quot;", '"')
        .replaceAll("&apos;", "'").replaceAll("&amp;", "&");

    static String buildDidl(final String url, final String title)
    {
        final String mime = url.toLowerCase().contains("aac") ? "audio/aac" : "audio/mpeg";
        return '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" '
            'xmlns:dc="http://purl.org/dc/elements/1.1/" '
            'xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
            '<item id="0" parentID="-1" restricted="1">'
            '<dc:title>' + escape(title) + '</dc:title>'
            '<upnp:class>object.item.audioItem.audioBroadcast</upnp:class>'
            '<res protocolInfo="http-get:*:' + mime + ':*">' + escape(url) + '</res>'
            '</item></DIDL-Lite>';
    }

    static Future<String> _ssdpLocation(final String host) async
    {
        final RawDatagramSocket socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
        try
        {
            final List<int> request = ascii.encode("M-SEARCH * HTTP/1.1\r\n"
                "HOST: 239.255.255.250:" + SSDP_PORT.toString() + "\r\n"
                "MAN: \"ssdp:discover\"\r\n"
                "MX: 1\r\n"
                "ST: " + AVT_ST + "\r\n\r\n");
            final Completer<String> completer = Completer<String>();
            final StreamSubscription<RawSocketEvent> subscription = socket.listen((RawSocketEvent event)
            {
                if (event != RawSocketEvent.read)
                {
                    return;
                }
                final Datagram? d = socket.receive();
                if (d == null || d.address.address != host)
                {
                    return;
                }
                final String text = ascii.decode(d.data, allowInvalid: true);
                final RegExpMatch? m = RegExp(r"^LOCATION:\s*(\S+)", caseSensitive: false, multiLine: true).firstMatch(text);
                if (m != null && m.group(1) != null && !completer.isCompleted)
                {
                    completer.complete(m.group(1)!);
                }
            });
            // unicast to the receiver first, then multicast as a fallback
            socket.send(request, InternetAddress(host), SSDP_PORT);
            socket.send(request, InternetAddress("239.255.255.250"), SSDP_PORT);
            try
            {
                return await completer.future.timeout(const Duration(milliseconds: 2500));
            }
            on TimeoutException
            {
                throw UpnpException("UPnP renderer did not answer at " + host);
            }
            finally
            {
                await subscription.cancel();
            }
        }
        finally
        {
            socket.close();
        }
    }

    static Future<String> _readBody(final HttpClientResponse response) async
    {
        final List<int> bytes = await response.fold<List<int>>(<int>[], (List<int> a, List<int> b)
        {
            a.addAll(b);
            return a;
        });
        return utf8.decode(bytes, allowMalformed: true);
    }

    static Future<String> _httpGet(final String url) async
    {
        final HttpClient client = HttpClient();
        client.connectionTimeout = TIMEOUT;
        try
        {
            final HttpClientRequest request = await client.getUrl(Uri.parse(url));
            final HttpClientResponse response = await request.close().timeout(TIMEOUT);
            if (response.statusCode != 200)
            {
                throw UpnpException("HTTP " + response.statusCode.toString());
            }
            return await _readBody(response).timeout(TIMEOUT);
        }
        finally
        {
            client.close(force: true);
        }
    }

    static Future<String> _discoverControlUrl(final String host) async
    {
        final String location = await _ssdpLocation(host);
        final String xml = await _httpGet(location);
        for (RegExpMatch s in RegExp(r"<service>(.*?)</service>", dotAll: true).allMatches(xml))
        {
            final String service = s.group(1) ?? "";
            if (service.contains("urn:schemas-upnp-org:service:AVTransport:"))
            {
                final RegExpMatch? ctrl = RegExp(r"<controlURL>(.*?)</controlURL>", dotAll: true).firstMatch(service);
                if (ctrl != null)
                {
                    final RegExpMatch? base = RegExp(r"<URLBase>(.*?)</URLBase>").firstMatch(xml);
                    final String baseUrl = (base != null) ? base.group(1)!.trim() : location;
                    return Uri.parse(baseUrl).resolve(ctrl.group(1)!.trim()).toString();
                }
            }
        }
        throw UpnpException("AVTransport service not found on " + host);
    }

    static Future<String> _soap(final String controlUrl, final String action, final String args) async
    {
        final String body = '<?xml version="1.0" encoding="utf-8"?>'
            '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
            's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>'
            '<u:' + action + ' xmlns:u="' + AVT_ST + '">' + args + '</u:' + action + '>'
            '</s:Body></s:Envelope>';
        final List<int> data = utf8.encode(body);
        final HttpClient client = HttpClient();
        client.connectionTimeout = TIMEOUT;
        try
        {
            final HttpClientRequest request = await client.postUrl(Uri.parse(controlUrl));
            request.headers.set("Content-Type", 'text/xml; charset="utf-8"');
            request.headers.set("SOAPACTION", '"' + AVT_ST + '#' + action + '"', preserveHeaderCase: true);
            request.contentLength = data.length;
            request.add(data);
            final HttpClientResponse response = await request.close().timeout(TIMEOUT);
            final String text = await _readBody(response).timeout(TIMEOUT);
            if (response.statusCode < 200 || response.statusCode >= 300)
            {
                throw UpnpException(action + ": HTTP " + response.statusCode.toString());
            }
            return text;
        }
        finally
        {
            client.close(force: true);
        }
    }

    static Future<String> _control(final String host) async
    {
        String? c = _controlUrls[host];
        if (c == null)
        {
            c = await _discoverControlUrl(host);
            _controlUrls[host] = c;
        }
        return c;
    }

    static Future<void> _playInternal(final String control, final String url, final String title) async
    {
        try
        {
            await _soap(control, "Stop", "<InstanceID>0</InstanceID>");
        }
        on Exception
        {
            // nothing was playing
        }
        await _soap(control, "SetAVTransportURI",
            "<InstanceID>0</InstanceID><CurrentURI>" + escape(url) + "</CurrentURI>"
            "<CurrentURIMetaData>" + escape(buildDidl(url, title)) + "</CurrentURIMetaData>");
        await _soap(control, "Play", "<InstanceID>0</InstanceID><Speed>1</Speed>");
    }

    /// Starts the stream on the receiver
    static Future<void> play(final String host, final String url, final String title) async
    {
        try
        {
            await _playInternal(await _control(host), url, title);
        }
        on Exception
        {
            // the cached control URL may be stale: discover it again
            _controlUrls.remove(host);
            await _playInternal(await _control(host), url, title);
        }
    }

    static String _tag(final String xml, final String name)
    {
        final RegExpMatch? m = RegExp("<" + name + r">(.*?)</" + name + ">", dotAll: true).firstMatch(xml);
        return (m != null) ? (m.group(1) ?? "").trim() : "";
    }

    /// Returns [transport state, current URI] of the renderer
    static Future<List<String>> query(final String host) async
    {
        final String control = await _control(host);
        final String info = await _soap(control, "GetTransportInfo", "<InstanceID>0</InstanceID>");
        final String media = await _soap(control, "GetMediaInfo", "<InstanceID>0</InstanceID>");
        return [_tag(info, "CurrentTransportState"), unescape(_tag(media, "CurrentURI"))];
    }
}
