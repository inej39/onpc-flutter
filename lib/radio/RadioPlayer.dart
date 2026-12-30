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

import "../iscp/State.dart" as remote_state;
import "../iscp/StateManager.dart";
import "../iscp/messages/InputSelectorMsg.dart";
import "../iscp/messages/PlayStatusMsg.dart";
import "../iscp/messages/PowerStatusMsg.dart";
import "../utils/Logging.dart";
import "CfgRadioStations.dart";
import "RadioLogos.dart";
import "RadioStation.dart";
import "RadioStrings.dart";
import "UpnpRenderer.dart";

/// Knows which radio station (started from this app) is played by the receiver.
/// The receiver pulls the stream itself, so the only way to recognize it is to remember what we started
/// and to check it later via UPnP.
class RadioPlayer
{
    static const String RADIO_EVENT = "RADIO_EVENT";
    static const String OPEN_LISTEN_EVENT = "RADIO_OPEN_LISTEN";
    static const int GRACE_MS = 30000;

    static final RadioPlayer instance = RadioPlayer._internal();

    RadioPlayer._internal();

    CfgRadioStations? _cfg;
    void Function(String event)? _onEvent;
    void Function(String message)? _onMessage;

    String? _name;
    String? _url;
    RadioStation? _current;
    int _startedAt = 0;
    int _lastLookup = 0;
    int _lastVerify = 0;
    // set when something else was started: the station is then not guessed again via UPnP
    bool _blocked = false;
    bool _wasPlaying = false;
    int _armedUntil = 0;
    String _armedSignature = "";
    final Set<int> _logoRequested = {};

    void init(final CfgRadioStations cfg, final void Function(String event) onEvent,
        final void Function(String message) onMessage)
    {
        _cfg = cfg;
        _onEvent = onEvent;
        _onMessage = onMessage;
    }

    int _now()
    => DateTime.now().millisecondsSinceEpoch;

    void _fire(final String event)
    {
        _onEvent?.call(event);
    }

    // ---- helpers
    static bool _isNet(final remote_state.State state)
    {
        final InputSelector k = state.mediaListState.inputType.key;
        return k == InputSelector.NET || k == InputSelector.DCP_NET;
    }

    static int _seconds(final String s)
    {
        try
        {
            final List<int> p = s.trim().split(":").map((e)
            => int.parse(e)).toList();
            if (p.length == 3)
            {
                return p[0] * 3600 + p[1] * 60 + p[2];
            }
            if (p.length == 2)
            {
                return p[0] * 60 + p[1];
            }
        }
        catch (e)
        {
            // not a time, e.g. "--:--:--" for a live stream
        }
        return -1;
    }

    /// A live radio stream has no duration, while a file from NAS or USB always has one
    static bool _hasDuration(final remote_state.State state)
    => _seconds(state.trackState.maxTime) > 0;

    static String _signature(final remote_state.State state)
    => state.trackState.title + "|" + state.trackState.artist + "|" + state.trackState.album;

    // ---- current station
    /// The station shown on the main screen, or null if the receiver plays something else
    RadioStation? stationFor(final remote_state.State state)
    {
        if (_name == null || _url == null)
        {
            return null;
        }
        final RadioStation? known = _cfg?.findByUrl(_url);
        if (_startedAt != 0 && _now() - _startedAt < GRACE_MS)
        {
            return known ?? _current;
        }
        if (!state.isOn || !_isNet(state) || state.playbackState.playStatus == PlayStatus.STOP || _hasDuration(state))
        {
            // the previous station is not played anymore (a pause keeps it)
            _name = null;
            _url = null;
            _current = null;
            return null;
        }
        return known ?? _current;
    }

    /// Something else was started: forget the station and do not guess it again via UPnP
    void clear()
    {
        _name = null;
        _url = null;
        _current = null;
        _blocked = true;
    }

    // ---- logos
    /// Returns the logo address of the station (empty if unknown). An unknown logo is searched in background
    String logoFor(final RadioStation st)
    {
        if (st.logo.isEmpty && _logoRequested.add(st.id))
        {
            _findLogo(st);
        }
        return st.logo;
    }

    void invalidateLogo(final RadioStation st)
    {
        _logoRequested.remove(st.id);
    }

    Future<void> _findLogo(final RadioStation st) async
    {
        try
        {
            final String logo = await RadioLogos.findLogo(st.name, st.url);
            if (logo.isNotEmpty && st.logo.isEmpty)
            {
                _cfg?.setLogo(st, logo);
                _fire(RADIO_EVENT);
            }
        }
        catch (e)
        {
            Logging.info(this, "Radio logo failed: " + e.toString());
        }
    }

