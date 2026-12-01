#include "..\script_component.hpp"
/*
 * Author: Raz
 * Client side. Links your Spotify account to this PC: opens the Spotify login in your browser.
 * The extension keeps the login, so you only do this once. The result comes back as the
 * "sp_linked" callback (btspk_audio_fnc_spEvent).
 *
 * Arguments:
 * 0: Unlink instead <BOOL> (default: false)
 *
 * Return Value:
 * None
 */

params [["_unlink", false]];

if (!GVAR(extReady)) exitWith { systemChat "Speaker: Spotify needs the sound extension (start Arma without BattlEye)."; };

if (_unlink) exitWith {
    "btspk_speaker" callExtension ["spotify_unlink", []];
    GVAR(spLinked) = false;
    systemChat "Speaker: your Spotify account is no longer linked on this PC.";
};

"btspk_speaker" callExtension ["spotify_link", []];
systemChat "Speaker: log in to Spotify in your browser (Alt+Tab), then come back. Spotify Premium is needed.";
