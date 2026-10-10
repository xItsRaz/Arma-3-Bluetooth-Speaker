#include "..\script_component.hpp"
/*
 * Author: Raz
 * Zeus: dialog to mount a speaker on a person or vehicle near it.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 *
 * Return Value:
 * None
 */

params [["_speaker", objNull, [objNull]]];

if (isNull _speaker) exitWith {};

private _targets = (nearestObjects [_speaker, ["CAManBase", "LandVehicle", "Air", "Ship"], 50]) select {alive _x && {_x != _speaker}};
if (_targets isEqualTo []) exitWith { hint "Nothing to mount it on within 50 m"; };

private _names = _targets apply {
    private _label = [getText (configOf _x >> "displayName"), name _x] select (_x isKindOf "CAManBase");
    [format ["%1 (%2 m)", _label, round (_speaker distance _x)]]
};

private _positions = [
    ["", "Default (vehicle: roof, person: back)"],
    ["roof", "Vehicle: roof"],
    ["inside", "Vehicle: inside"],
    ["rear", "Vehicle: rear"],
    ["front", "Vehicle: front"],
    ["left", "Vehicle: left side"],
    ["right", "Vehicle: right side"],
    ["back", "Person: back"],
    ["side", "Person: side (hip)"],
    ["under", "Person: under the backpack"]
];

[
    "Mount the speaker",
    [
        ["COMBO", "Mount on", [_targets, _names, 0]],
        ["COMBO", "Position", [_positions apply {_x select 0}, _positions apply {[_x select 1]}, 0]]
    ],
    {
        params ["_values", "_args"];
        _values params ["_target", "_position"];
        _args params ["_speaker"];
        [_speaker, player, "mountTo", [_target, _position]] call EFUNC(speaker,send);
    },
    {},
    [_speaker]
] call zen_dialog_fnc_create;
