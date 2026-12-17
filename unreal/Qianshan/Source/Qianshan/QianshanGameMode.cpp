#include "QianshanGameMode.h"

#include "QianshanPlayerController.h"
#include "QianshanTableActor.h"
#include "QianshanTablePawn.h"
#include "QianshanTileActor.h"
#include "Engine/World.h"

AQianshanGameMode::AQianshanGameMode()
{
    DefaultPawnClass = AQianshanTablePawn::StaticClass();
    PlayerControllerClass = AQianshanPlayerController::StaticClass();
}

void AQianshanGameMode::BeginPlay()
{
    Super::BeginPlay();

    if (UWorld* World = GetWorld())
    {
        World->SpawnActor<AQianshanTableActor>(
            AQianshanTableActor::StaticClass(), FVector::ZeroVector, FRotator::ZeroRotator);

        World->SpawnActor<AQianshanTileActor>(
            AQianshanTileActor::StaticClass(), FVector(0.0, -220.0, 29.0), FRotator::ZeroRotator);
    }
}
