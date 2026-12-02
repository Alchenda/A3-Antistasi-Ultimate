class CfgFunctions
{
    class A3U_ASE
    {
        class core
        {
            file = QPATHTOFOLDER(functions\core);
            class preInit {};
            class postInit {};
            class settings {};
            class init {};
            class regionBuild {};
            class regionOf {};
            class regionDefaults {};
            class raise {};
            class onGameLoad {};
            class onGameSave {};
            class migrate {};
            class applySaved {};
            class serialize {};
        };
        class debug
        {
            file = QPATHTOFOLDER(functions\debug);
            class debugDump {};
            class debugSet {};
        };
    };
};
