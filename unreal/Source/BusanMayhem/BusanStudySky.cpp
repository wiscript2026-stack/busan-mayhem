#include "BusanBakeCommandlet.h"

#if WITH_EDITOR
#include "AssetRegistry/AssetRegistryModule.h"
#include "Engine/Texture2D.h"
#include "Engine/TextureCube.h"
#include "ImageCore.h"
#include "Misc/PackageName.h"
#include "UObject/SavePackage.h"
#endif

bool UBusanBakeCommandlet::BuildStudySky(bool bDusk)
{
#if WITH_EDITOR
    const TCHAR* Source = bDusk ? TEXT("/Game/Busan/Textures/DuskSky.DuskSky") : TEXT("/Game/Busan/Textures/DaySky.DaySky");
    UTexture2D* Panorama=LoadObject<UTexture2D>(nullptr,Source);
    FImage Full,Small;
    if (!Panorama || !Panorama->Source.GetMipImage(Full,0)) return false;
    constexpr int Width=256,Height=128;
    Full.ResizeTo(Small,Width,Height,ERawImageFormat::RGBA32F,EGammaSpace::Linear);
    auto Pixels=Small.AsRGBA32F();
    TArray<float> Upper;
    for (int32 I=0; I<Width*Height/2; ++I) Upper.Add(Pixels[I].GetLuminance());
    Upper.Sort();
    // The directional light supplies the solar disc. Retain the sky gradient
    // and clouds but exclude that small peak from the diffuse environment.
    const float Limit=Upper[FMath::RoundToInt(.955*(Upper.Num()-1))];
    if (!FMath::IsFinite(Limit) || Limit<.001f) return false;
    double Sum=0.,Weight=0.;
    for (int32 Y=0; Y<Height/2; ++Y)
    {
        const double SolidAngle=FMath::Sin(PI*(Y+.5)/Height);
        for (int32 X=0; X<Width; ++X)
        {
            FLinearColor& Color=Pixels[Y*Width+X];
            Color*=FMath::Min(1.f,Limit/FMath::Max(.00001f,Color.GetLuminance()));
            Sum+=SolidAngle*Color.GetLuminance();
            Weight+=SolidAngle;
        }
    }
    const float Mean=Sum/Weight;
    const FLinearColor Sand=bDusk ? FLinearColor(.71f,.47f,.32f) : FLinearColor(.88f,.76f,.59f);
    // The coastal sky material uses atan2(Y,X), while UE's long-lat importer
    // measures azimuth from -Y and offsets longitude by half a turn.
    const int32 Shift=FMath::RoundToInt(Width*(.25+(bDusk ? 2.39 : 2.04)/(2.*PI)));
    TArray<FFloat16Color> Output;
    Output.SetNumUninitialized(Width*Height);
    for (int32 Y=0; Y<Height; ++Y)
    {
        const float Z=FMath::Cos(PI*(Y+.5f)/Height);
        for (int32 X=0; X<Width; ++X)
        {
            const int32 Horizon=FMath::Min(Y,Height/2-2)*Width+(X+Shift)%Width;
            FLinearColor Radiance=FMath::Lerp(Sand,Pixels[Horizon]/Mean,FMath::SmoothStep(-.12f,.035f,Z));
            Radiance.A=1.f;
            Output[Y*Width+X]=FFloat16Color(Radiance);
        }
    }
    const FString Name=bDusk ? TEXT("TC_ShoreDusk") : TEXT("TC_ShoreDay");
    const FString Path=TEXT("/Game/CitizenSample/")+Name;
    UPackage* Package=CreatePackage(*Path);
    UTextureCube* Cube=LoadObject<UTextureCube>(nullptr,*(Path+TEXT(".")+Name),nullptr,LOAD_NoWarn);
    const bool NewAsset=!Cube;
    if (!Cube) Cube=NewObject<UTextureCube>(Package,*Name,RF_Public|RF_Standalone);
    Cube->PreEditChange(nullptr);
    Cube->Source.Init(Width,Height,1,1,TSF_RGBA16F,reinterpret_cast<const uint8*>(Output.GetData()));
    Cube->CompressionSettings=TC_HDR;
    Cube->SRGB=false;
    Cube->NeverStream=true;
    Cube->LODGroup=TEXTUREGROUP_Skybox;
    Cube->PostEditChange();
    if (NewAsset) FAssetRegistryModule::AssetCreated(Cube);
    Package->MarkPackageDirty();
    FSavePackageArgs Args;
    Args.TopLevelFlags=RF_Public|RF_Standalone;
    UE_LOG(LogTemp,Display,TEXT("CITIZEN_SAMPLE sky %s panorama_mean=%.4f upper_cap=%.4f"),*Name,Mean,Limit);
    return UPackage::SavePackage(Package,Cube,*FPackageName::LongPackageNameToFilename(Path,FPackageName::GetAssetPackageExtension()),Args);
#else
    return false;
#endif
}
