#include "..\script_component.hpp"
/*
 * Author: Raz
 * Server only. Commands for a speaker that plays Spotify (or is switched to or from it).
 * The music itself comes from one player's PC (the host, where the Connect device runs); the
 * server only keeps who hosts it and what it plays, so other players can Listen Together.
 *
 * Arguments:
 * 0: Speaker <OBJECT>
 * 1: Command <STRING>
 *    "source" (args: "spotify" = the sending player hosts it, "packed" = back to the mod's songs)
 *    "play" / "stop" (turns the speaker's Spotify device on / off), "next", "prev", "volume",
 *    "splink" (args: a Spotify link to play), "spstate" (from the host: what the phone plays)
 * 2: Command arguments <ANY>
 * 3: Player who sent it <OBJECT>
 *
 * Return Value:
 * None
 */

params ["_speaker", "_command", ["_args", []], ["_player", objNull]];

private _host = _speaker getVariable [VAR_SP_HOST, ""];

// Sends an action to the host's PC (the only one that can talk to the Connect device)
private _toHost = {
    params ["_action", ["_arg", ""]];
    private _unit = (allPlayers select {getPlayerUID _x == _host}) param [0, objNull];
    if (isNull _unit) exitWith { [_player, "The player who plays Spotify on this speaker is gone"] call EFUNC(common,notify); };
    [QGVAR(spControl), [_speaker, _action, _arg], _unit] call CBA_fnc_targetEvent;
};

private _newSession = {
    _speaker setVariable [VAR_SESSION, (_speaker getVariable [VAR_SESSION, 0]) + 1];
};

switch (_command) do {
    case "source": {
        if (_args isEqualTo "spotify") then {
            if (!GVAR(allowSpotify)) exitWith { [_player, "Spotify is turned off on this server"] call EFUNC(common,notify); };
            if (isNull _player) exitWith {};
            // Party Link plays one stream on several speakers: not with Spotify (yet)
            if (!isNull (_speaker getVariable [VAR_LEADER, objNull]) || {(_speaker getVariable [VAR_FOLLOWERS, []]) isNotEqualTo []}) then {
                [_speaker] call FUNC(unlink);
            };
            call _newSession; // cancels the packed song's auto-advance
            _speaker setVariable [VAR_SRC, "spotify", true];
            _speaker setVariable [VAR_SP_HOST, getPlayerUID _player, true];
            _speaker setVariable [VAR_SP_HOST_NAME, name _player, true];
            _speaker setVariable [VAR_SP_STATE, [], true];
            _speaker setVariable [VAR_PLAYING, true, true];
            [_speaker] call FUNC(broadcast);
        } else {
            if ((_speaker getVariable [VAR_SRC, "packed"]) != "spotify") exitWith {};
            _speaker setVariable [VAR_SRC, "packed", true];
            _speaker setVariable [VAR_SP_HOST, "", true];
            _speaker setVariable [VAR_SP_HOST_NAME, "", true];
            _speaker setVariable [VAR_SP_STATE, [], true];
            _speaker setVariable [VAR_PLAYING, false, true];
            [_speaker] call FUNC(broadcast);
        };
    };
    case "play": {
        _speaker setVariable [VAR_PLAYING, true, true];
        [_speaker] call FUNC(broadcast);
    };
    case "stop": {
        _speaker setVariable [VAR_PLAYING, false, true];
        _speaker setVariable [VAR_SP_STATE, [], true];
        [_speaker] call FUNC(broadcast);
    };
    case "next";
    case "prev": {
        [_command] call _toHost;
    };
    case "splink": {
        if !(_args isEqualType "") exitWith {};
        if !(_speaker getVariable [VAR_PLAYING, false]) then {
            _speaker setVariable [VAR_PLAYING, true, true];
            [_speaker] call FUNC(broadcast);
        };
        ["load", _args select [0, 300]] call _toHost;
    };
    case "volume": {
        if !(_args isEqualType 0) exitWith {};
        _speaker setVariable [VAR_VOLUME, (round _args) max 1 min VOLUME_MAX, true];
        [_speaker] call FUNC(broadcast);
    };
    case "spstate": {
        // [uri, title, artist, durationMs, playing, positionMs] from the host's extension
        if !(_args isEqualTypeParams ["", "", "", 0, true, 0]) exitWith {};
        if ((_speaker getVariable [VAR_SRC, "packed"]) != "spotify") exitWith {};
        _args params ["_uri", "_title", "_artist", "_duration", "_playing", "_position"];
        _speaker setVariable [VAR_SP_STATE, [_uri select [0, 100], _title select [0, 150], _artist select [0, 150], _duration, _playing, _position, NOW], true];
        [_speaker] call FUNC(broadcast);
    };
};
