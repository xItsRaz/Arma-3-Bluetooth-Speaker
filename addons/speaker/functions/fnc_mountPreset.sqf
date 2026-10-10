#include "..\script_component.hpp"
/*
 * Author: Raz
 * Where a speaker sits for a named mounting position.
 *
 * On a person (offset is in the spine3 bone space, tune in game with "Adjust position"):
 *   "back" (on the backpack), "side" (at the hip), "under" (under the backpack): the last two are
 *   for the Bluetooth Speaker only, the Party Speaker always sits on the back
 * On a vehicle (offset in the vehicle's model space; a tuned row if there is one, else raycasts):
 *   "roof", "inside", "rear", "front", "left", "right"
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 * 1: What it is mounted on <OBJECT>
 * 2: Position name <STRING>
 *
 * Return Value:
 * [offset <ARRAY>, turn in degrees <NUMBER>, bone <STRING> ("" on vehicles)]
 */

params ["_speaker", "_parent", "_preset"];

private _party = _speaker isKindOf "btspk_party";

if (_parent isKindOf "CAManBase") exitWith {
    // [name, offset, turn]; the Party Speaker is bigger, so it sits further out
    // (the Party Speaker only has "back": anything else falls back to the first entry)
    private _table = [
        [["back", [-0.15, -0.15, 0], 0], ["side", [0.22, -0.05, -0.15], 90], ["under", [-0.10, -0.18, -0.38], 0]],
        [["back", [0, -0.32, 0], -90]] // tuned in game 2026-10-05 with "Adjust position"
    ] select _party;
    private _entry = _table select ((_table findIf {(_x select 0) == _preset}) max 0);
    [_entry select 1, _entry select 2, "spine3"]
};

// Tuned spots per vehicle class: [class, position, offset, turn]. The first row whose class the
// vehicle is a kind of (and whose position matches) wins, so list the specific classes first.
// Collect rows in game: mount, adjust, then Mount > "Print config line" and paste it here.
// The portable Bluetooth Speaker and the Party Speaker can use different rows: add "party" or
// "small" as a fifth value to limit a row to one of them (default: both).
private _tuned = [
    // Party Speaker
    ["B_LSV_01_unarmed_F", "inside", [0, 0, -1.61], 0, "party"], // Polaris DAGOR
    ["B_Quadbike_01_F", "inside", [0, 0, -0.42], 0, "party"], // Quad Bike
    // Bluetooth Speaker
    ["B_LSV_01_unarmed_F", "roof", [0, 0, -0.11], 0, "small"], // Polaris DAGOR
    ["B_LSV_01_unarmed_F", "inside", [0, 0, -1.61], 0, "small"], // Polaris DAGOR
    ["B_Quadbike_01_F", "front", [0, 0.82, -0.51], 0, "small"], // Quad Bike
    ["B_Quadbike_01_F", "rear", [0, -1.57, -0.63], 180, "small"] // Quad Bike
];
private _kind = ["small", "party"] select _party;
private _index = _tuned findIf {
    _parent isKindOf (_x select 0) && {(_x select 1) == _preset} && {(_x param [4, _kind]) == _kind}
};
if (_index >= 0) exitWith {
    private _row = _tuned select _index;
    [_row select 2, _row select 3, ""]
};

// Everything else: snap to the real surface with raycasts
[_speaker, _parent, _preset] call FUNC(mountSnap)