    // ---- start
    Future<void> play(final StateManager sm, final String name, final String url, {final String logo = ""}) async
    {
        final remote_state.State state = sm.state;
        if (!state.isConnected)
        {
            _onMessage?.call(RadioStrings.notConnected);
            return;
        }
        final String host = sm.getConnection().getHost;
        final bool wasOn = state.isOn;
        if (!wasOn)
        {
            // wake the receiver up; the stream is sent via UPnP once it is booted
            sm.sendMessage(PowerStatusMsg.output(state.getActiveZone, PowerStatus.ON));
        }
        _blocked = false;
        _name = name;
        _url = url;
        _current = _cfg?.findByUrl(url) ?? RadioStation(-1, name, url, logo);
        _startedAt = _now();
        _onMessage?.call(RadioStrings.playing(name));
        _fire(RADIO_EVENT);

        final int attempts = wasOn ? 1 : 8;
        String last = "";
        for (int i = 0; i < attempts; i++)
        {
            try
            {
                if (i > 0)
                {
                    await Future.delayed(const Duration(seconds: 2));
                }
                await UpnpRenderer.play(host, url, name);
                return;
            }
            catch (e)
            {
                last = e.toString();
            }
        }
        if (_url == url)
        {
            _name = null;
            _url = null;
            _current = null;
            _fire(RADIO_EVENT);
        }
        Logging.info(this, "Radio playback failed: " + last);
        _onMessage?.call(RadioStrings.failed(last));
    }

    // ---- recognize and verify via UPnP
    /// After the app was restarted the receiver may already play one of the saved stations
    void lookup(final remote_state.State state, final StateManager sm)
    {
        if (_blocked || _name != null || !state.isOn || !_isNet(state) || _hasDuration(state))
        {
            return;
        }
        final int now = _now();
        final CfgRadioStations? cfg = _cfg;
        if (cfg == null || cfg.stations.isEmpty || now - _lastLookup < 15000)
        {
            return;
        }
        _lastLookup = now;
        _lookup(sm.getConnection().getHost, cfg);
    }

    Future<void> _lookup(final String host, final CfgRadioStations cfg) async
    {
        try
        {
            final List<String> r = await UpnpRenderer.query(host);
            final String t = r[0].toUpperCase();
            if (t != "PLAYING" && t != "TRANSITIONING")
            {
                return;
            }
            final RadioStation? st = cfg.findByUrl(r[1]);
            if (st != null && _name == null && !_blocked)
            {
                _name = st.name;
                _url = st.url;
                _current = st;
                _startedAt = 0;
                _fire(RADIO_EVENT);
            }
        }
        catch (e)
        {
            Logging.info(this, "Radio lookup failed: " + e.toString());
        }
    }

    /// Checks via UPnP that the receiver still plays the station; otherwise the station is forgotten
    void verify(final remote_state.State state, final StateManager sm, {final bool force = false})
    {
        final String? url = _url;
        if (_name == null || url == null)
        {
            return;
        }
        final int now = _now();
        if (_startedAt != 0 && now - _startedAt < GRACE_MS)
        {
            return;
        }
        if (!force && now - _lastVerify < 20000)
        {
            return;
        }
        _lastVerify = now;
        _verify(sm.getConnection().getHost, url);
    }

    static String _hostOf(final String url)
    {
        try
        {
            return Uri.parse(url).host.toLowerCase();
        }
        catch (e)
        {
            return "";
        }
    }

    Future<void> _verify(final String host, final String url) async
    {
        try
        {
            final List<String> r = await UpnpRenderer.query(host);
            final String t = r[0].toUpperCase();
            final bool playing = (t == "PLAYING" || t == "TRANSITIONING");
            final bool ours = playing && (r[1].isEmpty
                || RadioStation.normalizeUrl(r[1]) == RadioStation.normalizeUrl(url)
                || _hostOf(r[1]) == _hostOf(url));
            if (!ours && _url == url)
            {
                clear();
                _fire(RADIO_EVENT);
            }
        }
        catch (e)
        {
            Logging.info(this, "Radio verify failed: " + e.toString());
        }
    }

    // ---- go to the main screen when playback starts
    /// Called when the user selects a track: the main screen is shown when the new track starts
    void armAutoSwitch(final remote_state.State state)
    {
        _armedSignature = _signature(state);
        _armedUntil = _now() + 60000;
    }

    /// Called after every state change; returns true when the main (Listen) tab has to be shown
    bool onStateChanged(final remote_state.State state, final StateManager sm,
        {required final bool initial, required final bool autoSwitch})
    {
        final bool playing = state.isConnected && state.isOn && state.isPlaying;
        final bool started = playing && !_wasPlaying;
        final bool armed = _now() < _armedUntil;
        final bool trackChanged = armed && playing && _signature(state) != _armedSignature;
        _wasPlaying = playing;
        if (started || trackChanged)
        {
            _armedUntil = 0;
        }
        if (playing)
        {
            lookup(state, sm);
            verify(state, sm, force: started);
        }
        return autoSwitch && ((started && !initial) || trackChanged);
    }
}
