#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "QianshanTableActor.generated.h"

class UStaticMeshComponent;

UCLASS()
class QIANSHAN_API AQianshanTableActor : public AActor
{
    GENERATED_BODY()

public:
    AQianshanTableActor();

private:
    UPROPERTY(VisibleAnywhere)
    TObjectPtr<UStaticMeshComponent> TableMesh;
};
