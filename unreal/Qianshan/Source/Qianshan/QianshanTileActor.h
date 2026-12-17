#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "InputCoreTypes.h"
#include "QianshanTileActor.generated.h"

class UStaticMeshComponent;

UCLASS()
class QIANSHAN_API AQianshanTileActor : public AActor
{
    GENERATED_BODY()

public:
    AQianshanTileActor();

    virtual void NotifyActorOnClicked(FKey ButtonPressed) override;
    virtual void NotifyActorOnInputTouchBegin(ETouchIndex::Type FingerIndex) override;

private:
    void ToggleSelected();

    UPROPERTY(VisibleAnywhere)
    TObjectPtr<UStaticMeshComponent> TileMesh;

    bool bSelected = false;
    FVector RestLocation = FVector::ZeroVector;
};
