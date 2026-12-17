#include "QianshanTablePawn.h"

#include "Camera/CameraComponent.h"
#include "Components/SceneComponent.h"

AQianshanTablePawn::AQianshanTablePawn()
{
    PrimaryActorTick.bCanEverTick = false;
    AutoPossessPlayer = EAutoReceiveInput::Player0;

    SceneRoot = CreateDefaultSubobject<USceneComponent>(TEXT("SceneRoot"));
    RootComponent = SceneRoot;

    Camera = CreateDefaultSubobject<UCameraComponent>(TEXT("TableCamera"));
    Camera->SetupAttachment(SceneRoot);
    Camera->SetRelativeLocation(FVector(0.0, -900.0, 720.0));
    Camera->SetRelativeRotation(FRotator(-38.0, 90.0, 0.0));
    Camera->FieldOfView = 50.0f;
}
