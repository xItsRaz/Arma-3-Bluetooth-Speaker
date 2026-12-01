#include "script_component.hpp"

// Each player plays the sound locally when the server says the state changed
if (hasInterface) then {
    [QGVAR(sync), LINKFUNC(syncLocal)] call CBA_fnc_addEventHandler;
    [QGVAR(spControl), LINKFUNC(spControl)] call CBA_fnc_addEventHandler;
    call FUNC(extInit);
};

// AI notices playing speakers (the setting is checked inside; it does nothing when no speaker plays)
if (isServer) then {
    [{ call FUNC(aiHearing) }, 5] call CBA_fnc_addPerFrameHandler;

    // A Spotify speaker whose host left goes back to the packed songs (and stops)
    addMissionEventHandler ["PlayerDisconnected", {
        params ["", "_uid"];
        {
            if (IS_SPOTIFY(_x) && {(_x getVariable [VAR_SP_HOST, ""]) == _uid}) then {
                [_x, "source", "packed"] call FUNC(spCommand);
            };
        } forEach ((missionNamespace getVariable ["btspk_battery_registry", []]) select {!isNull _x});
    }];
};
