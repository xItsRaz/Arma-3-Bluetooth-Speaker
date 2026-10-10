// Zeus right-click menu on a speaker. ZEN gives conditions and statements these local variables:
// _position, _objects, _groups, _waypoints, _markers, _hoveredEntity, _args.
// Zeus passes the speaker command checks (admins and Zeus can control every speaker).
#define IS_SPEAKER "(_hoveredEntity isEqualType objNull) && {_hoveredEntity isKindOf 'btspk_speaker'}"

class zen_context_menu_actions {
    class GVAR(speaker) {
        displayName = "Bluetooth Speaker";
        icon = "\a3\ui_f\data\gui\rsc\rscdisplayarsenal\radio_ca.paa";
        condition = IS_SPEAKER;
        statement = "";
        priority = 50;

        class GVAR(playStop) {
            displayName = "Play / Stop";
            condition = "true";
            statement = "[_hoveredEntity, player, ['play', 'stop'] select (_hoveredEntity getVariable ['btspk_playing', false])] call btspk_speaker_fnc_send";
            priority = 50;
        };
        class GVAR(next) {
            displayName = "Next song";
            condition = "true";
            statement = "[_hoveredEntity, player, 'next'] call btspk_speaker_fnc_send";
            priority = 40;
        };
        class GVAR(prev) {
            displayName = "Previous song";
            condition = "true";
            statement = "[_hoveredEntity, player, 'prev'] call btspk_speaker_fnc_send";
            priority = 30;
        };
        class GVAR(song) {
            displayName = "Choose song and volume...";
            condition = "true";
            statement = QUOTE([_hoveredEntity] call FUNC(songDialog));
            priority = 20;
        };
        class GVAR(mount) {
            displayName = "Mount on a person or vehicle...";
            condition = "true";
            statement = QUOTE([_hoveredEntity] call FUNC(mountDialog));
            priority = 10;
        };
        class GVAR(unmount) {
            displayName = "Take off (leave it here)";
            condition = "!isNull (_hoveredEntity getVariable ['btspk_clippedTo', objNull]) || {!isNull (_hoveredEntity getVariable ['btspk_mountedOn', objNull])}";
            statement = "[_hoveredEntity, player, 'unmountHere'] call btspk_speaker_fnc_send";
            priority = 0;
        };
    };
};
