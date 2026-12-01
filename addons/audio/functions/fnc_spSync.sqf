#include "..\script_component.hpp"
/*
 * Author: Raz
 * Client side. Brings this PC in line with a Spotify speaker's state:
 *  - you are the host: your extension runs the speaker's Spotify Connect device (shown in the
 *    Spotify app's device list) and its sound comes out of the speaker;
 *  - someone else hosts it: with a linked Premium account and Listen Together on, your extension
 *    plays the same track at the same moment from your own account. Otherwise you hear nothing.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 * 1: Speaker on <BOOL> (default: read from the object)
 *
 * Return Value:
 * None
 */

params ["_speaker", ["_on", nil]];

if (isNil "_on") then { _on = _speaker getVariable [VAR_PLAYING, false]; };
if (!_on || {GVAR(muteAll)} || {!GVAR(extReady)} || {!GVAR(useExtension)}) exitWith { [_speaker] call FUNC(spStop); };

private _netId = netId _speaker;
private _isHost = (_speaker getVariable [VAR_SP_HOST, ""]) == getPlayerUID player;
private _role = _speaker getVariable ["btspk_spRole", ""];

// Loudness, like a packed song through the extension (btspk_audio_fnc_extPlay)
private _type = configOf _speaker;
private _range = (missionNamespace getVariable [getText (_type >> "btspk_rangeSetting"), getNumber (_type >> "btspk_range")]) max 1;
private _level = ((_speaker getVariable [VAR_VOLUME, VOLUME_DEFAULT]) - GVAR(personalVolume)) max 1 min VOLUME_MAX;
private _gain = (0.2 * _level) * getNumber (_type >> "btspk_extensionGain") * (GVAR(extLoudness) / 100);
_speaker setVariable ["btspk_extGain", _gain];
private _position = getPosASL _speaker;

private _track = {
    _speaker setVariable ["btspk_extVoice", true];
    GVAR(extVoices) pushBackUnique _speaker;
    GVAR(spSpeakers) set [_netId, _speaker];
};

if (_isHost) exitWith {
    if (_role == "follow") then { [_speaker] call FUNC(spStop); };
    // One device name per speaker you host: "Arma Speaker", "Arma Speaker 2", ...
    private _name = _speaker getVariable ["btspk_spName", ""];
    if (_name == "") then {
        private _base = [GVAR(spotifyName), "Arma Speaker"] select (GVAR(spotifyName) == "");
        private _taken = values GVAR(spSpeakers) select {_x != _speaker && {_x getVariable ["btspk_spRole", ""] == "host"}} apply {_x getVariable ["btspk_spName", ""]};
        _name = _base;
        private _n = 2;
        while {_name in _taken} do { _name = format ["%1 %2", _base, _n]; _n = _n + 1; };
        _speaker setVariable ["btspk_spName", _name];
    };
    private _result = ("btspk_speaker" callExtension ["spotify_start", [_netId, _name, _gain, _range, _position select 0, _position select 1, _position select 2]]) select 0;
    if (_result != "ok") exitWith {
        diag_log format ["Bluetooth Speaker: spotify_start failed: %1", _result];
        systemChat format ["Speaker: Spotify could not start (%1)", _result];
    };
    if (_role != "host") then {
        _speaker setVariable ["btspk_spRole", "host"];
        diag_log format ["Bluetooth Speaker: Spotify device '%1' started for %2", _name, _speaker];
    };
    call _track;
};

// Listen Together
if (_role == "host") then { [_speaker] call FUNC(spStop); _role = ""; };
(_speaker getVariable [VAR_SP_STATE, []]) params [["_uri", ""], ["_title", ""], ["_artist", ""], "", ["_playing", false], ["_positionMs", 0], ["_at", 0]];
if (_uri == "" || {!GVAR(listenTogether)}) exitWith { [_speaker] call FUNC(spStop); };
if (!GVAR(spLinked)) exitWith {
    [_speaker] call FUNC(spStop);
    if (!GVAR(spHinted) && {player distance _speaker < _range}) then {
        GVAR(spHinted) = true;
        systemChat format ["Speaker: %1 plays Spotify here. To hear it, link your Spotify Premium account (speaker menu > Spotify).", _speaker getVariable [VAR_SP_HOST_NAME, "someone"]];
    };
};

// Only a new track, pause/play or seek needs the extension; volume reaches it through extUpdate
private _key = [_uri, _playing, _positionMs, _at];
if (_role == "follow" && {(_speaker getVariable ["btspk_spLast", []]) isEqualTo _key}) exitWith {};
private _lastUri = (_speaker getVariable ["btspk_spLast", []]) param [0, ""];
_speaker setVariable ["btspk_spLast", _key];

private _now = _positionMs + ([0, (NOW - _at) * 1000] select _playing);
private _result = ("btspk_speaker" callExtension ["spotify_follow", [_netId, _uri, _now, _playing, _gain, _range, _position select 0, _position select 1, _position select 2]]) select 0;
if (_result != "ok") exitWith { diag_log format ["Bluetooth Speaker: spotify_follow failed: %1", _result]; };
_speaker setVariable ["btspk_spRole", "follow"];
call _track;

if (_uri != _lastUri && {_title != ""} && {EGVAR(common,notifications) > 0} && {player distance _speaker < _range}) then {
    private _message = format ["Speaker: now playing %1 (Spotify)", [_title, format ["%1 - %2", _title, _artist]] select (_artist != "")];
    if (EGVAR(common,notifications) == 1) then { systemChat _message } else { hintSilent _message };
};
