#include "..\script_component.hpp"
/*
 * Author: Raz
 * Server only. Mounts a speaker on a given person or vehicle (no distance or backpack rules): used
 * by Zeus and by the Eden module. It keeps playing.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 * 1: Person or vehicle to mount it on <OBJECT>
 * 2: Position name <STRING> (person: "back" | "side" | "under"; vehicle: "roof" | "inside" |
 *    "rear" | "front" | "left" | "right"; default: "back" / "roof")
 *
 * Return Value:
 * Mounted <BOOL>
 */

params [["_speaker", objNull, [objNull]], ["_parent", objNull, [objNull]], ["_position", ""]];

if (isNull _speaker || {isNull _parent} || {_parent == _speaker} || {!alive _parent}) exitWith {false};

if (_parent isKindOf "CAManBase") exitWith {
    private _other = _parent getVariable [VAR_CLIPPED, objNull];
    if (!isNull _other && {_other != _speaker}) exitWith { false };
    if (_position == "" || {_speaker isKindOf "btspk_party"}) then { _position = "back"; };
    [_speaker, _parent, _position] call FUNC(clip);
    true
};

if (_position == "") then { _position = "roof"; };
([_speaker, _parent, _position] call FUNC(mountPreset)) params ["_offset", "_turn", "_bone"];
[_speaker, _parent, _offset, _turn, _bone, _position] call FUNC(attach);
true
