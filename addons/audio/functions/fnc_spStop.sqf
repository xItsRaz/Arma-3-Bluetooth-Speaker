#include "..\script_component.hpp"
/*
 * Author: Raz
 * Client side. Stops this PC's Spotify for a speaker: the Connect device if you host it, or the
 * Listen Together player. Does nothing if this PC plays no Spotify for it.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 *
 * Return Value:
 * None
 */

params ["_speaker"];

if (isNil QGVAR(spSpeakers) || {(_speaker getVariable ["btspk_spRole", ""]) == ""}) exitWith {};

"btspk_speaker" callExtension ["spotify_stop", [netId _speaker]];
_speaker setVariable ["btspk_spRole", ""];
_speaker setVariable ["btspk_spLast", []];
_speaker setVariable ["btspk_spName", ""];
_speaker setVariable ["btspk_extVoice", false];
GVAR(extVoices) deleteAt (GVAR(extVoices) find _speaker);
GVAR(spSpeakers) deleteAt (netId _speaker);
