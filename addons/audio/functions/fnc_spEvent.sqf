#include "..\script_component.hpp"
/*
 * Author: Raz
 * Client side. Spotify callbacks from the extension (see extension/src/spotify.rs):
 *   sp_status id|state|detail, sp_track id|uri|title|artist|durationMs,
 *   sp_state id|uri|playing|positionMs, sp_linked ok|user or error|reason.
 * The host's PC forwards what the phone plays to the server, so others can Listen Together.
 *
 * Arguments:
 * 0: Function <STRING>
 * 1: Data <STRING>
 *
 * Return Value:
 * None
 */

params ["_function", "_data"];

// splitString drops empty fields; these must stay in place
private _parts = [];
private _rest = _data;
private _at = _rest find "|";
while {_at >= 0} do {
    _parts pushBack (_rest select [0, _at]);
    _rest = _rest select [_at + 1];
    _at = _rest find "|";
};
_parts pushBack _rest;

if (_function == "sp_linked") exitWith {
    _parts params ["_result", ["_detail", ""]];
    if (_result == "ok") then {
        GVAR(spLinked) = true;
        systemChat format ["Speaker: Spotify linked (%1). Your speakers now show up in the Spotify app, and you can hear other players' Spotify speakers.", _detail];
        call FUNC(resyncAll);
    } else {
        systemChat format ["Speaker: Spotify login failed (%1)", _detail];
    };
};

_parts params ["_id", ["_a", ""], ["_b", ""], ["_c", ""], ["_d", ""]];
private _speaker = objectFromNetId _id;
if (isNull _speaker) exitWith {};
private _role = _speaker getVariable ["btspk_spRole", ""];
private _name = _speaker getVariable ["btspk_spName", "the speaker"];

// Tells the server what the phone plays (title, artist and position for everyone else)
private _report = {
    (_speaker getVariable ["btspk_spTrack", []]) params [["_uri", ""], ["_title", ""], ["_artist", ""], ["_duration", 0]];
    (_speaker getVariable ["btspk_spPlay", []]) params [["_playUri", ""], ["_playing", false], ["_position", 0]];
    if (_uri == "") then { _uri = _playUri; };
    if (_uri == "") exitWith {};
    [QEGVAR(common,command), [_speaker, player, "spstate", [_uri, _title, _artist, _duration, _playing, _position]]] call CBA_fnc_serverEvent;
};

switch (_function) do {
    case "sp_status": {
        diag_log format ["Bluetooth Speaker: Spotify %1: %2 %3", _speaker, _a, _b];
        if (_role != "host") exitWith {
            if (_role == "follow" && {_a == "error"} && {!(_speaker getVariable ["btspk_spWarned", false])}) then {
                _speaker setVariable ["btspk_spWarned", true];
                systemChat format ["Speaker: Listen Together could not play this Spotify track (%1)", _b];
            };
        };
        switch (_a) do {
            case "waiting": {
                private _text = [
                    "Speaker: open Spotify on your phone (same Wi-Fi as this PC) and pick ""%1"" in the devices list. To make it show up anywhere, link your account: speaker menu > Spotify.",
                    "Speaker: connecting ""%1"" to Spotify..."
                ] select GVAR(spLinked);
                systemChat format [_text, _name];
            };
            case "connected": {
                GVAR(spLinked) = true; // the login is saved now
                if !(_speaker getVariable ["btspk_spReady", false]) then {
                    _speaker setVariable ["btspk_spReady", true];
                    systemChat format ["Speaker: ""%1"" is ready. In the Spotify app, tap the devices icon and pick it.", _name];
                };
            };
            case "client": { systemChat format ["Speaker: %1 is now playing on ""%2""", _b, _name]; };
            case "unavailable": { systemChat "Speaker: Spotify can't play this track here (not available)."; };
            case "error": { systemChat format ["Speaker: Spotify error: %1", _b]; };
            case "stopped": { _speaker setVariable ["btspk_spReady", false]; };
        };
    };
    case "sp_track": {
        if (_role != "host") exitWith {};
        _speaker setVariable ["btspk_spTrack", [_a, _b, _c, parseNumber _d]];
        call _report;
        private _range = (missionNamespace getVariable [getText (configOf _speaker >> "btspk_rangeSetting"), getNumber (configOf _speaker >> "btspk_range")]) max 1;
        if (EGVAR(common,notifications) > 0 && {player distance _speaker < _range}) then {
            private _message = format ["Speaker: now playing %1 (Spotify)", [_b, format ["%1 - %2", _b, _c]] select (_c != "")];
            if (EGVAR(common,notifications) == 1) then { systemChat _message } else { hintSilent _message };
        };
    };
    case "sp_state": {
        if (_role != "host") exitWith {};
        _speaker setVariable ["btspk_spPlay", [_a, _b == "1", parseNumber _c]];
        call _report;
    };
};
