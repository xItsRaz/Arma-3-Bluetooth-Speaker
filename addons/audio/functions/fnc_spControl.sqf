#include "..\script_component.hpp"
/*
 * Author: Raz
 * Client side, on the Spotify host's PC (sent by the server). Passes a control to the speaker's
 * Connect device. Retries for a few seconds while the device is still connecting.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 * 1: Action <STRING> ("play", "pause", "next", "prev", "load")
 * 2: Argument <STRING> ("load": a Spotify link) (default: "")
 * 3: Tries left <NUMBER> (default: 10)
 *
 * Return Value:
 * None
 */

params ["_speaker", "_action", ["_arg", ""], ["_tries", 10]];

if (isNull _speaker || {!GVAR(extReady)}) exitWith {};

private _result = ("btspk_speaker" callExtension ["spotify_cmd", [netId _speaker, _action, _arg]]) select 0;
if (_result == "ok") exitWith {};

if (_tries > 0 && {"not connected" in _result || {"no Spotify device" in _result}}) exitWith {
    [FUNC(spControl), [_speaker, _action, _arg, _tries - 1], 1] call CBA_fnc_waitAndExecute;
};
systemChat format ["Speaker: Spotify could not do that (%1)", _result select [6]];
