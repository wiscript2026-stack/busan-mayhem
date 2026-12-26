#include "BusanCity.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "TimerManager.h"

void ABusanCity::Scatter(FVector Point,FVector Normal,int32 Seed,bool Persistent)
{
    FRandomStream Random(Seed);
    const FLinearColor Dust(.19f,.17f,.14f);
    if (Persistent)
    {
        if (!Ruins)
        {
            Ruins=NewObject<UInstancedStaticMeshComponent>(this);
            Ruins->SetupAttachment(RootComponent);
            Ruins->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cube.Cube")));
            Ruins->SetCollisionEnabled(ECollisionEnabled::NoCollision);
            auto* Material=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Busan/Materials/M_Paint.M_Paint"));
            if (auto* Paint=UMaterialInstanceDynamic::Create(Material,Ruins))
            { Paint->SetVectorParameterValue(TEXT("Tint"),Dust); Ruins->SetMaterial(0,Paint); }
            Ruins->SetCullDistances(18000,26000); Ruins->RegisterComponent();
        }
        for (int I=0; I<10; ++I)
        {
            FVector At=Point+FVector(Random.FRandRange(-190,190),Random.FRandRange(-190,190),0);
            At.Z=FMath::Max(Point.Z,Ground(At))+Random.FRandRange(4,14);
            Ruins->AddInstance(FTransform(FRotator(Random.FRandRange(-24,24),Random.FRandRange(0,360),Random.FRandRange(-17,17)),
                At,FVector(Random.FRandRange(.39,1.36),Random.FRandRange(.26,.81),Random.FRandRange(.12,.44))));
        }
        return;
    }
    for (int I=0; I<4; ++I)
    {
        if (LooseChips.Num()>=32) { LooseChips[0]->DestroyComponent(); LooseChips.RemoveAt(0); }
        const FVector Dir=(Normal*1.4+Random.VRand()).GetSafeNormal();
        auto* Chip=Shape(TEXT("Cube"),Point+Normal*14,FVector(.14,.10,.055)*Random.FRandRange(.55,1.25),Dust);
        Chip->SetCollisionObjectType(ECC_PhysicsBody);
        Chip->SetCollisionEnabled(ECollisionEnabled::PhysicsOnly);
        Chip->SetCollisionResponseToAllChannels(ECR_Ignore); Chip->SetCollisionResponseToChannel(ECC_WorldStatic,ECR_Block);
        Chip->SetSimulatePhysics(true); Chip->SetPhysicsLinearVelocity(Dir*Random.FRandRange(140,340)+FVector(0,0,130));
        Chip->SetPhysicsAngularVelocityInDegrees(Random.VRand()*220); LooseChips.Add(Chip);
        FTimerHandle Timer;
        TWeakObjectPtr<UStaticMeshComponent> Weak=Chip;
        GetWorldTimerManager().SetTimer(Timer,FTimerDelegate::CreateWeakLambda(this,[this,Weak]()
        {
            if (auto* Old=Weak.Get()) { LooseChips.Remove(Old); Old->DestroyComponent(); }
        }),2.8f,false);
    }
}
