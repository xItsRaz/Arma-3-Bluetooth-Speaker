#include "..\script_component.hpp"
/*
 * Author: Raz
 * Client side. A small window to paste a Spotify link (track, album, playlist, artist) that the
 * speaker then plays. Built from vanilla controls, so it needs no dialog config.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 *
 * Return Value:
 * None
 */

params ["_speaker"];

private _display = (findDisplay 46) createDisplay "RscDisplayEmpty";
if (isNull _display) exitWith {};
_display setVariable [QGVAR(spSpeaker), _speaker];

private _make = {
    params ["_class", "_position", ["_text", ""]];
    private _control = _display ctrlCreate [_class, -1];
    _control ctrlSetPosition _position;
    if (_text != "") then { _control ctrlSetText _text; };
    _control ctrlCommit 0;
    _control
};

private _back = ["RscText", [0.15, 0.36, 0.7, 0.26]] call _make;
_back ctrlSetBackgroundColor [0, 0, 0, 0.85];
["RscText", [0.17, 0.375, 0.66, 0.05], "Play a Spotify link (track, album, playlist or artist)"] call _make;
["RscText", [0.17, 0.42, 0.66, 0.04], "In Spotify: Share > Copy link, then paste it here with Ctrl+V."] call _make;
private _edit = ["RscEdit", [0.17, 0.47, 0.66, 0.05]] call _make;
private _ok = ["RscButtonMenuOK", [0.57, 0.55, 0.12, 0.05]] call _make;
private _cancel = ["RscButtonMenuCancel", [0.71, 0.55, 0.12, 0.05]] call _make;
_display setVariable [QGVAR(spEdit), _edit];
ctrlSetFocus _edit;

_ok ctrlAddEventHandler ["ButtonClick", {
    params ["_button"];
    private _display = ctrlParent _button;
    private _link = ctrlText (_display getVariable [QGVAR(spEdit), controlNull]);
    private _speaker = _display getVariable [QGVAR(spSpeaker), objNull];
    _display closeDisplay 1;
    if (_link == "" || {isNull _speaker}) exitWith {};
    if !("spotify" in toLower _link) exitWith { systemChat "Speaker: that is not a Spotify link."; };
    [_speaker, player, "splink", _link] call FUNC(send);
}];
_cancel ctrlAddEventHandler ["ButtonClick", { (ctrlParent (_this select 0)) closeDisplay 2; }];
