#include "..\script_component.hpp"
/*
 * Author: Raz
 * Server only, every few seconds. AI that is hostile to a playing speaker's owner hears it: the
 * louder the speaker, the further. Their group learns about the owner (or about the speaker
 * itself when nobody is around it) with `reveal`, so they come and investigate. A wall between the
 * speaker and the AI halves the distance. Nothing runs when no speaker is playing.
 *
 * Arguments:
 * None
 *
 * Return Value:
 * None
 */

if (!GVAR(aiHearing)) exitWith {};

private _speakers = (missionNamespace getVariable [QEGVAR(battery,registry), []]) select {
    !isNull _x && {alive _x} && {_x getVariable [VAR_PLAYING, false]} && {!(_x getVariable [VAR_BROKEN, false])}
};
if (_speakers isEqualTo []) exitWith {};

{
    private _speaker = _x;
    private _type = configOf _speaker;
    private _range = (missionNamespace getVariable [getText (_type >> "btspk_rangeSetting"), getNumber (_type >> "btspk_range")]) max 1;
    private _volume = _speaker getVariable [VAR_VOLUME, VOLUME_DEFAULT];
    private _hearing = _range * (_volume / VOLUME_MAX) * GVAR(aiHearingScale);
    private _pos = getPosASL _speaker;

    // Who it belongs to: the owner when they are in the game, otherwise whoever stands next to it
    private _owner = _speaker getVariable [VAR_OWNER, ""];
    private _person = objNull;
    if (_owner != "") then { _person = (allPlayers select {getPlayerUID _x == _owner && {alive _x}}) param [0, objNull]; };
    if (isNull _person) then {
        _person = ((_speaker nearEntities ["CAManBase", 25]) select {isPlayer _x && {alive _x}}) param [0, objNull];
    };
    if (!isNull _person) then { _speaker setVariable ["btspk_aiSide", side group _person]; }; // remember for when nobody is near
    private _side = _speaker getVariable ["btspk_aiSide", sideUnknown];
    private _ownGroup = [grpNull, group _person] select !isNull _person;

    private _groups = [];
    {
        private _group = group _x;
        if (
            !isPlayer _x && {alive _x} && {lifeState _x != "INCAPACITATED"} && {_group != _ownGroup} &&
            {_groups find _group < 0} &&
            {_side == sideUnknown || {(side _group) getFriend _side < 0.6}} &&
            {side _group != civilian}
        ) then {
            _groups pushBack _group;
        };
    } forEach (_speaker nearEntities ["CAManBase", _hearing * 2]); // twice the distance: walls halve it below

    // At most a few groups per speaker each time, so the work stays small
    {
        private _group = _x;
        private _unit = leader _group;
        private _distance = _pos distance (getPosASL _unit);
        // A wall in the way: it only carries half as far
        if (lineIntersectsSurfaces [_pos vectorAdd [0, 0, 0.3], eyePos _unit, _speaker, _unit, true, 1] isNotEqualTo []) then {
            _distance = _distance * 2;
        };
        if (_distance <= _hearing) then {
            // 1 = barely noticed, 2 = right next to it
            private _level = 1 + (1 - _distance / _hearing);
            private _target = [_speaker, _person] select !isNull _person;
            [_group, [_target, _level]] remoteExecCall ["reveal", groupOwner _group];
        };
    } forEach (_groups select [0, 8]);
} forEach _speakers;
