#include "..\script_component.hpp"
/*
 * Author: Raz
 * Client side, at mission start. Looks for the sound extension (btspk_speaker_x64.dll in the mod
 * folder). If it is there and opens the sound card, speakers play through it. Otherwise
 * everything keeps using Arma's built-in sound.
 *
 * Arguments:
 * None
 *
 * Return Value:
 * None
 */

GVAR(extReady) = false;
GVAR(extVoices) = [];
GVAR(extIndex) = 0;
GVAR(extIndoor) = false;  // are you under a roof (set from the room measurement)
GVAR(extRoomTick) = 0;
GVAR(extRoomSent) = -100; // last room size sent to the extension
GVAR(spLinked) = false;      // a Spotify account is linked on this PC
GVAR(spHinted) = false;      // told you once how to hear other players' Spotify
GVAR(spSpeakers) = createHashMap; // net id -> speaker, for speakers this PC plays Spotify for

// "" means the extension is not installed (or was blocked, e.g. by BattlEye)
// (the array form: this extension only answers calls made as [command, [args]])
private _answer = ("btspk_speaker" callExtension ["init", []]) select 0;

if (_answer select [0, 3] == "ok:") then {
    GVAR(extReady) = true;

    // The extension keeps running when you leave a mission (e.g. back to the editor): silence it
    // at the start of every mission and whenever the mission ends or its display closes
    "btspk_speaker" callExtension ["stop_all", []];
    addMissionEventHandler ["Ended", { "btspk_speaker" callExtension ["stop_all", []]; }];
    [] spawn {
        waitUntil { !isNull findDisplay 46 };
        findDisplay 46 displayAddEventHandler ["Unload", { "btspk_speaker" callExtension ["stop_all", []]; }];
    };
    GVAR(spLinked) = (("btspk_speaker" callExtension ["spotify_linked", []]) select 0) == "1";
    diag_log format ["Bluetooth Speaker: sound extension active (%1), Spotify linked: %2", _answer, GVAR(spLinked)];
    addMissionEventHandler ["ExtensionCallback", { _this call FUNC(extEvent) }];
    [LINKFUNC(extTick), 0.05] call CBA_fnc_addPerFrameHandler;
} else {
    diag_log format ["Bluetooth Speaker: sound extension not used (%1)", ["not installed or blocked", _answer] select (_answer != "")];
};
