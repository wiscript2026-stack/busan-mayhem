using UnrealBuildTool;

public class BusanMayhemTarget : TargetRules
{
    public BusanMayhemTarget(TargetInfo target) : base(target)
    {
        Type = TargetType.Game;
        DefaultBuildSettings = BuildSettingsVersion.Latest;
        IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
        ExtraModuleNames.Add("BusanMayhem");
    }
}
