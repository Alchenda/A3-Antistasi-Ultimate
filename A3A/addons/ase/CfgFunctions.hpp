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
            class startSystems {};
            class tick {};
        };
        class incident
        {
            file = QPATHTOFOLDER(functions\incident);
            class incidentTypes {};
            class reportIncident {};
            class onEntityKilled {};
            class onMarkerChange {};
            class ambushCheck {};
            class baseAssaultCheck {};
        };
        class heat
        {
            file = QPATHTOFOLDER(functions\heat);
            class heatTierOf {};
            class heatSetTier {};
            class heatAdd {};
            class heatTick {};
            class publishLockdown {};
        };
        class budget
        {
            file = QPATHTOFOLDER(functions\budget);
            class budgetWeights {};
            class budgetIncome {};
            class budgetTick {};
            class budgetSync {};
            class budgetAvailable {};
            class spendMul {};
        };
        class stealth
        {
            file = QPATHTOFOLDER(functions\stealth);
            class isQuietKill {};
            class onQuietKill {};
            class bodyScan {};
            class bodyResolve {};
            class onCivFiredNear {};
        };
        class perf
        {
            file = QPATHTOFOLDER(functions\perf);
            class fpsSample {};
            class fpsReport {};
            class perfTierOf {};
            class perfUpdate {};
            class perfPublish {};
            class patrolScale {};
            class baseCritCheck {};
        };
        class llm
        {
            file = QPATHTOFOLDER(functions\llm);
            class llmInit {};
            class llmPrompt {};
            class llmRequest {};
            class llmCallback {};
            class llmResolve {};
        };
        class domains
        {
            file = QPATHTOFOLDER(functions\domains);
            class domainAdd {};
            class domainTick {};
            class doctrineLevelOf {};
            class doctrinePublish {};
            class doctrineAt {};
            class doctrineReact {};
            class doctrineSEAD {};
            class counterDrone {};
            class onLocationSpawn {};
            class spawnExtras {};
            class onAIVehicle {};
            class watchExplosive {};
            class coinSniper {};
            class coinSniperRoutine {};
        };
        class response
        {
            file = QPATHTOFOLDER(functions\response);
            class planResponse {};
            class reserveResponse {};
            class dispatch {};
            class rungPolice {};
            class policeRoutine {};
            class policeEvaluate {};
            class policeEscalate {};
            class rungQRF {};
            class rungArea {};
            class rungHQRaid {};
        };
        class debug
        {
            file = QPATHTOFOLDER(functions\debug);
            class debugDump {};
            class debugSet {};
        };
    };
};
