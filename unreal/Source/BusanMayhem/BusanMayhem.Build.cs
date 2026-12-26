using UnrealBuildTool;

public class BusanMayhem : ModuleRules
{
    public BusanMayhem(ReadOnlyTargetRules target) : base(target)
    {
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PublicDependencyModuleNames.AddRange(new[] {
            "Core", "CoreUObject", "Engine", "InputCore", "Json", "RHI", "ProceduralMeshComponent"
        });
        PrivateDependencyModuleNames.AddRange(new[] { "Slate", "SlateCore", "RenderCore", "HairStrandsCore" });
        if (target.bBuildEditor)
        {
            PrivateDependencyModuleNames.AddRange(new[] {
                "UnrealEd", "MeshDescription", "StaticMeshDescription", "AssetRegistry", "ImageCore"
            });
        }
    }
}
