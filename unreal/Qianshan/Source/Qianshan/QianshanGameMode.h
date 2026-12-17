#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "QianshanGameMode.generated.h"

UCLASS()
class QIANSHAN_API AQianshanGameMode : public AGameModeBase
{
    GENERATED_BODY()

public:
    AQianshanGameMode();

protected:
    virtual void BeginPlay() override;
};
