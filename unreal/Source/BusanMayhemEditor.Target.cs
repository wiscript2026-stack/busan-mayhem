using UnrealBuildTool;

public class BusanMayhemEditorTarget : TargetRules
{
    public BusanMayhemEditorTarget(TargetInfo target) : base(target)
    {
        Type = TargetType.Editor;
        DefaultBuildSettings = BuildSettingsVersion.Latest;
        IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
        ExtraModuleNames.Add("BusanMayhem");
    }
}
