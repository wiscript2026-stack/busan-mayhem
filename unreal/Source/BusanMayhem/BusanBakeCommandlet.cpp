#include "BusanBakeCommandlet.h"
#include "BusanMap.h"
#if WITH_EDITOR
#include "AssetCompilingManager.h"
#include "Engine/StaticMesh.h"
#include "HAL/FileManager.h"
#include "Materials/MaterialInterface.h"
#include "Misc/PackageName.h"
#include "Misc/Paths.h"
#include "PhysicsEngine/BodySetup.h"
#include "StaticMeshAttributes.h"
#include "StaticMeshResources.h"
#include "UObject/SavePackage.h"
#endif

UBusanBakeCommandlet::UBusanBakeCommandlet()
{
    IsClient = false;
    IsServer = false;
    IsEditor = true;
    LogToConsole = true;
}

TArray<int32> UBusanBakeCommandlet::BuildStudyLods(UStaticMesh* Mesh)
{
    TArray<int32> Counts;
#if WITH_EDITOR
    if (!Mesh || Mesh->GetNumSourceModels() == 0) return Counts;
    constexpr float Kept[] = {1.f, .36f, .09f};
    constexpr float Screen[] = {1.f, .29f, .105f};
    Mesh->Modify();
    // A subsurface character needs the authored topology on the conventional raster path.
    // The importer's automatic Nanite fallback removes the eyelids and the lens machining.
    Mesh->GetNaniteSettings().bEnabled = false;
    Mesh->GetNaniteSettings().FallbackPercentTriangles = 1.f;
    Mesh->GetNaniteSettings().FallbackRelativeError = 0.f;
    Mesh->SetNumSourceModels(UE_ARRAY_COUNT(Kept));
    Mesh->SetAutoComputeLODScreenSize(false);
    const FMeshBuildSettings Imported = Mesh->GetSourceModel(0).BuildSettings;
    for (int32 I = 0; I < UE_ARRAY_COUNT(Kept); ++I)
    {
        auto& Source = Mesh->GetSourceModel(I);
        Source.BuildSettings = Imported;
        Source.BuildSettings.bGenerateLightmapUVs = false;
        Source.BuildSettings.bUseFullPrecisionUVs = true;
        Source.BuildSettings.bUseHighPrecisionTangentBasis = true;
        Source.ReductionSettings.BaseLODModel = 0;
        Source.ReductionSettings.PercentTriangles = Kept[I];
        Source.ScreenSize = Screen[I];
    }
    Mesh->Build(false);
    FAssetCompilingManager::Get().FinishAllCompilation();
    FStaticMeshRenderData* Render = Mesh->GetRenderData();
    const auto SectionTag = [](const FStaticMeshLODResources& Lod, const FStaticMeshSection& Section) -> int32
    {
        if (!Section.NumTriangles || Lod.VertexBuffers.StaticMeshVertexBuffer.GetNumTexCoords() < 4)
            return INDEX_NONE;
        const uint32 Vertex = Lod.IndexBuffer.GetIndex(Section.FirstIndex);
        return FMath::RoundToInt(Lod.VertexBuffers.StaticMeshVertexBuffer.GetVertexUV(Vertex, 3).X) - 100;
    };
    // A generated LOD may omit a stitch or marking, or reorder the new hand slot
    // on reimport. Read the authoring tag from its own triangles, not its ordinal.
    TMap<int32,int32> BaseMaterials;
    const auto& Base = Render->LODResources[0];
    for (const FStaticMeshSection& Section : Base.Sections)
    {
        const int32 Tag = SectionTag(Base, Section);
        if (Tag >= 0) BaseMaterials.Add(Tag, Section.MaterialIndex);
    }
    if (!BaseMaterials.IsEmpty())
    {
        for (int32 I = 1; I < Render->LODResources.Num(); ++I)
        {
            const auto& Lod = Render->LODResources[I];
            for (int32 S = 0; S < Lod.Sections.Num(); ++S)
            {
                const int32* Material = BaseMaterials.Find(SectionTag(Lod, Lod.Sections[S]));
                if (!Material) return {};
                FMeshSectionInfo Info = Mesh->GetSectionInfoMap().Get(I, S);
                Info.MaterialIndex = *Material;
                Mesh->GetSectionInfoMap().Set(I, S, Info);
                Mesh->GetOriginalSectionInfoMap().Set(I, S, Info);
            }
        }
        Render->ResolveSectionInfo(Mesh);
    }
    Mesh->MarkPackageDirty();
    for (int32 I=0; I<Mesh->GetNumLODs(); ++I) Counts.Add(Mesh->GetNumTriangles(I));
#endif
    return Counts;
}

