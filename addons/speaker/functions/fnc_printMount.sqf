#include "..\script_component.hpp"
/*
 * Author: Raz
 * Client side. Prints the speaker's current mount position as a ready-to-paste row for the
 * "_tuned" table in fnc_mountPreset.sqf: to the .rpt log, the clipboard and the screen.
 * For a speaker on a person it prints the offset for the "back" / "side" / "under" table.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 *
 * Return Value:
 * None
 */

params [["_speaker", objNull, [objNull]]];

private _vehicle = _speaker getVariable ["btspk_mountedOn", objNull];
private _person = _speaker getVariable [VAR_CLIPPED_TO, objNull];
if (isNull _speaker || {isNull _vehicle && {isNull _person}}) exitWith {};

private _offset = (_speaker getVariable ["btspk_mountOffset", [0, 0, 0]]) apply {parseNumber (_x toFixed 2)};
private _turn = _speaker getVariable ["btspk_mountTurn", 0];
private _preset = _speaker getVariable ["btspk_mountPreset", ""];
private _kind = ["small", "party"] select (_speaker isKindOf "btspk_party");

private _line = if (!isNull _vehicle) then {
    format ["[""%1"", ""%2"", %3, %4, ""%5""], // %6", typeOf _vehicle, _preset, _offset, _turn, _kind,
        getText (configOf _vehicle >> "displayName")]
} else {
    format ["[""%1"", %2, %3], // on a person, %4", _preset, _offset, _turn, _kind]
};

diag_log format ["Bluetooth Speaker: mount row: %1", _line];
copyToClipboard _line;
hint parseText format ["<t size='1.1'>Position copied</t><br/><t size='0.8'>%1</t>", _line];
