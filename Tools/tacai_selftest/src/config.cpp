class CfgPatches {
    class tactest_main {
        name = "Tactical brain self test (scratch, never shipped)";
        units[] = {}; weapons[] = {};
        requiredVersion = 2.20;
        requiredAddons[] = {"A3A_core", "A3A_patcom"};
    };
};
class Extended_PostInit_EventHandlers {
    class tactest_main { serverInit = "[] execVM '\x\tactest\addons\main\test.sqf'"; };
};
