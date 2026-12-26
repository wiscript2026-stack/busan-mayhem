#pragma once

#include "Commandlets/Commandlet.h"
#include "BusanBakeCommandlet.generated.h"

class UStaticMesh;
class UMaterialInterface;

UCLASS()
class UBusanBakeCommandlet : public UCommandlet
{
    GENERATED_BODY()
public:
    UBusanBakeCommandlet();
    virtual int32 Main(const FString& Params) override;
    UFUNCTION(BlueprintCallable, Category="Busan|Art")
    static TArray<int32> BuildStudyLods(UStaticMesh* Mesh);
    UFUNCTION(BlueprintCallable, Category="Busan|Art")
    static int32 BuildStudyHair(UMaterialInterface* FiberMaterial);
    UFUNCTION(BlueprintCallable, Category="Busan|Art")
    static bool BuildStudySky(bool bDusk);
};
