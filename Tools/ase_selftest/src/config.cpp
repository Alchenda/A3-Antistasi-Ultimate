class CfgPatches {
    class asetest_main {
        name = "ASE self test (scratch, never shipped)";
        units[] = {}; weapons[] = {};
        requiredVersion = 2.20;
        requiredAddons[] = {"A3A_ase"};
    };
};
class Extended_PostInit_EventHandlers {
    class asetest_main { serverInit = "[] execVM '\x\asetest\addons\main\test.sqf'"; };
};
