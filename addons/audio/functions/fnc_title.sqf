#include "..\script_component.hpp"
/*
 * Author: Raz
 * What a speaker plays, for menus and hints: the packed song's title, or the Spotify track.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 *
 * Return Value:
 * Title <STRING>
 */

params ["_speaker"];

if (IS_SPOTIFY(_speaker)) exitWith {
    (_speaker getVariable [VAR_SP_STATE, []]) params [["_uri", ""], ["_title", ""], ["_artist", ""]];
    if (_title == "") exitWith { format ["Spotify (%1)", _speaker getVariable [VAR_SP_HOST_NAME, "?"]] };
    [format ["%1 (Spotify)", _title], format ["%1 - %2 (Spotify)", _title, _artist]] select (_artist != "")
};

getArray (configFile >> QGVAR(playlist) >> "titles") param [_speaker getVariable [VAR_TRACK, 0], "?"]
