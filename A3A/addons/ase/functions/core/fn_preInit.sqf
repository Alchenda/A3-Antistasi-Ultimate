#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_preInit
    Runs on every machine at CBA preInit (Extended_PreInit_EventHandlers).
    Registers the ASE CBA settings. Nothing else: no state, no handlers.
*/

call A3U_ASE_fnc_settings;
