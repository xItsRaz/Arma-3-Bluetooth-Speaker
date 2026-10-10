#include "..\script_component.hpp"
/*
 * Author: Raz
 * Eden module "Speaker setup": every speaker synchronized to it starts the mission set up the way the
 * module says: volume, mounted on a vehicle or person (by the variable name given in Eden), and
 * playing a chosen song. Runs on the server when the mission starts.
 *
 * Arguments:
 * 0: Module <OBJECT>
 * 1: Synchronized objects <ARRAY>
 * 2: Activated <BOOL>
 *
 * Return Value:
 * None
 */

params [["_logic", objNull, [objNull]], "", ["_activated", true, [true]]];

if (!isServer || {!_activated} || {isNull _logic}) exitWith {};

private _volume = _logic getVariable ["btspk_mod_volume", VOLUME_DEFAULT];
private _autoplay = _logic getVariable ["btspk_mod_autoplay", false];
private _track = _logic getVariable ["btspk_mod_track", 0]; // 0 = first song, otherwise the song number
private _parentName = _logic getVariable ["btspk_mod_attachTo", ""];
private _position = _logic getVariable ["btspk_mod_position", ""];

private _speakers = (synchronizedObjects _logic) select {_x isKindOf "btspk_speaker"};

// Wait a moment so every object in the mission exists (the mount target, the audio state)
[{
    params ["_speakers", "_volume", "_autoplay", "_track", "_parentName", "_position"];

    {
        private _speaker = _x;
        if (isNull _speaker) then { continue; };

        _speaker setVariable [VAR_VOLUME, _volume max 1 min VOLUME_MAX, true];

        if (_parentName != "") then {
            private _parent = missionNamespace getVariable [_parentName, objNull];
            if (isNull _parent) then {
                WARNING_1("Speaker setup: no object named %1",_parentName);
            } else {
                [_speaker, _parent, _position] call FUNC(mountTo);
            };
        };

        if (_autoplay) then {
            [_speaker, "track", (_track - 1) max 0] call EFUNC(audio,command);
        };
    } forEach _speakers;
}, [_speakers, _volume, _autoplay, _track, _parentName, _position], 2] call CBA_fnc_waitAndExecute;
