#include "..\script_component.hpp"
/*
 * Author: Raz
 * ACE insertChildren for the self menu "Speakers in this vehicle": one entry per speaker mounted
 * on the vehicle you sit in, each with Play / Stop, Next song, Volume + and Volume -. For when the
 * speaker is out of reach of the "look at it" menu (on the roof, or on the far side).
 *
 * Arguments:
 * 0: Player <OBJECT>
 * 1: Player <OBJECT>
 * 2: Action params <ANY>
 *
 * Return Value:
 * Child actions <ARRAY>
 */

params ["_player"];

private _vehicle = objectParent _player;
if (isNull _vehicle) exitWith {[]};

private _titles = getArray (configFile >> QEGVAR(audio,playlist) >> "titles");
private _children = [];

{
    private _speaker = _x;
    private _playing = _speaker getVariable [VAR_PLAYING, false];
    private _index = _forEachIndex;
    private _name = format ["%1 #%2%3", ["Bluetooth Speaker", "Party Speaker"] select (_speaker isKindOf "btspk_party"), _index + 1,
        [" (off)", format [": %1", _titles param [_speaker getVariable [VAR_TRACK, 0], "?"]]] select _playing];

    private _make = {
        params ["_id", "_label", "_command", "_arg"];
        [[
            format ["btspk_speaker_veh%1_%2", _index, _id], _label, "",
            { params ["_target", "_player", "_params"]; _params params ["_command", "_arg"]; [_target, _player, _command, _arg] call FUNC(send); },
            { true }, {}, [_command, _arg]
        ] call ace_interact_menu_fnc_createAction, [], _speaker]
    };
    private _volume = _speaker getVariable [VAR_VOLUME, VOLUME_DEFAULT];
    private _sub = [
        ["tog", ["Play", "Stop"] select _playing, ["play", "stop"] select _playing, []] call _make,
        ["next", "Next song", "next", []] call _make,
        ["up", format ["Volume + (now %1)", _volume], "volume", (_volume + 1) min VOLUME_MAX] call _make,
        ["down", "Volume -", "volume", (_volume - 1) max 1] call _make
    ];

    private _parent = [format ["btspk_speaker_veh%1", _index], _name, "", {}, { true }] call ace_interact_menu_fnc_createAction;
    _children pushBack [_parent, _sub, _speaker];
} forEach ((attachedObjects _vehicle) select {_x isKindOf "btspk_speaker" && {[_x, _player] call EFUNC(common,canControl)}});

_children
