#include "script_component.hpp"

// Zeus Enhanced is required: this addon only adds Zeus context-menu entries for the speakers.
class CfgPatches {
    class ADDON {
        name = COMPONENT_NAME;
        author = "Raz";
        units[] = {};
        weapons[] = {};
        requiredVersion = REQUIRED_VERSION;
        requiredAddons[] = {"btspk_speaker", "zen_context_menu", "zen_dialog"};
        VERSION_CONFIG;
    };
};

#include "CfgEventHandlers.hpp"
#include "ContextMenu.hpp"