int32 UBusanBakeCommandlet::Main(const FString& Params)
{
#if WITH_EDITOR
    TArray<FBusanTile> Tiles;
    if (!BusanMap::ReadTiles(Tiles)) return 1;
    int32 Updated = 0;
    for (const auto& Tile : Tiles)
    {
        const FString PackageName = TEXT("/Game/Busan/City/") + Tile.Name;
        const FString Filename = FPackageName::LongPackageNameToFilename(PackageName, FPackageName::GetAssetPackageExtension());
        auto& Files = IFileManager::Get();
        if (!Params.Contains(TEXT("-Force")) && Files.FileExists(*Filename)
            && Files.GetTimeStamp(*Filename) >= Files.GetTimeStamp(*BusanMap::File(Tile.Name + TEXT(".bmt")))) continue;
        FBusanMesh Data;
        if (!Data.Load(Tile.Name)) { UE_LOG(LogTemp, Error, TEXT("Invalid tile %s"), *Tile.Name); return 1; }
        const FString MatName = TEXT("/Game/Busan/Materials/M_")+Tile.Material;
        auto* Material = LoadObject<UMaterialInterface>(nullptr, *(MatName+TEXT(".M_")+Tile.Material));
        if (!Material) { UE_LOG(LogTemp, Error, TEXT("Missing material %s"), *MatName); return 1; }
        FMeshDescription Description;
        FStaticMeshAttributes Attr(Description);
        Attr.Register();
        auto Positions = Attr.GetVertexPositions();
        auto Normals = Attr.GetVertexInstanceNormals();
        auto UVs = Attr.GetVertexInstanceUVs();
        auto Colors = Attr.GetVertexInstanceColors();
        UVs.SetNumChannels(1);
        const FPolygonGroupID Group = Description.CreatePolygonGroup();
        Attr.GetPolygonGroupMaterialSlotNames()[Group] = TEXT("Surface");
        TArray<FVertexInstanceID> Instances;
        Instances.Reserve(Data.Positions.Num());
        for (int32 I = 0; I < Data.Positions.Num(); ++I)
        {
            const auto V = Description.CreateVertex();
            Positions[V] = FVector3f(Data.Positions[I]);
            const auto VI = Description.CreateVertexInstance(V);
            Normals[VI] = FVector3f(Data.Normals[I]);
            UVs.Set(VI, 0, FVector2f(Data.UV[I]));
            const auto C = Data.Colors[I];
            Colors[VI] = FVector4f(C.R, C.G, C.B, C.A);
            Instances.Add(VI);
        }
        for (int32 I = 0; I < Data.Indices.Num(); I += 3)
        {
            FVertexInstanceID Face[] = {Instances[Data.Indices[I]], Instances[Data.Indices[I+1]], Instances[Data.Indices[I+2]]};
            Description.CreateTriangle(Group, MakeArrayView(Face));
        }
        UPackage* Pkg = CreatePackage(*PackageName);
        Pkg->FullyLoad();
        auto* Mesh = FindObject<UStaticMesh>(Pkg, *Tile.Name);
        if (!Mesh) Mesh = NewObject<UStaticMesh>(Pkg, FName(*Tile.Name), RF_Public | RF_Standalone);
        Mesh->GetStaticMaterials().Reset();
        Mesh->GetStaticMaterials().Add(FStaticMaterial(Material, TEXT("Surface"), TEXT("Surface")));
        if (Mesh->GetNumSourceModels() == 0) Mesh->AddSourceModel();
        auto& Settings = Mesh->GetSourceModel(0).BuildSettings;
        Settings.bRecomputeNormals = false;
        Settings.bRecomputeTangents = true;
        Settings.bGenerateLightmapUVs = false;
        Settings.bUseFullPrecisionUVs = true;
        Mesh->CreateMeshDescription(0, MoveTemp(Description));
        Mesh->CommitMeshDescription(0);
        Mesh->CreateBodySetup();
        Mesh->GetBodySetup()->CollisionTraceFlag = CTF_UseComplexAsSimple;
        Mesh->Build(false);
        FAssetCompilingManager::Get().FinishAllCompilation();
        FSavePackageArgs Args;
        Args.TopLevelFlags = RF_Public | RF_Standalone;
        Files.MakeDirectory(*FPaths::GetPath(Filename), true);
        if (!UPackage::SavePackage(Pkg, Mesh, *Filename, Args)) return 1;
        if (++Updated % 32 == 0) CollectGarbage(RF_NoFlags);
    }
    UE_LOG(LogTemp, Display, TEXT("Busan bake ready: %d tiles, %d updated"), Tiles.Num(), Updated);
    return 0;
#else
    return 1;
#endif
}
