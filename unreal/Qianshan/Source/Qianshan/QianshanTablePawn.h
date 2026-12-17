#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Pawn.h"
#include "QianshanTablePawn.generated.h"

class UCameraComponent;
class USceneComponent;

UCLASS()
class QIANSHAN_API AQianshanTablePawn : public APawn
{
    GENERATED_BODY()

public:
    AQianshanTablePawn();

private:
    UPROPERTY(VisibleAnywhere)
    TObjectPtr<USceneComponent> SceneRoot;

    UPROPERTY(VisibleAnywhere)
    TObjectPtr<UCameraComponent> Camera;
};
