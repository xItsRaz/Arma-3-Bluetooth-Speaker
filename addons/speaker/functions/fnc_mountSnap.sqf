#include "..\script_component.hpp"
/*
 * Author: Raz
 * Server only. Finds where a speaker really rests on a vehicle by casting rays at it, instead of
 * guessing from the bounding box (which includes wheels, antennas and roll bars, and is not
 * centred on the model origin). The speaker's bottom ends up on the surface that is there.
 *
 * Positions: "roof", "inside" (floor or seat in the middle), and "rear" "front" "left" "right"
 * (resting on the highest flat surface near that edge, with the speaker facing outwards).
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 * 1: Vehicle <OBJECT>
 * 2: Position name <STRING>
 *
 * Return Value:
 * [offset <ARRAY>, turn in degrees <NUMBER>, bone <STRING> ("")]
 */

params ["_speaker", "_vehicle", "_preset"];

(boundingBoxReal _vehicle) params ["_min", "_max"];
_min params ["_minX", "_minY", "_minZ"];
_max params ["_maxX", "_maxY", "_maxZ"];
private _cx = (_minX + _maxX) / 2;
private _cy = (_minY + _maxY) / 2;

(boundingBoxReal _speaker) params ["_smin", "_smax"];
private _halfR = (((_smax select 0) - (_smin select 0)) max ((_smax select 1) - (_smin select 1))) / 2;

// Model-space height of the highest vehicle surface under a point (from a height), or -1e6 for none
private _down = {
    params ["_qx", "_qy", "_fromZ"];
    private _from = _vehicle modelToWorldWorld [_qx, _qy, _fromZ];
    private _to = _from vectorAdd [0, 0, -((_maxZ - _minZ) + 4)];
    private _z = -1e6;
    {
        private _hits = (lineIntersectsSurfaces [_from, _to, _speaker, objNull, true, 8, _x, "NONE"]) select {
            (_x select 2) == _vehicle || {(_x select 3) == _vehicle}
        };
        if (_hits isNotEqualTo []) exitWith {
            _z = ((_vehicle worldToModelVisual (ASLToAGL ((_hits select 0) select 0))) select 2);
        };
    } forEach ["GEOM", "VIEW"];
    _z
};

private _top = _maxZ + 1.5;
private _result = [];

switch (_preset) do {
    case "roof": {
        private _z = [_cx, _cy, _top] call _down;
        if (_z > -1e5) then { _result = [[_cx, _cy, _z + 0.01], 0, ""]; };
        if (_result isEqualTo []) then { _result = [[_cx, _cy, _maxZ + 0.05], 0, ""]; };
    };
    case "inside": {
        // Start inside the cabin / bed, above the seats, so the roof is not hit
        private _z = [_cx, _cy, _minZ + 0.65 * (_maxZ - _minZ)] call _down;
        if (_z > -1e5) then { _result = [[_cx, _cy, _z + 0.01], 0, ""]; };
        if (_result isEqualTo []) then { _result = [[_cx, _cy, _minZ + 0.5], 0, ""]; };
    };
    default {
        // [outward direction x, y, turn, edge coordinate, which axis it is on]
        private _side = switch (_preset) do {
            case "rear": { [0, -1, 180, _minY] };
            case "left": { [-1, 0, 270, _minX] };
            case "right": { [1, 0, 90, _maxX] };
            default { [0, 1, 0, _maxY] }; // front
        };
        _side params ["_dx", "_dy", "_turn", "_edge"];
        private _alongX = _dx != 0;
        private _span = [_maxY - _minY, _maxX - _minX] select _alongX;
        // Point on the line from the edge inwards, at depth s
        private _at = {
            params ["_s"];
            if (_alongX) then { [_edge - _dx * _s, _cy] } else { [_cx, _edge - _dy * _s] }
        };
        private _floor = _minZ + 0.35; // below this it is a wheel or the underside, not a place to rest on
        // The bounding box is often much bigger than the body (antennas, crew, padding), so first find
        // where the vehicle really starts: the first depth from the edge with a surface under it
        private _s0 = -1;
        private _z0 = 0;
        for "_s" from 0 to (_span / 2) step 0.05 do {
            ([_s] call _at) params ["_px", "_py"];
            private _z = [_px, _py, _top] call _down;
            if (_z > _floor) exitWith { _s0 = _s; _z0 = _z; };
        };
        private _best = [];
        for "_s" from ((_s0 max 0) + _halfR + 0.05) to (_span / 2) step 0.1 do {
            ([_s] call _at) params ["_px", "_py"];
            ([_s - _halfR] call _at) params ["_ax", "_ay"]; // the speaker's outer end
            ([_s + _halfR] call _at) params ["_bx", "_by"]; // the speaker's inner end
            private _zc = [_px, _py, _top] call _down;
            private _za = [_ax, _ay, _top] call _down;
            private _zb = [_bx, _by, _top] call _down;
            // Rest it where all three points are on about the same surface (it does not hang over a drop)
            if (_zc > _floor && {_za > _floor} && {_zb > _floor} && {abs (_za - _zc) < 0.12} && {abs (_zb - _zc) < 0.12}) exitWith {
                _best = [[_px, _py, (_zc max _za max _zb) + 0.01], _turn, ""];
            };
        };
        if (_best isEqualTo []) then {
            // Nothing flat found: sit it on the first surface that is there, half over its edge at most
            if (_s0 >= 0) then {
                ([_s0 + _halfR * 0.6] call _at) params ["_px", "_py"];
                private _zc = [_px, _py, _top] call _down;
                if (_zc <= _floor) then { _zc = _z0; };
                _best = [[_px, _py, _zc + 0.01], _turn, ""];
            } else {
                // No surface found at all: last resort, from the bounding box
                ([_halfR + 0.1] call _at) params ["_px", "_py"];
                _best = [[_px, _py, _minZ + 0.8], _turn, ""];
            };
        };
        _result = _best;
    };
};

// What the centre ray sees, to find out why a vehicle snaps badly
private _probe = (lineIntersectsSurfaces [_vehicle modelToWorldWorld [_cx, _cy, _top], (_vehicle modelToWorldWorld [_cx, _cy, _top]) vectorAdd [0, 0, -((_maxZ - _minZ) + 4)], _speaker, objNull, true, 8, "GEOM", "NONE"]) apply {
    [typeOf (_x select 2), typeOf (_x select 3), (_vehicle worldToModelVisual (ASLToAGL (_x select 0))) select 2]
};
diag_log format ["Bluetooth Speaker: snap probe (centre ray, GEOM): %1", _probe];

diag_log format ["Bluetooth Speaker: snap %1 on %2 (%3): bbox %4, centre [%5, %6], speaker half %7, result %8",
    _preset, typeOf _vehicle, getText (configOf _vehicle >> "displayName"), boundingBoxReal _vehicle,
    _cx toFixed 2, _cy toFixed 2, _halfR toFixed 2, _result];

_result
