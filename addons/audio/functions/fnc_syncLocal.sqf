#include "..\script_component.hpp"
/*
 * Author: Raz
 * Client side. Stops this machine's sound for the speaker and, if it's playing,
 * restarts it at the right offset so everyone hears the same moment.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 * 1: State [playing, trackIndex, startTime, volume] <ARRAY> (default: [] = read from the object)
 * 2: Built-in sound only: skip the sound extension, e.g. after it could not play a file <BOOL> (default: false)
 *
 * Range and loudness are fixed per speaker type, from its config:
 *   btspk_rangeSetting (CBA setting with the range), btspk_range (fallback, metres),
 *   btspk_soundSuffix (e.g. "_party" for the louder sound classes)
 *
 * Return Value:
 * None
 */

params [["_speaker", objNull, [objNull]], ["_state", [], [[]]], ["_builtin", false]];

if (!hasInterface || {isNull _speaker}) exitWith {};

if (_state isEqualTo []) then {
    _state = [
        _speaker getVariable [VAR_PLAYING, false],
        _speaker getVariable [VAR_TRACK, 0],
        _speaker getVariable [VAR_START, 0],
        _speaker getVariable [VAR_VOLUME, VOLUME_DEFAULT]
    ];
};
_state params ["_playing", "_index", "_start", ["_volume", VOLUME_DEFAULT]];

private _source = _speaker getVariable [VAR_SOURCE, objNull];
if (!isNull _source) then { deleteVehicle _source; };
_speaker setVariable [VAR_SOURCE, objNull];

// Spotify: the host's PC runs the device, everyone else may Listen Together
if (IS_SPOTIFY(_speaker)) exitWith { [_speaker, _playing] call FUNC(spSync); };
[_speaker] call FUNC(spStop);
[_speaker] call FUNC(extStop);

if (!_playing || {GVAR(muteAll)}) exitWith {};

private _config = configFile >> QGVAR(playlist);
private _tracks = getArray (_config >> "tracks");
private _titles = getArray (_config >> "titles");
private _durations = getArray (_config >> "durations");
if (_index >= count _tracks) exitWith {};

private _offset = (NOW - _start) max 0;
if (_offset >= (_durations select _index)) exitWith {}; // server will advance

private _type = configOf _speaker;
// Range comes from a CBA setting named in the config, with the config value as fallback
private _range = (missionNamespace getVariable [getText (_type >> "btspk_rangeSetting"), getNumber (_type >> "btspk_range")]) max 1;
// Sound class = <track>_v<level><type suffix>; your personal setting can lower the level
private _level = (_volume - GVAR(personalVolume)) max 1 min VOLUME_MAX;
private _soundClass = format ["%1_v%2%3", _tracks select _index, _level, getText (_type >> "btspk_soundSuffix")];
if (!isClass (configFile >> "CfgSounds" >> _soundClass)) then { _soundClass = _tracks select _index; };

private _pitch = [1, 0.95] select (_speaker getVariable [VAR_DAMAGED, false]);
// Through the extension when it is there (it has no per-type sound classes: the gain comes from the level)
private _extension = !_builtin && {[_speaker, _index, _offset, _level] call FUNC(extPlay)};
if (!_extension) then {
    _source = _speaker say3D [_soundClass, _range, _pitch, false, _offset];
    _speaker setVariable [VAR_SOURCE, _source];
};

if (EGVAR(common,notifications) > 0 && {player distance _speaker < _range}) then {
    private _message = format ["Speaker: now playing %1", _titles select _index];
    if (EGVAR(common,notifications) == 1) then { systemChat _message } else { hintSilent _message };
};
