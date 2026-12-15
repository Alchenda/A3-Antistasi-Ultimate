class CfgPatches {
    class airdeftest_main {
        name = "Air missile defence self test (scratch, never shipped)";
        units[] = {}; weapons[] = {};
        requiredVersion = 2.20;
        requiredAddons[] = {"A3A_core"};
    };
};
class Extended_PostInit_EventHandlers {
    class airdeftest_main { serverInit = "[] execVM '\x\airdeftest\addons\main\test.sqf'"; };
};
