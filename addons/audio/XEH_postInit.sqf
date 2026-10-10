#include "script_component.hpp"

// Each player plays the sound locally when the server says the state changed
if (hasInterface) then {
    [QGVAR(sync), LINKFUNC(syncLocal)] call CBA_fnc_addEventHandler;
    call FUNC(extInit);
};

// AI notices playing speakers (the setting is checked inside; it does nothing when no speaker plays)
if (isServer) then {
    [{ call FUNC(aiHearing) }, 5] call CBA_fnc_addPerFrameHandler;
};
