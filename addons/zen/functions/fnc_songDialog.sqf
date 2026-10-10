#include "..\script_component.hpp"
/*
 * Author: Raz
 * Zeus: dialog to pick the song and the volume of a speaker.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 *
 * Return Value:
 * None
 */

params [["_speaker", objNull, [objNull]]];

if (isNull _speaker) exitWith {};

private _titles = getArray (configFile >> QEGVAR(audio,playlist) >> "titles");
if (_titles isEqualTo []) exitWith { hint "There are no songs in the playlist"; };

private _indexes = [];
for "_i" from 0 to (count _titles - 1) do { _indexes pushBack _i; };

[
    "Speaker: song and volume",
    [
        ["COMBO", "Song", [_indexes, _titles apply {[_x]}, (_speaker getVariable [VAR_TRACK, 0]) min (count _titles - 1)]],
        ["SLIDER", "Volume", [1, VOLUME_MAX, _speaker getVariable [VAR_VOLUME, VOLUME_DEFAULT], 0]]
    ],
    {
        params ["_values", "_args"];
        _values params ["_track", "_volume"];
        _args params ["_speaker"];
        [_speaker, player, "volume", round _volume] call EFUNC(speaker,send);
        [_speaker, player, "track", _track] call EFUNC(speaker,send);
    },
    {},
    [_speaker]
] call zen_dialog_fnc_create;
