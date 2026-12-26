#include "BusanBakeCommandlet.h"

#if WITH_EDITOR
#include "AssetRegistry/AssetRegistryModule.h"
#include "GroomAsset.h"
#include "HairDescription.h"
#include "HAL/FileManager.h"
#include "Materials/MaterialInterface.h"
#include "Misc/PackageName.h"
#include "Misc/Paths.h"
#include "UObject/SavePackage.h"
#endif

int32 UBusanBakeCommandlet::BuildStudyHair(UMaterialInterface* FiberMaterial)
{
#if WITH_EDITOR
    const FString Input = FPaths::ProjectIntermediateDir() / TEXT("CitizenSample/Photographer.strands");
    TUniquePtr<FArchive> File(IFileManager::Get().CreateFileReader(*Input));
    if (!File || !FiberMaterial) return 0;
    uint32 Count = 0, Knots = 0;
    *File << Count << Knots;
    if (Count == 0 || Count > 120000 || Knots < 4 || Knots > 96 ||
        File->TotalSize() != 8 + int64(Count) * (1 + Knots) * 4 * sizeof(float)) return 0;
    TArray<FVector4f> Finishes;
    Finishes.SetNumUninitialized(Count);
    File->Serialize(Finishes.GetData(), int64(Count) * sizeof(FVector4f));
    FHairDescription Description;
    Description.InitializeVertices(Count * Knots);
    Description.InitializeStrands(Count);
    auto& Attributes = Description.VertexAttributes();
    Attributes.RegisterAttribute<float>(HairAttribute::Vertex::Width);
    Attributes.RegisterAttribute<FVector3f>(HairAttribute::Vertex::Color);
    Attributes.RegisterAttribute<float>(HairAttribute::Vertex::Roughness);
    auto Positions = Attributes.GetAttributesRef<FVector3f>(HairAttribute::Vertex::Position);
    auto Widths = Attributes.GetAttributesRef<float>(HairAttribute::Vertex::Width);
    auto Colors = Attributes.GetAttributesRef<FVector3f>(HairAttribute::Vertex::Color);
    auto Roughness = Attributes.GetAttributesRef<float>(HairAttribute::Vertex::Roughness);
    auto Counts = Description.StrandAttributes().GetAttributesRef<int32>(HairAttribute::Strand::VertexCount);
    TArray<FVector4f> Curve;
    Curve.SetNumUninitialized(Knots);
    for (uint32 Strand = 0; Strand < Count; ++Strand)
    {
        Counts[FStrandID(Strand)] = Knots;
        File->Serialize(Curve.GetData(), int64(Knots) * sizeof(FVector4f));
        for (uint32 I = 0; I < Knots; ++I)
        {
            const FVertexID Id(Strand * Knots + I);
            Positions[Id] = FVector3f(Curve[I]);
            Widths[Id] = Curve[I].W;
            Colors[Id] = FVector3f(Finishes[Strand]) * FMath::Lerp(.80f, 1.f, float(I) / (Knots-1));
            Roughness[Id] = Finishes[Strand].W;
        }
    }
    if (File->IsError()) return 0;
    const FString PackageName = TEXT("/Game/CitizenSample/GA_PhotographerHair");
    const FName Name(TEXT("GA_PhotographerHair"));
    UPackage* Package = CreatePackage(*PackageName);
    Package->FullyLoad();
    auto* Groom = FindObject<UGroomAsset>(Package, *Name.ToString());
    const bool NewAsset = !Groom;
    if (NewAsset) Groom = NewObject<UGroomAsset>(Package, Name, RF_Public | RF_Standalone);
    Groom->SetNumGroup(1);
    auto& Interpolation = Groom->GetHairGroupsInterpolation()[0].InterpolationSettings;
    Interpolation.bUseUniqueGuide = true;
    Interpolation.HairToGuideDensity = .012f;
    auto& LODs = Groom->GetHairGroupsLOD()[0].LODs;
    LODs.SetNum(3);
    for (int32 I=0; I<LODs.Num(); ++I)
    {
        constexpr float Screens[] = {1.f,.13f,.045f};
        constexpr float Curves[] = {1.f,.42f,.12f};
        LODs[I].GeometryType = EGroomGeometryType::Strands;
        LODs[I].BindingType = EGroomBindingType::Rigid;
        LODs[I].Simulation = EGroomOverrideType::Disable;
        LODs[I].ScreenSize = Screens[I];
        LODs[I].CurveDecimation = Curves[I];
    }
    FHairGroupsMaterial Material;
    Material.SlotName = TEXT("PhotographerFibers");
    Material.Material = FiberMaterial;
    Groom->SetHairGroupsMaterials({Material});
    auto& Group = Groom->GetHairGroupsRendering()[0];
    Group.MaterialSlotName = Material.SlotName;
    Group.ShadowSettings.HairShadowDensity = .82f;
    Groom->CommitHairDescription(MoveTemp(Description), EHairDescriptionType::Source);
    if (!Groom->CacheDerivedDatas()) return 0;
    Groom->UpdateHairGroupsInfo();
    if (NewAsset) FAssetRegistryModule::AssetCreated(Groom);
    Package->MarkPackageDirty();
    FSavePackageArgs Args;
    Args.TopLevelFlags = RF_Public | RF_Standalone;
    const FString Filename = FPackageName::LongPackageNameToFilename(PackageName, FPackageName::GetAssetPackageExtension());
    return UPackage::SavePackage(Package, Groom, *Filename, Args) ? Groom->GetHairGroupsInfo()[0].NumCurves : 0;
#else
    return 0;
#endif
}
